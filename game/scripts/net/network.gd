extends Node
## 連線（自動載入單例 Net）：ENet 房間與對戰轉送。
##
## 主機權威：規則引擎只在主機上執行，客戶端只收到自己看得到的事件，並回覆詢問。
## 主機固定坐第 0 席；其他席位可開放給玩家、放電腦或關閉。
## 每次開房都抽一組通行碼（寫在房號最後面），報到時要帶著它；其他門禁見 guard.gd。
##
## 重新連線：對戰開始時，主機發給每位客戶端一張只有他知道的憑證（隨機 128 位元，只在那一場有效）。
## 斷線後位子留著，先由電腦代打；帶著憑證回來就換回本人，並收到最新的場面。
## 對戰中斷線的客戶端會自己重試；遊戲關掉重開，也能用存在 user://rejoin.json 的憑證回去。

signal lobby_changed
signal joined                       # 客戶端：主機接受加入
signal closed(reason: String)       # 連線結束（被拒絕、斷線、主機關房）
signal chat_received(who: String, text: String)
signal match_started(info: Dictionary)
signal events(batch: Array)
signal request(req: Dictionary)
signal return_started               # 客戶端：開始試著回到對戰（自動或手動）；結果是 match_started、joined 或 closed

const MatchScript := preload("res://scripts/core/match.gd")
const DeckRules := preload("res://scripts/core/deck_rules.gd")

const Discovery := preload("res://scripts/net/discovery.gd")
const RoomCode := preload("res://scripts/net/room_code.gd")
const Guard := preload("res://scripts/net/guard.gd")

const PROTOCOL := 8
const DEFAULT_PORT := 24680
const MAX_SEATS := 4
const CHAT_MAX := 200
const MAX_PEERS := 32              # 座位只有 4 個，多的留給還沒報到的連線，免得名額被佔滿
const LEASE := 3600                # 路由器轉發的期限（秒）：遊戲當掉時會自己失效
const RENEW_EVERY := 1500.0        # 房間開著時，每隔這麼久續一次
const TICKET_PATH := "user://rejoin.json"
const TICKET_LIFE := 7200          # 憑證留多久（秒），對戰不會打這麼久
const RETURN_FOR := 90.0           # 對戰中斷線：自己重試這麼久
const RETURN_ASKED := 15.0         # 玩家自己按「回到對戰」：試這麼久
const RETURN_TRY := 5.0            # 每一次最多等多久
const RETURN_GAP := 1.5
const LINK_TIMEOUT := [32, 5000, 12000]      # ENet 判定斷線：最快 5 秒，最慢 12 秒（預設是 30 秒）
const GOODBYE := 0.3               # 主機關房後，連線多留這一下，讓道別送得出去

var mode := ""                      # "" / "host" / "client"
var seats: Array = []               # 主機：完整資料；客戶端：公開資料
var duo := true                     # 坐滿四人時要不要分兩隊（主機決定）
var my_seat := -1                   # 房間席位
var in_match := false
var match_node = null               # 主機端的 Match
var match_seat_of_peer := {}        # peer id -> 對戰座位
var port := DEFAULT_PORT
var upnp_status := ""
var external_ip := ""               # UPnP 成功後得知的外網位址
var discovery: Node = null         # 尋找／公布同一個區網裡的房間
var room_id := ""
var room_pass := ""                # 主機：這個房間的通行碼
var guard = null                   # 主機：Guard
var tickets := {}                  # 主機：對戰座位 -> 憑證
var ticket := {}                   # 客戶端：回到對戰要用的 {ip, port, pass, ticket, host, at}
var returning := false             # 客戶端：正在試著回到對戰

var _room_seat := {}               # 主機：對戰座位 -> 房間席位
var _joining := {}                 # 客戶端：這次連去哪裡 {ip, port, pass}
var _return_until := 0.0
var _return_at := INF
var _closing: Array = []           # 剛關掉的房間 [ENetMultiplayerPeer, 到什麼時候]
var _peer: ENetMultiplayerPeer = null
var _upnp: UPNP = null
var _upnp_thread: Thread = null
var _upnp_port := 0
var _upnp_room := ""
var _renewing := false
var _renew_at := INF
var _connect_deadline := 0.0


func _ready() -> void:
	discovery = Discovery.new()
	add_child(discovery)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func(): _link_lost("無法連線到主機"))
	multiplayer.server_disconnected.connect(func(): _link_lost("與主機的連線中斷了"))
	_load_ticket()


func _process(_delta: float) -> void:
	if _connect_deadline > 0.0 and _now() > _connect_deadline:
		_connect_deadline = 0.0
		_link_lost("連線逾時：請確認位址、連接埠與防火牆設定")
	if returning and _now() > _return_at:
		_try_return()
	for c in _closing:
		c[0].poll()
		if _now() > c[1]:
			c[0].close()
	_closing = _closing.filter(func(c): return _now() <= c[1])
	if is_host() and guard != null:
		for id in guard.overdue(_now()):
			_cut(id)
	if _upnp != null and _upnp_thread == null and _now() > _renew_at:
		_renew_upnp()


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func active() -> bool:
	return mode != ""


func is_host() -> bool:
	return mode == "host"


## 雙方的卡牌資料必須相同
func data_hash() -> String:
	return JSON.stringify([CardDB.cards, CardDB.heroes, PROTOCOL], "", true).md5_text()


# ---------------------------------------------------------------- 建立與加入

func host(listen_port: int, player: String, deck: Dictionary) -> String:
	leave()
	_finish_closing()                               # 舊房間可能還佔著同一個連接埠
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(listen_port, MAX_PEERS)
	if err != OK:
		_peer = null
		return "無法在連接埠 %d 開房（可能已被使用）" % listen_port
	guard = Guard.new()
	room_pass = RoomCode.new_pass()
	if multiplayer is SceneMultiplayer:
		multiplayer.server_relay = false         # 玩家之間不需要互傳，一律由主機轉述
	multiplayer.multiplayer_peer = _peer
	port = listen_port
	mode = "host"
	my_seat = 0
	in_match = false
	seats = [_human_seat("host", 1, player, deck)]
	seats[0]["ready"] = true
	duo = bool(Profile.setting("room_duo", true))
	seats.append(_empty_seat("open"))
	seats.append(_empty_seat("closed"))
	seats.append(_empty_seat("closed"))
	room_id = "%08x" % (randi() & 0xFFFFFFFF)
	discovery.stop_search()
	discovery.announce(_describe_room)
	_broadcast_lobby()
	return ""


func join(address: String, join_port: int, player: String, deck: Dictionary, pass_code := "") -> String:
	leave()
	if Guard.is_public_v6(address.strip_edges()):
		return "不支援用 IPv6 位址加入，請改用房號"
	_joining = {"ip": address.strip_edges(), "port": join_port, "pass": RoomCode.normalize(pass_code)}
	if not _dial():
		return "位址無效：%s" % address
	discovery.stop_search()
	mode = "client"
	_connect_deadline = _now() + 10.0
	set_meta("hello", {"name": player, "deck": deck})
	return ""


func _dial() -> bool:
	_peer = ENetMultiplayerPeer.new()
	if _peer.create_client(_joining["ip"], _joining["port"]) != OK:
		_peer = null
		return false
	multiplayer.multiplayer_peer = _peer
	return true


func _hang_up() -> void:
	if _peer != null:
		_peer.close()
	_peer = null
	multiplayer.multiplayer_peer = null
	_connect_deadline = 0.0


## 主動離開（不觸發 closed 訊號）
func leave() -> void:
	_stop_match()
	_close_upnp()
	external_ip = ""
	if discovery != null:
		discovery.quiet()
	if is_host() and not multiplayer.get_peers().is_empty():
		_h_bye.rpc()                                # 先道別，過一下再真的關掉（馬上關的話對方收不到）
		_peer.refuse_new_connections = true
		multiplayer.multiplayer_peer = null
		_peer.poll()
		_closing.append([_peer, _now() + GOODBYE])
		_peer = null
	_hang_up()
	returning = false
	mode = ""
	seats = []
	my_seat = -1
	in_match = false
	guard = null
	room_pass = ""


func _finish_closing() -> void:
	for c in _closing:
		c[0].close()
	_closing.clear()


func _shutdown(reason: String) -> void:
	if mode == "":
		return
	leave()
	closed.emit(reason)


func _exit_tree() -> void:
	leave()
	if not _closing.is_empty():
		OS.delay_msec(120)                          # 關遊戲的時候：讓道別先到
		_finish_closing()
	if _upnp_thread != null:
		var u = _upnp_thread.wait_to_finish()
		_upnp_thread = null
		if u != null:
			u.delete_port_mapping(_upnp_port, "UDP")


# ---------------------------------------------------------------- 席位

func _empty_seat(kind: String) -> Dictionary:
	return {"kind": kind, "peer": 0, "name": "", "deck": {}, "hero": "", "faction": "", "deck_name": "",
		"ready": false, "ai_level": 1, "ai_faction": "", "error": "", "away": false}


func _human_seat(kind: String, peer: int, player: String, deck: Dictionary) -> Dictionary:
	var s := _empty_seat(kind)
	s["peer"] = peer
	s["name"] = _clean_name(player)
	_apply_deck(s, deck)
	return s


func _ai_seat(index: int) -> Dictionary:
	var s := _empty_seat("ai")
	s["name"] = "電腦 %d" % index
	s["ready"] = true
	s["ai_level"] = int(Profile.setting("ai_level", 1))
	return s


func _clean_name(raw) -> String:
	var n := str(raw).strip_edges().replace("\n", " ").left(16)
	return n if n != "" else "玩家"


## 把收到的牌組整理成安全的格式並檢查規則（不檢查收藏）
func _apply_deck(s: Dictionary, deck) -> void:
	var clean := {"name": "", "hero": "", "cards": {}}
	if typeof(deck) == TYPE_DICTIONARY:
		clean["name"] = str(deck.get("name", "")).left(24)
		clean["hero"] = str(deck.get("hero", ""))
		var cards = deck.get("cards", {})
		if typeof(cards) == TYPE_DICTIONARY and cards.size() <= 40:
			for k in cards:
				var n = cards[k]
				if (typeof(n) == TYPE_INT or typeof(n) == TYPE_FLOAT) and int(n) > 0 and int(n) <= 20:
					clean["cards"][str(k)] = int(n)
	var errors: Array = DeckRules.validate(CardDB, clean)
	s["deck"] = clean
	s["deck_name"] = clean["name"]
	s["hero"] = clean["hero"] if CardDB.heroes.has(clean["hero"]) else ""
	s["faction"] = DeckRules.faction_of(CardDB, clean)
	s["error"] = "" if errors.is_empty() else str(errors[0])


func _seat_of_peer(peer: int) -> int:
	if peer <= 0:
		return -1
	for i in seats.size():
		if seats[i]["kind"] in ["human", "host"] and int(seats[i]["peer"]) == peer:
			return i
	return -1


## 主機：切換席位種類（open / ai / closed）；坐著玩家時會請他離開
func set_seat_kind(index: int, kind: String) -> void:
	if not is_host() or index <= 0 or index >= seats.size() or in_match:
		return
	if seats[index]["kind"] == "human":
		_h_rejected.rpc_id(int(seats[index]["peer"]), "你被主機請出房間", false)
		_drop_later(int(seats[index]["peer"]))
	seats[index] = _ai_seat(index) if kind == "ai" else _empty_seat(kind)
	_broadcast_lobby()


func set_ai(index: int, faction: String, level: int) -> void:
	if not is_host() or index <= 0 or index >= seats.size() or seats[index]["kind"] != "ai":
		return
	seats[index]["ai_faction"] = faction
	seats[index]["faction"] = faction
	seats[index]["ai_level"] = clampi(level, 0, 2)
	_broadcast_lobby()


func set_deck(deck: Dictionary) -> void:
	if is_host():
		_apply_deck(seats[0], deck)
		_broadcast_lobby()
	elif mode == "client" and my_seat >= 0:
		_c_deck.rpc_id(1, deck)


func set_ready(on: bool) -> void:
	if mode == "client" and my_seat >= 0:
		_c_ready.rpc_id(1, on)


func send_chat(text: String) -> void:
	text = text.strip_edges().left(CHAT_MAX)
	if text == "":
		return
	if is_host():
		_relay_chat(str(seats[0]["name"]), text)
	elif mode == "client" and my_seat >= 0:
		_c_chat.rpc_id(1, text)


func _relay_chat(who: String, text: String) -> void:
	chat_received.emit(who, text)
	var online := multiplayer.get_peers()
	for s in seats:
		if s["kind"] == "human" and int(s["peer"]) in online:
			_h_chat.rpc_id(int(s["peer"]), who, text)


## 四人對戰的玩法：分兩隊（2 對 2），或各自為戰
func set_duo(on: bool) -> void:
	if not is_host() or in_match or on == duo:
		return
	duo = on
	Profile.set_setting("room_duo", on)
	_broadcast_lobby()


## 換位子：2 對 2 時 1、3 號位一隊，2、4 號位一隊。主機可以對調任兩席（自己固定在 1 號位）；
## 客戶端只能把自己換到沒有真人的位子
func swap_seats(a: int, b: int) -> void:
	if not is_host() or in_match or a == b or mini(a, b) <= 0 or maxi(a, b) >= seats.size():
		return
	var keep: Dictionary = seats[a]
	seats[a] = seats[b]
	seats[b] = keep
	for i in [a, b]:
		if seats[i]["kind"] == "ai":
			seats[i]["name"] = "電腦 %d" % i
	_broadcast_lobby()


func move_to(index: int) -> void:
	if mode == "client" and my_seat >= 0:
		_c_move.rpc_id(1, index)


## 現在開打的話是不是 2 對 2
func teams_on() -> bool:
	return duo and seats.filter(func(s): return s["kind"] in ["host", "human", "ai"]).size() == 4


## 不能開始的原因（空字串 = 可以開始）
func start_blocker() -> String:
	var count := 0
	for s in seats:
		match str(s["kind"]):
			"host", "human":
				count += 1
				if str(s["error"]) != "":
					return "%s 的牌組不合規則：%s" % [s["name"], s["error"]]
				if not s["ready"]:
					return "等待 %s 準備" % s["name"]
			"ai":
				count += 1
	return "" if count >= 2 else "至少需要 2 位參加者（可以加入電腦）"


func _broadcast_lobby() -> void:
	if not is_host():
		return
	var online := multiplayer.get_peers()
	for i in seats.size():
		if seats[i]["kind"] == "human" and int(seats[i]["peer"]) in online:
			_h_lobby.rpc_id(int(seats[i]["peer"]), _public_seats(), i, duo)
	lobby_changed.emit()


func _public_seats() -> Array:
	var out := []
	for s in seats:
		var p: Dictionary = s.duplicate()
		p.erase("deck")
		p.erase("peer")
		out.append(p)
	return out


# ---------------------------------------------------------------- 對戰（主機）

func start_match(seed_value := -1) -> String:
	if not is_host():
		return "只有主機可以開始"
	var why := start_blocker()
	if why != "":
		return why
	_stop_match()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var list := []
	match_seat_of_peer.clear()
	for i in seats.size():
		var s: Dictionary = seats[i]
		match str(s["kind"]):
			"host":
				list.append({"kind": "local", "name": s["name"], "hero": s["hero"], "deck": DeckRules.expand(s["deck"])})
			"human":
				match_seat_of_peer[int(s["peer"])] = list.size()
				_room_seat[list.size()] = i
				tickets[list.size()] = Crypto.new().generate_random_bytes(16).hex_encode()
				list.append({"kind": "remote", "peer": int(s["peer"]), "name": s["name"], "hero": s["hero"], "deck": DeckRules.expand(s["deck"])})
			"ai":
				list.append(ai_participant(str(s["name"]), str(s["ai_faction"]), int(s["ai_level"]), rng))
	match_node = MatchScript.new()
	add_child(match_node)
	match_node.events.connect(func(b): events.emit(b))
	match_node.request.connect(func(r): request.emit(r))
	match_node.ended.connect(func(_w): _on_match_ended())
	in_match = true
	match_node.start(list, seed_value, {}, duo)
	for peer in match_seat_of_peer:
		_h_start.rpc_id(peer, _info_for(match_seat_of_peer[peer]), tickets[match_seat_of_peer[peer]])
	match_started.emit(match_node.info())
	return ""


func _info_for(seat: int) -> Dictionary:
	var info: Dictionary = match_node.info()
	info["you"] = seat
	return info


## 憑證屬於哪個座位；不是這一場發出去的就回傳 -1
func _seat_of_ticket(t) -> int:
	if typeof(t) == TYPE_STRING and t != "":
		for seat in tickets:
			if tickets[seat] == t:
				return seat
	return -1


## 斷線的玩家回來了：位子還給他，補上現在的局面
func _welcome_back(id: int, seat: int) -> void:
	var old: int = match_node.come_back(seat, id)
	var s: Dictionary = seats[_room_seat[seat]]
	s["peer"] = id
	s["away"] = false
	match_seat_of_peer.erase(old)
	match_seat_of_peer[id] = seat
	if old > 0:                                         # 舊連線還沒被發現斷掉；要是另一個視窗還開著，告訴它別再搶
		_reject(old, "你已經從別的地方回到這場對戰")
	_h_start.rpc_id(id, _info_for(seat), tickets[seat])
	match_node.catch_up(seat)
	_broadcast_lobby()
	_relay_chat("系統", "%s 重新連上了" % s["name"])


## 電腦玩家（對手或隊友）：指定或隨機派系的入門牌組＋隨機英雄，聖光的任務也隨機
static func ai_participant(ai_name: String, faction: String, level: int, rng: RandomNumberGenerator) -> Dictionary:
	if faction == "" or not (faction in CardDB.faction_ids):
		faction = CardDB.faction_ids[rng.randi_range(0, CardDB.faction_ids.size() - 1)]
	var heroes: Array = CardDB.heroes_of(faction)
	return {"kind": "ai", "name": ai_name, "ai_level": level, "hero": heroes[rng.randi_range(0, heroes.size() - 1)],
		"deck": DeckRules.expand(DeckRules.shuffle_quest(CardDB, DeckRules.starter(CardDB, faction), rng))}


## 對戰分出勝負：房間重新開放，玩家可以回來準備下一場
func _on_match_ended() -> void:
	in_match = false
	tickets.clear()
	for i in seats.size():
		if seats[i]["kind"] == "human":
			seats[i]["ready"] = false
			if seats[i]["away"]:                        # 到結束都沒回來，位子開放給別人
				seats[i] = _empty_seat("open")
	_broadcast_lobby()


func _stop_match() -> void:
	in_match = false
	if match_node != null:
		match_node.abort()
		match_node.queue_free()
		match_node = null
	match_seat_of_peer.clear()
	tickets.clear()
	_room_seat.clear()


## 主機：結束對戰，所有人回到房間
func back_to_lobby() -> void:
	if is_host():
		if in_match:
			_on_match_ended()
		_stop_match()
	else:
		in_match = false


func answer(req_id: int, ans) -> void:
	if is_host():
		if match_node != null:
			match_node.answer(req_id, ans)
	elif _linked():
		_c_answer.rpc_id(1, req_id, ans)


func concede() -> void:
	if is_host():
		if match_node != null:
			match_node.concede(match_node.local_seat)
	elif _linked():
		_c_concede.rpc_id(1)


## 客戶端：連著主機，可以說話
func _linked() -> bool:
	return mode == "client" and not returning and _peer != null and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func send_events(peer: int, batch: Array) -> void:
	if is_host() and peer in multiplayer.get_peers():
		_h_events.rpc_id(peer, batch)


func send_request(peer: int, req: Dictionary) -> void:
	if is_host() and peer in multiplayer.get_peers():
		_h_request.rpc_id(peer, req)


# ---------------------------------------------------------------- 連線事件

func _on_connected() -> void:
	var hello: Dictionary = get_meta("hello", {})
	_peer.get_peer(1).set_timeout.callv(LINK_TIMEOUT)
	_c_hello.rpc_id(1, PROTOCOL, data_hash(), {"name": str(hello.get("name", "")), "pass": _joining["pass"],
		"ticket": str(ticket["ticket"]) if can_return_to(_joining["ip"], _joining["port"], _joining["pass"]) else ""}, hello.get("deck", {}))


func _on_peer_connected(id: int) -> void:
	if not is_host():
		return
	var p := _peer.get_peer(id)
	if p == null or not guard.arrive(id, p.get_remote_address(), _now()):
		_cut.call_deferred(id)
	else:
		p.set_timeout.callv(LINK_TIMEOUT)
	for old in guard.crowd():
		guard.checked(old)
		_cut.call_deferred(old)


func _on_peer_disconnected(id: int) -> void:
	if not is_host():
		return
	guard.gone(id)
	var i := _seat_of_peer(id)
	if match_node != null:
		var seat: int = match_node.peer_dropped(id)
		match_seat_of_peer.erase(id)
		if seat >= 0 and in_match and i > 0:                # 對戰中斷線：位子留著等他回來
			seats[i]["peer"] = -1
			seats[i]["away"] = true
			_broadcast_lobby()
			_relay_chat("系統", "%s 斷線了，%s" % [seats[i]["name"], "先等 45 秒，沒回來就由電腦代打" if match_node.nobody_else(seat) else "先由電腦代打"])
			return
	if i > 0:
		seats[i] = _empty_seat("open")
		_broadcast_lobby()


## 等對方收到原因之後再斷線
func _drop_later(peer: int) -> void:
	get_tree().create_timer(0.6).timeout.connect(_cut.bind(peer))


## 立刻斷線並空出名額，不等對方回應
func _cut(peer: int) -> void:
	if is_host() and _peer != null and peer in multiplayer.get_peers():
		var p := _peer.get_peer(peer)
		if p != null and p.is_active():
			p.peer_disconnect_now()


## 每一則客戶端訊息都先過這裡：回傳寄件人；超量的丟掉（回傳 0），太誇張就斷線。
## must：對戰中的回答丟掉會讓整場卡住，所以只計數、不丟
func _sender(must := false) -> int:
	if not is_host():
		return 0
	var id := multiplayer.get_remote_sender_id()
	if guard.allow(id, _now()):
		return id
	if guard.flooding(id):
		_cut.call_deferred(id)
		return 0
	return id if must else 0


## over：他要回去的那場對戰已經沒有了，不用再試
func _reject(peer: int, reason: String, over := false) -> void:
	_h_rejected.rpc_id(peer, reason, over)
	_drop_later(peer)


# ---------------------------------------------------------------- 客戶端 → 主機

@rpc("any_peer", "call_remote", "reliable")
func _c_hello(proto, hash_value, who, deck) -> void:
	var id := _sender()
	var ip: String = guard.checked(id) if id > 0 else ""
	if ip == "":                                       # 已經報到過，或已經被拒絕
		return
	if typeof(proto) != TYPE_INT or proto != PROTOCOL or typeof(hash_value) != TYPE_STRING or hash_value != data_hash():
		_reject(id, "遊戲版本或卡牌資料不同，請雙方更新到同一個版本")
		return
	if guard.locked(ip, _now()):
		_reject(id, "通行碼錯太多次，請過一分鐘再試")
		return
	var has_ticket: bool = typeof(who) == TYPE_DICTIONARY and typeof(who.get("ticket")) == TYPE_STRING and who["ticket"] != ""
	if typeof(who) != TYPE_DICTIONARY or typeof(who.get("pass")) != TYPE_STRING or who["pass"] != room_pass:
		guard.miss(ip, _now())
		_reject(id, "那場對戰已經結束了" if has_ticket else "通行碼不對，請用房主畫面上的房號加入", has_ticket)      # 房主重開過房間
		return
	if in_match:
		var back := _seat_of_ticket(who.get("ticket"))
		if back >= 0:
			_welcome_back(id, back)
		elif has_ticket:
			guard.miss(ip, _now())                          # 憑證猜錯和通行碼猜錯一樣算
			_reject(id, "那場對戰已經結束了", true)
		else:
			_reject(id, "房間正在對戰中，請稍後再加入")
		return
	for i in range(1, seats.size()):
		if seats[i]["kind"] == "open":
			seats[i] = _human_seat("human", id, str(who.get("name", "")), deck if typeof(deck) == TYPE_DICTIONARY else {})
			_broadcast_lobby()
			_relay_chat("系統", "%s 加入了房間" % seats[i]["name"])
			return
	_reject(id, "房間已滿", has_ticket)


@rpc("any_peer", "call_remote", "reliable")
func _c_deck(deck) -> void:
	var i := _seat_of_peer(_sender())
	if i <= 0 or in_match:
		return
	_apply_deck(seats[i], deck)
	_broadcast_lobby()


@rpc("any_peer", "call_remote", "reliable")
func _c_ready(on) -> void:
	var i := _seat_of_peer(_sender())
	if i <= 0 or in_match or typeof(on) != TYPE_BOOL:
		return
	seats[i]["ready"] = on
	_broadcast_lobby()


@rpc("any_peer", "call_remote", "reliable")
func _c_move(index) -> void:
	var i := _seat_of_peer(_sender())
	if i <= 0 or in_match or typeof(index) != TYPE_INT or index <= 0 or index >= seats.size() or not (seats[index]["kind"] in ["open", "ai"]):
		return
	swap_seats(i, index)


@rpc("any_peer", "call_remote", "reliable")
func _c_chat(text) -> void:
	var id := _sender()
	var i := _seat_of_peer(id)
	if i <= 0 or typeof(text) != TYPE_STRING or not guard.allow(id, _now(), true):
		return
	var clean := str(text).strip_edges().replace("\n", " ").left(CHAT_MAX)
	if clean != "":
		_relay_chat(str(seats[i]["name"]), clean)


@rpc("any_peer", "call_remote", "reliable")
func _c_answer(req_id, ans) -> void:
	var id := _sender(true)
	if match_node != null and match_seat_of_peer.has(id) and typeof(req_id) == TYPE_INT:
		match_node.remote_answer(id, req_id, ans)


@rpc("any_peer", "call_remote", "reliable")
func _c_concede() -> void:
	var id := _sender(true)
	if match_node != null and match_seat_of_peer.has(id):
		match_node.concede(match_seat_of_peer[id])


# ---------------------------------------------------------------- 主機 → 客戶端

@rpc("authority", "call_remote", "reliable")
func _h_lobby(public_seats: Array, you: int, in_duo: bool) -> void:
	seats = public_seats
	duo = in_duo
	var first := my_seat < 0
	my_seat = you
	_connect_deadline = 0.0
	if first and not in_match:                          # 對戰中回來的人先收到 _h_start，不算剛進房間
		returning = false
		if can_return_to(_joining["ip"], _joining["port"], _joining["pass"]):       # 帶著憑證卻進了房間：那場已經打完
			forget_match()
		joined.emit()
	lobby_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _h_rejected(reason: String, over: bool) -> void:
	if over:
		forget_match()
	_shutdown.call_deferred(reason)


@rpc("authority", "call_remote", "reliable")
func _h_bye() -> void:
	var playing := in_match and not ticket.is_empty()
	if playing:                                         # 只是在別的房間等的話，另一場的憑證要留著
		forget_match()
	_shutdown.call_deferred("主機離開了，這場對戰結束" if playing else "主機離開了，房間已經關閉")


@rpc("authority", "call_remote", "reliable")
func _h_start(info: Dictionary, pass_back: String) -> void:
	in_match = true
	returning = false
	_connect_deadline = 0.0
	_keep_ticket(pass_back, str(info["players"][0]["name"]))
	match_started.emit(info)


@rpc("authority", "call_remote", "reliable")
func _h_events(batch: Array) -> void:
	if batch.any(func(ev): return ev.get("t") == "game_over"):
		forget_match()
	events.emit(batch)


@rpc("authority", "call_remote", "reliable")
func _h_request(req: Dictionary) -> void:
	request.emit(req)


@rpc("authority", "call_remote", "reliable")
func _h_chat(who: String, text: String) -> void:
	chat_received.emit(who, text)


# ---------------------------------------------------------------- 回到對戰（客戶端）

## 連線沒了。對戰中就自己試著回去，正在回去的路上就再試一次，否則結束連線
func _link_lost(reason: String) -> void:
	if returning:
		_return_later()
	elif mode == "client" and in_match and not ticket.is_empty():
		_start_return(RETURN_FOR)
	else:
		_shutdown(reason)


## 有沒有還沒打完、可以回去的對戰
func can_return() -> bool:
	return not ticket.is_empty() and absf(Time.get_unix_time_from_system() - ticket["at"]) < TICKET_LIFE


func can_return_to(ip: String, p: int, pass_code: String) -> bool:
	return can_return() and ticket["ip"] == ip and ticket["port"] == p and ticket["pass"] == pass_code


## 玩家按「回到對戰」
func return_to_match(player: String, deck: Dictionary) -> void:
	if not can_return():
		return
	leave()
	set_meta("hello", {"name": player, "deck": deck})       # 對戰要是已經結束，就當成一般的加入
	mode = "client"
	_start_return(RETURN_ASKED)


func _start_return(seconds: float) -> void:
	returning = true
	in_match = false
	my_seat = -1
	_return_until = _now() + seconds
	_return_at = 0.0
	_hang_up()
	return_started.emit()


func _try_return() -> void:
	_return_at = INF
	_joining = {"ip": ticket["ip"], "port": ticket["port"], "pass": ticket["pass"]}
	if _dial():
		_connect_deadline = _now() + RETURN_TRY
	else:
		_return_later()


func _return_later() -> void:
	_hang_up()
	if _now() > _return_until:
		_shutdown("連不上主機。主機如果還在，可以從主選單再按一次「回到對戰」")
	else:
		_return_at = _now() + RETURN_GAP


func _keep_ticket(secret: String, host_name: String) -> void:
	ticket = _joining.duplicate()
	ticket.merge({"ticket": secret, "host": host_name, "at": Time.get_unix_time_from_system()})
	var f := FileAccess.open(TICKET_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(ticket))


## 對戰結束，或玩家自己放棄
func forget_match() -> void:
	if ticket.is_empty():
		return
	var saved := _read_ticket()                         # 同一台電腦開兩個遊戲時，存檔可能是另一個的
	if saved.get("ticket") == ticket["ticket"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TICKET_PATH))
	ticket = {}


func _load_ticket() -> void:
	ticket = _read_ticket()


static func _read_ticket() -> Dictionary:
	if not FileAccess.file_exists(TICKET_PATH):
		return {}
	var v = JSON.parse_string(FileAccess.get_file_as_string(TICKET_PATH))
	if typeof(v) != TYPE_DICTIONARY:
		return {}
	for k in ["ip", "pass", "ticket", "host"]:
		if typeof(v.get(k)) != TYPE_STRING:
			return {}
	for k in ["port", "at"]:
		if typeof(v.get(k)) != TYPE_FLOAT:
			return {}
	v["port"] = int(v["port"])
	return v


# ---------------------------------------------------------------- 位址與 UPnP

## 本機可供區網連線的 IPv4 位址
## 給附近的人看的房間資訊：房主名字、人數、連接埠，以及直接加入要用的通行碼
func _describe_room() -> Dictionary:
	var taken := 0
	var total := 0
	for s in seats:
		if s["kind"] in ["host", "human", "ai"]:
			taken += 1
		if s["kind"] != "closed":
			total += 1
	return {"id": room_id, "name": str(seats[0]["name"]) if not seats.is_empty() else "", "port": port, "taken": taken, "seats": total,
		"playing": in_match, "hash": data_hash(), "pass": room_pass}


## 房號：外網位址優先，接著是每個區網位址。回傳 [[房號, 說明], …]
func room_codes() -> Array:
	var out := []
	if external_ip != "":
		out.append([RoomCode.encode(external_ip, port, room_pass), "外網"])
	for a in lan_addresses():
		out.append([RoomCode.encode(a, port, room_pass), "虛擬區網" if str(a).begins_with("100.") else "區域網路"])
	return out.filter(func(c): return c[0] != "")


func lan_addresses() -> Array:
	var out := []
	var others := []
	for a in IP.get_local_addresses():
		if a.count(".") != 3 or a.begins_with("127.") or a.begins_with("169.254."):
			continue
		if a.begins_with("192.168.") or a.begins_with("10.") or _is_172_private(a) or a.begins_with("100."):
			out.append(a)
		else:
			others.append(a)
	return out if not out.is_empty() else others


func _is_172_private(a: String) -> bool:
	var parts := a.split(".")
	return parts[0] == "172" and int(parts[1]) >= 16 and int(parts[1]) <= 31


## 嘗試請路由器自動開放連接埠（UPnP），讓外網的朋友可以連進來。關房時收回；轉發有期限，遊戲當掉也會自己失效
func open_upnp() -> void:
	if _upnp_thread != null or not is_host():
		return
	upnp_status = "正在詢問路由器…"
	lobby_changed.emit()
	_upnp_port = port
	_upnp_room = room_id
	_upnp_thread = Thread.new()
	_upnp_thread.start(_upnp_work.bind(port))


func _upnp_work(p: int):
	var u := UPNP.new()
	var status := ""
	var got := ""
	var ext := ""
	if u.discover(2000, 2, "InternetGatewayDevice") == UPNP.UPNP_RESULT_SUCCESS and u.get_gateway() != null and u.get_gateway().is_valid_gateway():
		got = _map_port(u, p)
		if got != "":
			ext = u.query_external_address()
			status = "外網已開放，位址 %s" % ext
			if got == "forever":
				status += "（這台路由器不支援期限，遊戲如果當掉，請再開一次外網並正常離開房間，轉發才會收回）"
		else:
			status = "路由器拒絕自動開放，請手動轉發 UDP %d" % p
	else:
		status = "找不到支援 UPnP 的路由器，請手動轉發 UDP %d 或使用虛擬區網" % p
	_upnp_done.call_deferred(status, ext, got == "lease")
	return u if got != "" else null


## 先要求有期限的轉發；路由器只肯給永久的才退而求其次。回傳 "lease"、"forever" 或空字串（失敗）
static func _map_port(u: UPNP, p: int) -> String:
	if u.add_port_mapping(p, p, "Cards of Magic", "UDP", LEASE) == UPNP.UPNP_RESULT_SUCCESS:
		return "lease"
	return "forever" if u.add_port_mapping(p, p, "Cards of Magic", "UDP", 0) == UPNP.UPNP_RESULT_SUCCESS else ""


func _upnp_done(status: String, ext: String, leased: bool) -> void:
	if _upnp_thread == null:
		return
	var u = _upnp_thread.wait_to_finish()
	_upnp_thread = null
	if mode != "host" or room_id != _upnp_room:          # 問到一半就離開了：馬上收回
		if u != null:
			u.delete_port_mapping(_upnp_port, "UDP")
		upnp_status = ""
		lobby_changed.emit()
		return
	_upnp = u
	_renew_at = _now() + RENEW_EVERY if leased else INF
	upnp_status = status
	external_ip = ext if ext.count(".") == 3 and not Guard.is_private_v4(ext) else ""
	if ext != "" and external_ip == "":
		upnp_status = "路由器外面還有一層網路（位址 %s），外網的朋友連不進來，請改用虛擬區網" % ext
	lobby_changed.emit()


func _renew_upnp() -> void:
	_renewing = true
	_upnp_thread = Thread.new()
	_upnp_thread.start(func():
		var ok := _map_port(_upnp, _upnp_port) != ""
		_renewed.call_deferred(ok)
		return null)


func _renewed(ok: bool) -> void:
	if not _renewing:
		return
	_upnp_thread.wait_to_finish()
	_upnp_thread = null
	_renewing = false
	_renew_at = _now() + (RENEW_EVERY if ok else 300.0)      # 失敗就過五分鐘再試，期限還沒到


func _close_upnp() -> void:
	if _renewing:
		_upnp_thread.wait_to_finish()
		_upnp_thread = null
		_renewing = false
	if _upnp != null:
		_upnp.delete_port_mapping(_upnp_port, "UDP")
		_upnp = null
	_renew_at = INF
	upnp_status = ""

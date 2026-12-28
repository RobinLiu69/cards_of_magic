extends Node
## 連線測試：同一台機器開多個程式，走完整個主程式流程（房間 → 對戰 → 結算 → 返回房間）。
##
## 主機：godot --headless --path game tests/net_test.tscn -- --role=host --port=24999 --humans=2 --ai=1
## 客戶：godot --headless --path game tests/net_test.tscn -- --role=client --port=24999 --name=小明
## --fuzz=1  客戶端改送亂七八糟的資料，確認主機不會壞掉
## --quit_at=5  客戶端在第幾個詢問後直接斷線
## --drop_at=5  客戶端在第幾個詢問時失去連線，由遊戲自己接回來。--silent=1：主機那邊還沒發現（題目要重送）
## --back=1  用存檔裡的憑證按「回到對戰」（配合先前 --quit_at 的客戶端，兩次要用同一個 XDG_DATA_HOME）；--button=1 從主選單按按鈕
## --steal=abc  帶著這張假憑證加入
## --shots=資料夾  客戶端把「回到對戰」的主選單、重新連線的視窗、回來之後的場面拍下來（要有畫面，不能 --headless）
## --wait_back=1  有人斷線時主機停下來等，等他回來才繼續（否則測試太快，還沒回來就打完了）
## --via=nearby｜code  客戶端從「附近的房間」或用房號加入
## --pass=AAAA  帶錯的通行碼（配合 --expect_closed=1）
## --rounds=2  打幾場
## --hold=6  主機從第幾回合起停下來想，不再回答；--concede=1 的客戶端這時候投降，對局要馬上結束（或換主機重新選）
## --ffa=1  主機把四人對戰設成各自為戰
## --sit=2  客戶端先換到這個位子（0 起算；四人時 2 是主機的隊友）

const Main := preload("res://scenes/main.tscn")
const DeckRules := preload("res://scripts/core/deck_rules.gd")

const PASS := "TEST"               # 兩邊是不同的程式，直接約好通行碼

var opts := {}
var held := -1
var main
var role := ""
var started := 0
var finished_rounds := 0
var requests := 0
var rng := RandomNumberGenerator.new()
var elapsed := 0.0
var max_time := 120.0
var waiting_return := false
var leaks := 0
var steals := 0
var bluffs := 0
var dropped := false
var _old_link = null


func _ready() -> void:
	Profile.save_path = "user://net_test.json"                 # 不碰玩家自己的存檔
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			opts[a.substr(2, a.find("=") - 2)] = a.substr(a.find("=") + 1)
	role = str(opts.get("role", "host"))
	max_time = float(opts.get("max", "120"))
	rng.seed = int(opts.get("seed", "1"))
	main = Main.instantiate()
	add_child(main)
	main.show_screen("online")
	Net.match_started.connect(_on_started)
	Net.request.connect(_on_request)
	Net.events.connect(_check_secret)
	Net.closed.connect(func(r):
		print("%s CLOSED %s" % [role, r])
		if role == "client":
			_done(3 if opts.get("expect_closed", "0") != "1" else 0))
	Net.chat_received.connect(func(w, t):
		print("%s CHAT %s: %s" % [role, w, t])
		if opts.has("wait_back") and main.view != null and w == "系統":
			if t.contains("斷線了"):
				main.view.autoplay = false
			elif t.contains("重新連上"):
				main.view.autoplay = true
				if not main.view.pending_req.is_empty():
					main.view._answer(main.view._auto_answer(main.view.pending_req))
		if t == "我想一下" and opts.has("concede") and main.view != null and main.view.can_concede():
			print("%s CONCEDE %.2f" % [role, elapsed])
			main.view.ui_concede()
			while main.view != null and main.view.hud.overlay == null:
				await get_tree().process_frame
			print("%s SEES RESULT %.2f" % [role, elapsed]))
	var port := int(opts.get("port", "24999"))
	var faction: String = CardDB.faction_ids[int(opts.get("faction", "0")) % CardDB.faction_ids.size()]
	var deck: Dictionary = DeckRules.starter(CardDB, faction)
	if opts.has("hero"):
		deck = deck.duplicate(true)
		deck["hero"] = opts["hero"]
	Profile.data["decks"] = [deck]
	if not deck["hero"] in Profile.data["heroes"]:
		Profile.data["heroes"].append(deck["hero"])
	Profile.data["settings"]["free_build"] = true          # 測試只看連線，不看收藏
	Profile.data["selected_deck"] = 0
	if role == "host":
		var err: String = Net.host(port, "主機", deck)
		Net.room_pass = PASS
		print("host HOST '%s'" % err)
		for i in range(1, 4):
			var humans := int(opts.get("humans", "1"))
			var ais := int(opts.get("ai", "0"))
			Net.set_seat_kind(i, "open" if i <= humans else ("ai" if i <= humans + ais else "closed"))
		Net.set_duo(not opts.has("ffa"))
		main.screen._build_lobby()
	else:
		await get_tree().create_timer(float(opts.get("delay", "1.0"))).timeout
		Net.joined.connect(func():
			print("%s JOINED seat=%d" % [role, Net.my_seat])
			if opts.get("fuzz", "0") == "1":
				_fuzz_lobby(deck)
			Net.send_chat("你好，我是%s" % opts.get("name", "客戶")))
		if opts.get("badhello", "0") == "1":
			CardDB.cards["fire_spirit"]["attack"] = 99
		Profile.data["name"] = str(opts.get("name", "客戶"))
		Net.return_started.connect(func():
			print("client RETURNING %.1f" % elapsed)
			if main.view != null and opts.has("shots"):
				Net._return_at = Net._now() + 20.0            # 在同一台電腦上一下就接回去了，等一下才拍得到
				await _shot("window"))
		if opts.has("steal"):
			Net.ticket = {"ip": "127.0.0.1", "port": port, "pass": PASS, "ticket": str(opts["steal"]), "host": "主機", "at": Time.get_unix_time_from_system()}
		if opts.has("back"):
			main.show_screen("menu")
			print("client CAN RETURN %s" % Net.can_return())
			await _shot("menu")
			main.show_screen("online")
			await _shot("online")
			main.show_screen("menu")
			if opts.has("button"):
				main.screen.find_children("*", "Button", true, false).filter(func(x): return x.text == "回到對戰")[0].pressed.emit()
			else:
				main.return_to_match()
			return
		match str(opts.get("via", "")):
			"nearby":                                          # 等「附近的房間」出現，按「加入這間」
				main.show_screen("online")
				var b: Button = null
				while b == null:
					await get_tree().create_timer(0.3).timeout
					var hit: Array = Net.discovery.list().filter(func(r): return r["port"] == port)
					if not hit.is_empty() and main.screen.rooms_box.get_child_count() > 0:
						for x in main.screen.rooms_box.find_children("*", "Button", true, false):
							if x.text == "加入這間" and not x.disabled:
								b = x
				print("client NEARBY %s" % str(Net.discovery.list().map(func(r): return "%s %s:%d %d/%d" % [r["name"], r["ip"], r["port"], r["taken"], r["seats"]])))
				b.pressed.emit()
			"code":                                            # 輸入房號
				main.show_screen("online")
				await get_tree().process_frame
				var code: String = Net.RoomCode.encode("127.0.0.1", port, PASS)
				var edit: LineEdit = main.screen.find_children("*", "LineEdit", true, false).filter(func(e): return e.placeholder_text.begins_with("XXXX"))[0]
				edit.text = "AAAA-AAAA"
				edit.text_submitted.emit(edit.text)
				print("client WRONG CODE → %s" % main.screen.status_label.text)
				edit.text = code.to_lower()
				edit.text_submitted.emit(edit.text)
				print("client CODE %s" % code)
			_:
				var err2: String = Net.join("127.0.0.1", int(opts.get("through", str(port))), str(opts.get("name", "客戶")), deck, str(opts.get("pass", PASS)))
				print("client JOIN '%s'" % err2)


func _shot(what: String) -> void:
	if not opts.has("shots"):
		return
	for i in 12:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [opts["shots"], what])


func _fuzz_lobby(deck: Dictionary) -> void:
	for bad in [null, 5, "x", [1, 2], {"hero": 3, "cards": [1]}, {"hero": "patty", "cards": {"fire_spirit": "a", "nope": 3, 5: 1e18}}, {"cards": {"rabbit": -4}}]:
		Net._c_deck.rpc_id(1, bad)
		Net._c_ready.rpc_id(1, bad)
		Net._c_chat.rpc_id(1, bad)
		Net._c_answer.rpc_id(1, bad, bad)
		Net._c_hello.rpc_id(1, bad, bad, bad, bad)
	Net._c_concede.rpc_id(1)
	Net.set_deck(deck)


func _process(delta: float) -> void:
	elapsed += delta
	if elapsed > max_time:
		var v = main.view
		print("%s TIMEOUT started=%d turn=%d requests=%d queue=%s lobby=%s" % [role, started, int(v.state.get("turn", 0)) if v != null else 0, requests, str(v.queue.size()) if v != null else "-", str(Net.start_blocker()) if role == "host" else "-"])
		_done(2)
		return
	if role == "client" and Net.my_seat >= 0 and main.view == null and Net.my_seat < Net.seats.size():
		var me: Dictionary = Net.seats[Net.my_seat]
		var want := int(opts.get("sit", "-1"))
		if want >= 0 and Net.my_seat != want:
			if Engine.get_process_frames() % 20 == 0:
				for bad in [0, 9, -1, "x", null, [2]]:       # 主機的位子、不存在的位子、亂填
					Net._c_move.rpc_id(1, bad)
				Net.move_to(want)
			return
		if not me.get("ready", false) and str(me.get("error", "")) == "" and Engine.get_process_frames() % 20 == 0:
			Net.set_ready(true)
	if role == "host" and main.view == null and started < int(opts.get("rounds", "1")):
		var open := 0
		for s in Net.seats:
			if s["kind"] == "open":
				open += 1
		if (open == 0 or started > 0) and Net.start_blocker() == "":
			print("host START '%s'" % Net.start_match(int(opts.get("seed", "1")) + started))
	if main.view != null and main.view.finished and not waiting_return:
		waiting_return = true
		finished_rounds += 1
		await get_tree().create_timer(1.0).timeout
		var res := []
		if main.view != null and main.view.hud.overlay != null:
			res = main.view.hud.overlay.find_children("*", "Label", true, false).map(func(l): return l.text.replace("\n", " "))
		print("%s FINISHED round=%d requests=%d turns=%d result=%s" % [role, finished_rounds, requests, int(main.view.state.get("turn", 0)) if main.view != null else -1, str(res.slice(0, 2))])
		print("%s RECAP %s" % [role, " ".join(res.slice(2))])      # 每個人看到的戰績要一樣
		if finished_rounds >= int(opts.get("rounds", "1")):
			await get_tree().create_timer(3.0 if role == "host" else 0.5).timeout
			_done(0)
			return
		main._leave_online()
		waiting_return = false


func _on_started(info: Dictionary) -> void:
	started += 1
	if (dropped or opts.has("back")) and opts.has("shots"):       # 回來之後先停住，拍完再繼續
		main.view.autoplay = false
		await get_tree().create_timer(3.0).timeout
		await _shot("back")
		print("client SHOT")
		_done(0)
		return
	main.view.autoplay = opts.get("fuzz", "0") != "1"
	main.view.base_speed = 30.0
	main.view.vfx.speed = 30.0
	print("%s MATCH %.1f you=%d players=%s" % [role, elapsed, int(info["you"]), str(info["players"].map(func(p): return "%s/%s/隊%d" % [p["name"], p["hero"], p["team"]]))])


## 送到這台電腦的事件裡，不該有別人才看得到的東西（手牌、盜竊區、偷了什麼、牌堆內容）
func _check_secret(batch: Array) -> void:
	if main.view == null:
		return
	var me: int = main.view.local_seat
	for ev in batch:
		if ev["t"] == "sync":
			for p in ev["state"]["players"]:
				if int(p["seat"]) != me and (p.has("hand") or p.has("stolen") or p.has("deck") and typeof(p["deck"]) == TYPE_ARRAY):
					leaks += 1
					print("%s LEAK state seat=%d" % [role, int(p["seat"])])
		elif ev["t"] == "steal":
			steals += 1
			if int(ev["seat"]) != me and (int(ev["from"]) != me or str(ev["src"]) == "deck") and ev.has("card") and str(ev["src"]) != "discard":
				leaks += 1
				print("%s LEAK steal %s" % [role, str(ev)])
		elif ev["t"] == "bluff":
			bluffs += 1
			if ev.has("real") or ev.has("card") or ev.has("uid"):
				leaks += 1
				print("%s LEAK bluff %s" % [role, str(ev)])


func _on_request(req: Dictionary) -> void:
	requests += 1
	if role == "host" and opts.has("leave_at") and requests >= int(opts["leave_at"]):
		print("host LEAVES mid-match")
		main._leave_online()
		_done(0)
		return
	if role == "client" and opts.has("quit_at") and requests >= int(opts["quit_at"]):
		print("client QUIT mid-match")
		get_tree().quit(0)
		return
	if role == "client" and opts.has("drop_at") and requests >= int(opts["drop_at"]) and not dropped:
		dropped = true
		print("client DROPS %.1f turn=%d asked=%s" % [elapsed, int(main.view.state.get("turn", 0)), req["kind"]])
		if opts.has("silent"):
			_old_link = Net._peer                              # 不關也不理它：主機以為還連著
			Net._peer = null
		Net._link_lost.call_deferred("測試")
		return
	if role == "host" and opts.has("hold") and req["kind"] == "action" and int(main.view.state.get("turn", 0)) >= int(opts["hold"]) and (held < 0 or not main.view.autoplay):
		main.view.autoplay = held >= 0                         # 主機停在自己的回合想很久；有人投降、重新問一次之後才動
		held = int(req["id"])
		print("host THINKING turn=%d id=%d alive=%s" % [int(main.view.state.get("turn", 0)), int(req["id"]), str(main.view.alive_seats())])
		Net.send_chat("我想一下")
	if opts.get("fuzz", "0") != "1":
		return
	var junk := [null, "abc", [], {}, -99, 1e30, NAN, [[1]], {"type": 5}, {"type": "play", "uid": "x"}, {"type": "attack", "attacker": [], "target": {}},
		{"type": "play"}, [null, null], true, Vector3.ONE, {"type": "device", "uid": -1}, {"type": "revive", "uid": 1.5}]
	Net._c_answer.rpc_id(1, "bad", 1)
	Net._c_answer.rpc_id(1, int(req["id"]) + 7, 1)
	var pick = junk[rng.randi_range(0, junk.size() - 1)]
	var legal = req.get("legal", {})
	if req["kind"] == "action" and not (legal.get("play", []) as Array).is_empty() and rng.randf() < 0.6:
		pick = {"type": "play", "uid": legal["play"][0]}
	Net._c_answer.rpc_id(1, int(req["id"]), pick)


func _done(code: int) -> void:
	print("%s DONE code=%d elapsed=%.1f steals_seen=%d bluffs=%d leaks=%d" % [role, code, elapsed, steals, bluffs, leaks])
	Net.leave()
	get_tree().quit(code)

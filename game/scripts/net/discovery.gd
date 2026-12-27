extends Node
## 尋找同一個區域網路裡的房間。
##
## 找房間的人每隔一會兒廣播一句「有人開房嗎？」，主機聽到就回一張小紙條（房名、人數、連接埠、通行碼）。
## 紙條上有通行碼，所以主機只回給同一個區網裡的人。
## 紙條來自網路上任何人，所以每個欄位都要整理過才使用；真正加入時仍由 Net 檢查版本與牌組。

signal rooms_changed

const Guard := preload("res://scripts/net/guard.gd")
const RoomCode := preload("res://scripts/net/room_code.gd")

const PORTS := [24676, 24677, 24678, 24679]      # 同一台電腦開好幾個主機時依序使用
const ASK := "cards-of-magic?1"
const TAG := "cards-of-magic!1"
const ASK_EVERY := 1.5
const FORGET_AFTER := 5.0
const MAX_ROOMS := 12
const MAX_BYTES := 1024

var rooms := {}                   # "ip:port" -> {ip, port, name, taken, seats, playing, hash, seen}
var searching := false

var _host_sock: PacketPeerUDP = null
var _ask_sock: PacketPeerUDP = null
var _next := 0.0
var _by := 0
var _describe := Callable()       # 主機：回傳目前房間資訊的 Dictionary


## 主機開始回應附近的人；describe 每次被問到時呼叫。回傳是否成功
func announce(describe: Callable) -> bool:
	quiet()
	for p in PORTS:
		var s := PacketPeerUDP.new()
		if s.bind(p) == OK:
			_host_sock = s
			_describe = describe
			return true
	return false


func quiet() -> void:
	if _host_sock != null:
		_host_sock.close()
	_host_sock = null


## by 是開始搜尋的畫面：換畫面時新舊兩個會短暫並存，舊的離開不能把新的搜尋關掉
func search(by: Object = null) -> void:
	_by = by.get_instance_id() if by != null else 0
	if searching:
		return
	rooms.clear()
	_ask_sock = PacketPeerUDP.new()
	_ask_sock.set_broadcast_enabled(true)
	if _ask_sock.bind(0) != OK:
		_ask_sock = null
		return
	searching = true
	_next = 0.0


func stop_search(by: Object = null) -> void:
	if by != null and by.get_instance_id() != _by:
		return
	searching = false
	if _ask_sock != null:
		_ask_sock.close()
	_ask_sock = null
	rooms.clear()


func list() -> Array:
	var out := rooms.values()
	out.sort_custom(func(a, b): return str(a["name"]) + str(a["ip"]) < str(b["name"]) + str(b["ip"]))
	return out


func _exit_tree() -> void:
	quiet()
	stop_search()


func _process(_delta: float) -> void:
	if _host_sock != null:
		_answer_asks()
	if searching:
		_hear_rooms()


func _answer_asks() -> void:
	var budget := 32                                   # 一幀最多回這麼多，避免被灌爆
	while _host_sock.get_available_packet_count() > 0 and budget > 0:
		budget -= 1
		var data := _host_sock.get_packet()
		if data.size() != ASK.length() or data.get_string_from_ascii() != ASK:
			continue
		if not Guard.is_nearby(_host_sock.get_packet_ip(), IP.get_local_addresses()):
			continue
		var d: Dictionary = _describe.call()
		d["tag"] = TAG
		_host_sock.set_dest_address(_host_sock.get_packet_ip(), _host_sock.get_packet_port())
		_host_sock.put_packet(JSON.stringify(d).to_utf8_buffer())


func _hear_rooms() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now >= _next:
		_next = now + ASK_EVERY
		for to in _targets():
			for p in PORTS:
				_ask_sock.set_dest_address(to, p)
				_ask_sock.put_packet(ASK.to_ascii_buffer())
	var changed := false
	var budget := 64
	while _ask_sock.get_available_packet_count() > 0 and budget > 0:
		budget -= 1
		var data := _ask_sock.get_packet()
		var ip := _ask_sock.get_packet_ip()
		if data.size() > MAX_BYTES:
			continue
		var r := _clean(data.get_string_from_utf8(), ip)
		if r.is_empty():
			continue
		var key := "%s:%d" % [r["id"], r["port"]]          # 同一個房間可能從好幾張網卡回答，只留一筆
		if not rooms.has(key) and rooms.size() >= MAX_ROOMS:
			continue
		r["seen"] = now
		var old: Dictionary = rooms.get(key, {})
		if not old.is_empty() and old["ip"] != "127.0.0.1" and ip == "127.0.0.1":
			r["ip"] = old["ip"]
		if old.is_empty() or old["name"] != r["name"] or old["taken"] != r["taken"] or old["seats"] != r["seats"] or old["playing"] != r["playing"]:
			changed = true
		rooms[key] = r
	for key in rooms.keys():
		if now - float(rooms[key]["seen"]) > FORGET_AFTER:
			rooms.erase(key)
			changed = true
	if changed:
		rooms_changed.emit()


## 廣播位址：全域廣播、每張網卡的 /24 廣播，以及自己（同一台電腦開兩個遊戲）
func _targets() -> Array:
	var out := ["255.255.255.255", "127.0.0.1"]
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			var b := a.substr(0, a.rfind(".")) + ".255"
			if not b in out and out.size() < 8:
				out.append(b)
	return out


func _clean(text: String, ip: String) -> Dictionary:
	if not text.begins_with("{"):
		return {}
	var j := JSON.new()
	if j.parse(text) != OK or typeof(j.data) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = j.data
	if str(d.get("tag", "")) != TAG:
		return {}
	for k in ["port", "taken", "seats"]:
		if typeof(d.get(k)) != TYPE_FLOAT or not is_finite(d[k]):
			return {}
	var port := int(d["port"])
	if port < 1024 or port > 65535:
		return {}
	var who := str(d.get("name", "")).strip_edges().replace("\n", " ").replace("\r", " ").left(16)
	var pass_code := RoomCode.normalize(str(d.get("pass", "")).left(8))
	return {"ip": ip, "port": port, "pass": pass_code if RoomCode.is_pass(pass_code) else "", "id": str(d.get("id", ip)).left(16), "name": who if who != "" else "玩家",
		"taken": clampi(int(d["taken"]), 0, clampi(int(d["seats"]), 0, 4)), "seats": clampi(int(d["seats"]), 0, 4),
		"playing": d.get("playing") == true, "hash": str(d.get("hash", "")).left(40)}

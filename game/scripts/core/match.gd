extends Node
## 一場對戰：在本機（單機或連線主機）執行規則引擎，把事件分送給各座位。

signal events(batch: Array)       # 本機視角的事件（已過濾他人手牌）
signal request(req: Dictionary)   # 需要本機玩家回答的詢問
signal ended(winner: int)

const EngineScript := preload("res://scripts/core/engine.gd")
const AIScript := preload("res://scripts/core/ai.gd")
const LocalController := preload("res://scripts/core/local_controller.gd")
const RemoteController := preload("res://scripts/net/remote_controller.gd")
const LOG_KEPT := 40               # 回來的玩家看得到最近幾行紀錄

var E = null
var local_seat := -1
var local_ctl = null
var remotes := {}        # seat -> RemoteController
var seats: Array = []
var aborted := false
var _log: Array = []


## seat_list: [{"kind": "local"/"ai"/"remote", "name", "hero", "deck": [卡牌 id], "peer": int, "ai_level": int}]
## teams：四人時分兩隊（2 對 2）；false 是各自為戰
func start(seat_list: Array, seed_value := -1, scenario := {}, teams := true) -> void:
	seats = seat_list
	var cfg := {"seed": seed_value if seed_value >= 0 else randi(), "players": [], "teams": teams}
	for s in seat_list:
		cfg["players"].append({"name": str(s["name"]), "hero": str(s["hero"]), "deck": (s["deck"] as Array).duplicate()})
	if not scenario.is_empty():
		cfg["scenario"] = scenario
	E = EngineScript.new()
	E.setup(CardDB, cfg)
	for i in seat_list.size():
		var s: Dictionary = seat_list[i]
		match str(s.get("kind", "ai")):
			"local":
				local_seat = i
				local_ctl = LocalController.new()
				local_ctl.requested.connect(func(r): request.emit(r))
				E.set_controller(i, local_ctl)
			"remote":
				var rc = RemoteController.new(int(s["peer"]), i)
				rc.nobody_else = nobody_else.bind(i)
				remotes[i] = rc
				E.set_controller(i, rc)
			_:
				E.set_controller(i, AIScript.new(randi(), int(s.get("ai_level", 1))))
	E.flushed.connect(_on_flushed)
	_run.call_deferred()


func info() -> Dictionary:
	var plist := []
	for i in seats.size():
		var s: Dictionary = seats[i]
		var hid := str(s["hero"])
		plist.append({"seat": i, "team": E.players[i].team, "name": str(s["name"]), "hero": hid, "faction": str(CardDB.card(hid).get("faction", "")), "kind": str(s.get("kind", "ai"))})
	return {"you": local_seat, "players": plist}


func _run() -> void:
	await E.run()
	if not aborted:
		ended.emit(int(E.winner))


func _on_flushed(batch: Array) -> void:
	if aborted:
		return
	_log.append_array(batch.filter(func(ev): return ev["t"] == "log"))
	_log = _log.slice(-LOG_KEPT)
	events.emit(E.filter_batch(batch, local_seat))
	for seat in remotes:
		var rc = remotes[seat]
		if rc.connected:
			Net.send_events(rc.peer_id, E.filter_batch(batch, seat))


func answer(req_id: int, ans) -> void:
	if local_ctl != null:
		local_ctl.answer(req_id, ans)


func remote_answer(peer_id: int, req_id: int, ans) -> void:
	for seat in remotes:
		if remotes[seat].peer_id == peer_id:
			remotes[seat].receive(req_id, ans)


func concede(seat: int) -> void:
	if E == null or E.game_over:
		return
	E.concede(seat)                    # 引擎自己會放掉正在等的詢問


## 除了這個座位，場上已經沒有連著線的真人在打（都倒下、投降或斷線了）
func nobody_else(seat: int) -> bool:
	for p in E.alive_players():
		if p.seat != seat and not (p.seat in E.conceded) and (p.seat == local_seat or remotes.has(p.seat) and remotes[p.seat].connected):
			return false
	return true


func peer_dropped(peer_id: int) -> int:
	for seat in remotes:
		if remotes[seat].peer_id == peer_id and remotes[seat].connected:
			remotes[seat].drop()
			return seat
	return -1


## 斷線的玩家用新的連線回到自己的位子。回傳還沒被發現斷掉的舊連線（沒有就是 0）
func come_back(seat: int, peer_id: int) -> int:
	return remotes[seat].come_back(peer_id)


## 讓剛回來的玩家看到現在的局面：最近的紀錄、整個場面，還有等著他回答的題目
func catch_up(seat: int) -> void:
	var rc = remotes[seat]
	Net.send_events(rc.peer_id, E.filter_batch(_log + [{"t": "sync"}], seat))
	if not rc.unanswered().is_empty():
		Net.send_request(rc.peer_id, rc.unanswered())


## 中止對戰（離開畫面時呼叫）：讓引擎協程結束，避免懸置
func abort() -> void:
	aborted = true
	if E != null:
		E.game_over = true
		if local_ctl != null:
			local_ctl.concede()
		for seat in remotes:
			remotes[seat].concede()

extends RefCounted
## 主機端代表遠端玩家的控制器：把詢問送給該玩家，等回覆。
## 對方斷線後改由 AI 代打（含正在等待的那一題），連回來就把後面的詢問交還給他。

const AIScript := preload("res://scripts/core/ai.gd")

const HOLD := 45.0                 # 場上沒有別的真人時，等斷線的人這麼多秒才代打，不然電腦會一口氣把整場打完

signal _answered(ans)

var peer_id := 0
var seat := -1
var connected := true
var conceded := false
var fallback
var nobody_else := Callable()      # 場上還有沒有別的真人在打
var _dropped_at := 0
var pending_id := -1
var _last_req := {}
var _engine = null


func _init(peer: int, seat_index: int) -> void:
	peer_id = peer
	seat = seat_index
	fallback = AIScript.new(randi(), 1)


func decide(E, req: Dictionary):
	_engine = E
	if conceded:
		return null
	var wait := _hold_left()
	if not connected and wait <= 0.0:
		return fallback.decide(E, req)
	pending_id = int(req["id"])
	_last_req = req
	if connected:
		Net.send_request(peer_id, req)
	else:
		_stand_in_later(wait)
	var ans = await _answered
	return ans


func receive(req_id: int, ans) -> void:
	if req_id != pending_id:
		return
	pending_id = -1
	_answered.emit(ans)


func drop() -> void:
	connected = false
	_dropped_at = Time.get_ticks_msec()
	if pending_id >= 0:
		_stand_in_later(_hold_left())


## 還要等他多久（秒）
func _hold_left() -> float:
	return HOLD - (Time.get_ticks_msec() - _dropped_at) / 1000.0 if nobody_else.is_valid() and nobody_else.call() else 0.0


## 等不到人就由 AI 回答正在等的那一題
func _stand_in_later(wait: float) -> void:
	var id := pending_id
	if wait > 0.0:
		await Engine.get_main_loop().create_timer(wait).timeout
	if pending_id == id and not connected:
		pending_id = -1
		_answered.emit(fallback.decide(_engine, _last_req))


## 用新的連線回來了。舊連線如果還沒被發現斷掉，回傳它的編號，否則回傳 0
func come_back(peer: int) -> int:
	var old := peer_id if connected else 0
	peer_id = peer
	connected = true
	return old


## 還在等他回答的那一題（舊連線還沒被發現斷掉就先回來，或大家在等他），要重新送一次
func unanswered() -> Dictionary:
	return _last_req if pending_id >= 0 else {}


## 之後都不再詢問；事件照常傳送，對方可以繼續觀戰
func concede() -> void:
	conceded = true
	release()


## 放掉正在等待的詢問（引擎用預設答案繼續）；對方晚到的回答會因為編號不符被略過
func release() -> void:
	if pending_id >= 0:
		pending_id = -1
		_answered.emit(null)

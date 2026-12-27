extends RefCounted
## 主機端代表遠端玩家的控制器：把詢問送給該玩家，等回覆。
## 對方斷線後改由 AI 代打（含正在等待的那一題），連回來就把後面的詢問交還給他。

const AIScript := preload("res://scripts/core/ai.gd")

signal _answered(ans)

var peer_id := 0
var seat := -1
var connected := true
var conceded := false
var fallback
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
	if not connected:
		return fallback.decide(E, req)
	pending_id = int(req["id"])
	_last_req = req
	Net.send_request(peer_id, req)
	var ans = await _answered
	return ans


func receive(req_id: int, ans) -> void:
	if req_id != pending_id:
		return
	pending_id = -1
	_answered.emit(ans)


func drop() -> void:
	connected = false
	if pending_id >= 0:
		pending_id = -1
		_answered.emit(fallback.decide(_engine, _last_req))


## 用新的連線回來了。舊連線如果還沒被發現斷掉，回傳它的編號，否則回傳 0
func come_back(peer: int) -> int:
	var old := peer_id if connected else 0
	peer_id = peer
	connected = true
	return old


## 還在等他回答的那一題（舊連線還沒被發現斷掉就先回來時才會有），要重新送一次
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

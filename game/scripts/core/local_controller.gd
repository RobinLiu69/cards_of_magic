extends RefCounted
## 本機玩家的控制器：把引擎的詢問轉給對戰畫面，等玩家回答。

signal requested(req: Dictionary)
signal _answered(ans)

var pending_id := -1
var conceded := false


func decide(_E, req: Dictionary):
	if conceded:
		return null
	pending_id = int(req["id"])
	requested.emit(req.duplicate(true))
	var ans = await _answered
	return ans


func answer(req_id: int, ans) -> void:
	if req_id != pending_id:
		return
	pending_id = -1
	_answered.emit(ans)


## 之後都不再詢問（離開對戰時用）
func concede() -> void:
	conceded = true
	release()


## 放掉正在等待的詢問（引擎會用預設答案繼續）
func release() -> void:
	if pending_id >= 0:
		pending_id = -1
		_answered.emit(null)

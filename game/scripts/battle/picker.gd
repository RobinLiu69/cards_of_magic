extends RefCounted
## 滑鼠指到場上哪個單位。照玩家看到的畫面判斷，不用碰撞箱：
## 1. 腳邊的數字（永遠畫在最上層，也最常被點）
## 2. 模型實際的形狀，前面的擋住後面的
## 3. 都沒有就找附近最近的：身體周圍、腳下的圓環，再放寬 MARGIN 個像素

const MARGIN := 30.0          # 以 900 高的畫面為準


## clickable：現在點了有作用的單位優先。準確指到的不會被旁邊的寬容範圍搶走，免得誤攻擊
static func pick(camera: Camera3D, nodes: Array, mouse: Vector2, clickable: Callable):
	var from := camera.project_ray_origin(mouse)
	var dir := camera.project_ray_normal(mouse)
	var live := nodes.filter(func(n): return n.pickable and not camera.is_position_behind(n.global_position))
	var useful := live.filter(clickable)
	var hit = _exact(camera, useful, mouse, from, dir)
	if hit == null:
		hit = _exact(camera, live, mouse, from, dir)
	if hit == null:
		hit = _near(camera, useful, mouse)
	if hit == null:
		hit = _near(camera, live, mouse)
	return hit


static func _exact(camera: Camera3D, nodes: Array, mouse: Vector2, from: Vector3, dir: Vector3):
	var best = null
	var best_d := 1.0
	for n in nodes:
		var d: float = n.seal_distance(camera, mouse)
		if d < best_d:
			best = n
			best_d = d
	if best != null:
		return best
	best_d = INF
	for n in nodes:
		var d2: float = n.ray_distance(from, dir)
		if d2 < best_d:
			best = n
			best_d = d2
	return best


static func _near(camera: Camera3D, nodes: Array, mouse: Vector2):
	var margin := MARGIN * camera.get_viewport().get_visible_rect().size.y / 900.0
	var best = null
	var best_d := 2.0
	for n in nodes:
		var d: float = n.near_distance(camera, mouse, margin)
		if d < best_d:
			best = n
			best_d = d
	return best

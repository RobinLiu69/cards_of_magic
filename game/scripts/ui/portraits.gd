extends Node
## 卡圖產生器（自動載入單例 Portraits）：在離屏視窗把 3D 模型拍成肖像，存成貼圖供卡牌使用。
## 無畫面模式（headless）下不運作，卡牌會改用文字圖樣。

signal portrait_ready(id: String, tex: Texture2D)

const MF := preload("res://scripts/battle/monster_factory.gd")
const CardView := preload("res://scripts/ui/card_view.gd")
const SIZE := Vector2i(352, 224)

var cache := {}
var queue: Array = []
var busy := false
var enabled := true
var vp: SubViewport
var stage: Node3D
var cam: Camera3D


func _ready() -> void:
	enabled = DisplayServer.get_name() != "headless"
	if not enabled:
		return
	CardView.portrait_provider = self
	vp = SubViewport.new()
	vp.size = SIZE
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(vp)
	stage = Node3D.new()
	vp.add_child(stage)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.72, 0.85)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	stage.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.95, 0.88)
	key.light_energy = 1.3
	key.rotation_degrees = Vector3(-38, 150, 0)
	stage.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.6, 0.65, 1.0)
	rim.light_energy = 0.9
	rim.rotation_degrees = Vector3(-25, -20, 0)
	stage.add_child(rim)
	cam = Camera3D.new()
	cam.fov = 32.0
	stage.add_child(cam)
	cam.current = true


func get_portrait(id: String):
	if not enabled:
		return null
	if cache.has(id):
		return cache[id]
	if not (id in queue):
		queue.append(id)
		if not busy:
			_work.call_deferred()
	return null


func _model(id: String) -> Node3D:
	var d: Dictionary = CardDB.card(id)
	if CardDB.heroes.has(id):
		return MF.hero(id, d.get("faction"))
	if str(d.get("type", "")) == "device":
		return MF.device(id)
	return MF.build(id)


func _work() -> void:
	if busy:
		return
	busy = true
	while not queue.is_empty():
		var id: String = queue.pop_front()
		if cache.has(id):
			continue
		var model := _model(id)
		stage.add_child(model)
		var box := _bounds(model)
		var center := box.get_center()
		var is_hero: bool = CardDB.heroes.has(id)
		if is_hero:                         # 英雄拍半身
			center = Vector3(0, 1.62, 0)
			box = AABB(Vector3(-0.8, 1.05, -0.4), Vector3(1.6, 1.15, 0.8))
		var tan_v := tan(deg_to_rad(cam.fov * 0.5))
		var aspect := float(SIZE.x) / SIZE.y
		var need := maxf(box.size.y * 0.5, maxf(box.size.x, box.size.z) * 0.46 / aspect)
		var dist := need / tan_v * 1.12 + maxf(box.size.x, box.size.z) * 0.35
		cam.position = center + Vector3(0.52, 0.28, -1.0).normalized() * dist
		cam.look_at(center, Vector3.UP)
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		for i in 8:                          # 等幾幀讓粒子長出來
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		model.queue_free()
		await get_tree().process_frame
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			var tex := ImageTexture.create_from_image(img)
			cache[id] = tex
			portrait_ready.emit(id, tex)
	busy = false


## 模型所有網格的外框（不含粒子）
func _bounds(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			var b := mi.global_transform * mi.mesh.get_aabb()
			if first:
				out = b
				first = false
			else:
				out = out.merge(b)
	if first:
		out = AABB(Vector3(-0.5, 0, -0.5), Vector3(1, 1, 1))
	return out

extends Node3D
## 場上單位（英雄、召喚物、裝置）的 3D 外觀、狀態標示與動畫。

signal clicked(node)
signal hovered(node, on)

const MF := preload("res://scripts/battle/monster_factory.gd")
const UiTheme := preload("res://scripts/ui/ui_theme.gd")
const VFX := preload("res://scripts/battle/vfx.gd")

var uid := -1
var card_id := ""
var owner_seat := -1
var click_pos := Vector2.ZERO      # 最近一次點擊的畫面座標
var kind := "summon"      # summon / hero / device
var info := {}
var team_color := Color.WHITE
var facing := Vector3.FORWARD

var holder: Node3D        # 模型外層（攻擊位移用）
var model: Node3D
var base: MeshInstance3D
var ring: MeshInstance3D
var ring_mat: StandardMaterial3D
var body: StaticBody3D
var plate: Node3D
var atk_label: Label3D
var hp_label: Label3D
var shield_label: Label3D
var shield_gem: Sprite3D
var status_label: Label3D
var name_label: Label3D
var zzz: Label3D
var taunt_ring: MeshInstance3D
var bubble: MeshInstance3D
var bubble_mat: ShaderMaterial
var meshes: Array = []
var wings: Array = []
var spins: Array = []
var height := 1.5
var floating := false
var dying := false
var highlight := ""
var hover_on := false
var time := 0.0
var _flash_mat: StandardMaterial3D
var _base_y := 0.0

static var _gem_tex: Texture2D


func setup(data: Dictionary, unit_kind: String, color: Color, face: Vector3) -> void:
	info = data.duplicate()
	uid = int(data.get("uid", -1))
	card_id = str(data.get("id", ""))
	owner_seat = int(data.get("owner", -1))
	kind = unit_kind
	team_color = color
	facing = face
	time = randf() * 10.0
	holder = Node3D.new()
	add_child(holder)
	match kind:
		"hero":
			var faction = CardDB.heroes.get(card_id, {}).get("faction")
			model = MF.hero(card_id, faction)
		"device":
			model = MF.device(card_id)
		_:
			model = MF.build(card_id)
	holder.add_child(model)
	height = float(model.get_meta("height", 1.5))
	floating = bool(model.get_meta("float", false))
	_collect(model)
	_face(face)
	_build_base()
	_build_plate()
	_build_status()
	_build_body()
	update_info(data)


func _collect(n: Node) -> void:
	for c in n.get_children():
		if c is MeshInstance3D:
			meshes.append(c)
		if c.name.begins_with("Wing"):
			wings.append(c)
		if c.name == "Spin":
			spins.append(c)
		_collect(c)


func _face(face: Vector3) -> void:
	var flat := Vector3(face.x, 0, face.z)
	if flat.length() < 0.01:
		return
	# 模型面向 -Z；讓 -Z 對準 face
	holder.rotation.y = atan2(-flat.x, -flat.z)


static func gem_texture() -> Texture2D:
	if _gem_tex != null:
		return _gem_tex
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.add_point(0.78, Color(0.85, 0.85, 0.85, 1))
	g.add_point(0.86, Color(0.2, 0.2, 0.2, 1))
	g.set_color(g.get_point_count() - 1, Color(0, 0, 0, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	_gem_tex = t
	return t


func _build_base() -> void:
	var r := 0.85 if kind == "hero" else (0.38 if kind == "device" else 0.6)
	base = MeshInstance3D.new()
	base.mesh = MF.cyl(r, r * 1.08, 0.1, 28)
	base.material_override = MF.mat(Color(0.16, 0.14, 0.18), 0.0, 0.6, 0.3)
	base.position = Vector3(0, 0.05, 0)
	add_child(base)
	var trim := MeshInstance3D.new()
	trim.mesh = MF.torus(r * 0.98, r * 1.08)
	trim.material_override = MF.mat(team_color, 1.2, 0.4, 0.5)
	trim.position = Vector3(0, 0.1, 0)
	trim.scale = Vector3(1, 0.5, 1)
	add_child(trim)
	ring = MeshInstance3D.new()
	ring.mesh = MF.torus(r * 1.15, r * 1.32)
	ring_mat = VFX.add_mat(Color(0.4, 1.0, 0.5, 0.0), 2.5)
	ring.material_override = ring_mat
	ring.position = Vector3(0, 0.06, 0)
	ring.scale = Vector3(1, 0.25, 1)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	taunt_ring = MeshInstance3D.new()
	taunt_ring.mesh = MF.torus(r * 1.2, r * 1.42)
	taunt_ring.material_override = MF.mat(Color(0.95, 0.72, 0.28), 0.5, 0.35, 0.85)
	taunt_ring.scale = Vector3(1, 0.9, 1)
	taunt_ring.position = Vector3(0, 0.12, 0)
	taunt_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	taunt_ring.visible = false
	add_child(taunt_ring)


func _label(size: int, color: Color, outline := 10) -> Label3D:
	var l := Label3D.new()
	l.font = UiTheme.font(900)
	l.font_size = size
	l.outline_size = outline
	l.modulate = color
	l.outline_modulate = Color(0.03, 0.02, 0.04)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.pixel_size = 0.006
	l.render_priority = 6
	l.outline_render_priority = 5
	return l


func _gem(color: Color, scale_value := 0.5) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = gem_texture()
	s.modulate = color
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.no_depth_test = true
	s.pixel_size = 0.0105 * scale_value
	s.render_priority = 4
	s.shaded = false
	return s


func _build_plate() -> void:
	plate = Node3D.new()
	add_child(plate)
	var hero := kind == "hero"
	plate.position = Vector3(0, 0.25, 0.95 if hero else 0.72)
	var gs := 0.85 if hero else 0.62
	var fs := 64 if hero else 48
	if kind == "summon":
		var ag := _gem(Color(0.95, 0.55, 0.12), gs)
		ag.position = Vector3(-0.36, 0, 0)
		plate.add_child(ag)
		atk_label = _label(fs, Color.WHITE)
		atk_label.position = ag.position
		plate.add_child(atk_label)
	var hx := 0.0 if hero else 0.36
	var hg := _gem(Color(0.86, 0.15, 0.18), gs)
	hg.position = Vector3(hx, 0, 0)
	plate.add_child(hg)
	hp_label = _label(fs, Color.WHITE)
	hp_label.position = hg.position
	plate.add_child(hp_label)
	shield_gem = _gem(Color(0.3, 0.6, 1.0), gs * 0.85)
	shield_gem.position = Vector3(hx + (0.5 if hero else 0.36), 0.18, 0)
	plate.add_child(shield_gem)
	shield_label = _label(int(fs * 0.85), Color.WHITE)
	shield_label.position = shield_gem.position
	plate.add_child(shield_label)
	if kind == "device":
		hg.modulate = Color(0.55, 0.45, 0.9)
		plate.position = Vector3(0, 0.15, 0.5)
		shield_gem.visible = false
		shield_label.visible = false


func _build_status() -> void:
	status_label = _label(34, Color(1.0, 0.9, 0.55), 8)
	status_label.position = Vector3(0, height + 0.45, 0)
	add_child(status_label)
	zzz = _label(44, Color(0.6, 0.85, 1.0), 8)
	zzz.text = "z z"
	zzz.position = Vector3(0.35, height + 0.2, 0)
	zzz.visible = false
	add_child(zzz)
	bubble = MeshInstance3D.new()
	bubble.mesh = MF.sphere(1.0, 24)
	bubble_mat = ShaderMaterial.new()
	bubble_mat.shader = VFX.fresnel_shader()
	bubble_mat.set_shader_parameter("color", Color(0.35, 0.65, 1.0))
	bubble_mat.set_shader_parameter("alpha", 0.5)
	bubble.material_override = bubble_mat
	bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var br := maxf(0.75, height * 0.55)
	bubble.scale = Vector3(br * 0.9, br, br * 0.9)
	bubble.position = Vector3(0, height * 0.5, 0)
	bubble.visible = false
	add_child(bubble)


func _build_body() -> void:
	body = StaticBody3D.new()
	body.input_ray_pickable = true
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.9 if kind == "hero" else (0.45 if kind == "device" else 0.65)
	shape.height = height + 0.3
	cs.shape = shape
	cs.position = Vector3(0, (height + 0.3) * 0.5, 0)
	body.add_child(cs)
	add_child(body)
	body.input_event.connect(_on_input_event)
	body.mouse_entered.connect(func():
		hover_on = true
		hovered.emit(self, true)
		_refresh_ring())
	body.mouse_exited.connect(func():
		hover_on = false
		hovered.emit(self, false)
		_refresh_ring())


func _on_input_event(_cam, event: InputEvent, _pos, _normal, _idx) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		click_pos = (event as InputEventMouseButton).position
		clicked.emit(self)


# ---------------------------------------------------------------- 狀態

func update_info(data: Dictionary) -> void:
	for k in data:
		info[k] = data[k]
	var hp := int(info.get("hp", 0))
	if kind == "device":
		var uses := int(info.get("uses", 0))
		hp_label.text = "∞" if uses <= 0 else str(uses)
		var st := str(info.get("stored", ""))
		status_label.text = ("存：" + CardDB.card_name(st)) if st != "" else ""
		status_label.position = Vector3(0, height + 0.15, 0)
		return
	hp_label.text = str(hp)
	var max_hp := int(info.get("max_hp", hp))
	var base_hp := int(info.get("base_hp", max_hp))
	if kind == "hero":
		hp_label.modulate = Color.WHITE if hp >= max_hp else (Color(1, 0.75, 0.7) if hp > 6 else Color(1, 0.45, 0.4))
	else:
		hp_label.modulate = Color(1, 0.55, 0.5) if hp < max_hp else (Color(0.6, 1.0, 0.6) if max_hp > base_hp else Color.WHITE)
	if atk_label != null:
		var atk := int(info.get("atk", 0))
		atk_label.text = str(atk)
		var base_atk := int(info.get("base_atk", atk))
		atk_label.modulate = Color(0.6, 1.0, 0.6) if atk > base_atk else (Color(1, 0.6, 0.55) if atk < base_atk else Color.WHITE)
	var sh := int(info.get("shield", 0))
	shield_label.text = str(sh)
	shield_gem.visible = sh > 0
	shield_label.visible = sh > 0
	var statuses := []
	if info.get("invincible", false):
		statuses.append("無敵")
	if info.get("undying", false):
		statuses.append("不死")
	if info.get("reversal", false):
		statuses.append("疫轉")
	if info.get("charge", false) and kind == "summon":
		statuses.append("快攻")
	if info.get("taunt", false):
		statuses.append("嘲諷")
	status_label.text = " ".join(statuses)
	taunt_ring.visible = bool(info.get("taunt", false))
	zzz.visible = bool(info.get("sick", false))
	var inv := bool(info.get("invincible", false))
	bubble.visible = inv or sh > 0
	bubble_mat.set_shader_parameter("color", Color(1.0, 0.85, 0.35) if inv else Color(0.35, 0.65, 1.0))
	bubble_mat.set_shader_parameter("alpha", 0.75 if inv else clampf(0.18 + sh * 0.06, 0.2, 0.55))


func set_highlight(mode: String) -> void:
	highlight = mode
	_refresh_ring()


func _refresh_ring() -> void:
	var c := Color(0, 0, 0, 0)
	match highlight:
		"act":
			c = Color(0.35, 1.0, 0.45, 0.85)
		"target":
			c = Color(1.0, 0.3, 0.25, 0.9)
		"friendly":
			c = Color(0.4, 0.9, 1.0, 0.9)
		"selected":
			c = Color(1.0, 0.85, 0.3, 1.0)
	if hover_on:
		if c.a <= 0.0:
			c = Color(1, 1, 1, 0.45)
		else:
			c = c.lerp(Color.WHITE, 0.35)
	ring_mat.albedo_color = Color(c.r * 2.5, c.g * 2.5, c.b * 2.5, c.a)


func top_position() -> Vector3:
	return global_position + Vector3(0, height + 0.3, 0)


func center_position() -> Vector3:
	return global_position + Vector3(0, height * 0.55 + (0.2 if floating else 0.0), 0)


# ---------------------------------------------------------------- 動畫

func _process(delta: float) -> void:
	time += delta
	if dying:
		return
	if floating:
		holder.position.y = 0.12 + sin(time * 2.0) * 0.12
	else:
		var s := 1.0 + sin(time * 2.2) * 0.015
		model.scale = Vector3(1.0, s, 1.0)
	for sp in spins:
		if is_instance_valid(sp):
			sp.rotation.y += delta * 1.6
	for i in wings.size():
		var w: Node3D = wings[i]
		if is_instance_valid(w):
			var sgn := 1.0 if w.name.ends_with("1") else -1.0
			w.rotation.z = sgn * (deg_to_rad(20) + sin(time * 9.0) * deg_to_rad(28))
	if zzz.visible:
		zzz.position.y = height + 0.2 + sin(time * 1.5) * 0.08
	var pulse := 0.75 + 0.25 * sin(time * 5.0)
	if highlight != "" or hover_on:
		ring.scale = Vector3(1.0 + 0.04 * pulse, 0.25, 1.0 + 0.04 * pulse)


func appear(speed := 1.0) -> void:
	holder.scale = Vector3.ONE * 0.05
	holder.position.y = -0.6
	var tw := create_tween().set_parallel(true)
	tw.tween_property(holder, "scale", Vector3.ONE, 0.55 / speed).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "position:y", 0.12 if floating else 0.0, 0.5 / speed).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	plate.scale = Vector3.ZERO
	tw.tween_property(plate, "scale", Vector3.ONE, 0.3 / speed).set_delay(0.35 / speed)


## 近戰撲擊：await 到命中的瞬間（之後自己回位）
func lunge(target: Vector3, speed := 1.0, ranged := false) -> void:
	var start := holder.position
	var dir := target - global_position
	dir.y = 0
	var local_dir := dir.normalized()
	var dist := dir.length()
	var tw := create_tween()
	if ranged:
		tw.tween_property(holder, "position", start - local_dir * 0.25 + Vector3(0, 0.25, 0), 0.16 / speed).set_ease(Tween.EASE_OUT)
		tw.tween_property(holder, "position", start, 0.22 / speed)
		await get_tree().create_timer(0.16 / speed, false).timeout
		return
	var reach := maxf(dist - 1.0, dist * 0.55)
	tw.tween_property(holder, "position", start - local_dir * 0.35 + Vector3(0, 0.1, 0), 0.14 / speed).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "position", start + local_dir * reach + Vector3(0, 0.35, 0), 0.16 / speed).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(holder, "position", start, 0.3 / speed).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC).set_delay(0.06 / speed)
	await get_tree().create_timer(0.3 / speed, false).timeout


func hit_react(speed := 1.0, color := Color(1, 0.15, 0.1)) -> void:
	if _flash_mat == null:
		_flash_mat = StandardMaterial3D.new()
		_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_mat.albedo_color = Color(color.r, color.g, color.b, 0.9)
	for m in meshes:
		if is_instance_valid(m):
			m.material_overlay = _flash_mat
	var tw := create_tween()
	tw.tween_property(_flash_mat, "albedo_color:a", 0.0, 0.35 / speed)
	tw.tween_callback(func():
		for m in meshes:
			if is_instance_valid(m):
				m.material_overlay = null)
	var t2 := create_tween()
	var p := holder.position
	for i in 4:
		t2.tween_property(holder, "position", p + Vector3(randf_range(-0.12, 0.12), 0, randf_range(-0.12, 0.12)), 0.04 / speed)
	t2.tween_property(holder, "position", p, 0.05 / speed)


func glow_pulse(color: Color, speed := 1.0) -> void:
	hit_react(speed, color)


func die(speed := 1.0) -> void:
	dying = true
	plate.visible = false
	status_label.visible = false
	zzz.visible = false
	bubble.visible = false
	taunt_ring.visible = false
	ring.visible = false
	body.input_ray_pickable = false
	var tw := create_tween().set_parallel(true)
	tw.tween_property(holder, "rotation:z", deg_to_rad(randf_range(-70, 70)), 0.45 / speed).set_ease(Tween.EASE_IN)
	tw.tween_property(holder, "position:y", -height * 0.6, 0.7 / speed).set_ease(Tween.EASE_IN).set_delay(0.15 / speed)
	tw.tween_property(holder, "scale", Vector3(0.6, 0.2, 0.6), 0.7 / speed).set_delay(0.15 / speed)
	tw.tween_property(base, "scale", Vector3.ZERO, 0.4 / speed).set_delay(0.5 / speed)
	await tw.finished


func vanish(speed := 1.0) -> void:
	dying = true
	body.input_ray_pickable = false
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "scale", Vector3(0.01, 0.01, 0.01), 0.35 / speed).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BACK)
	await tw.finished


func move_to(pos: Vector3, speed := 1.0) -> void:
	if global_position.distance_to(pos) < 0.01:
		return
	var tw := create_tween()
	tw.tween_property(self, "global_position", pos, 0.35 / speed).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

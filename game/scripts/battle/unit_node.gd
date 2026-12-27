extends Node3D
## 場上單位（英雄、召喚物、裝置）的 3D 外觀、狀態標示與動畫。
## 召喚物由魔力凝聚成形，倒下時散回墨點；英雄被淘汰則褪成未上色的插圖。

const Ink := preload("res://scripts/battle/ink.gd")
const ModelLib := preload("res://scripts/battle/model_lib.gd")
const CreatureAnim := preload("res://scripts/battle/creature_anim.gd")
const Body := preload("res://scripts/battle/body.gd")
const Space := preload("res://scripts/battle/space.gd")
const UiTheme := preload("res://scripts/ui/ui_theme.gd")
const VFX := preload("res://scripts/battle/vfx.gd")
const MARK := preload("res://shaders/mark.gdshader")
const WARD := preload("res://shaders/ward.gdshader")
const SEALS := {
	"atk": preload("res://assets/textures/seal_atk.png"),
	"hp": preload("res://assets/textures/seal_hp.png"),
	"shield": preload("res://assets/textures/seal_shield.png"),
	"uses": preload("res://assets/textures/seal_uses.png"),
}
const INK := Color(0.094, 0.082, 0.137)

var uid := -1
var card_id := ""
var owner_seat := -1
var kind := "summon"      # summon / hero / device
var info := {}
var team_color := Color.WHITE
var facing := Vector3.FORWARD
var home_yaw := 0.0
var palette := "arcane"

var holder: Node3D        # 模型外層（攻擊位移用）
var model: Node3D
var mats: Array = []
var anim: Node
var mark: MeshInstance3D
var mark_mat: ShaderMaterial
var mesh_node: MeshInstance3D
var shape := {}                    # 身體實際佔多少空間（body.gd）：{"idle", "strike", "rush"}
var pickable := true               # 倒下或散去時不能點
var _half_width := 0.5
var _mark_r := 0.92
var _plate_scale := 1.0
var _plate_order := -1
var _plate_tw: Tween
static var _tris := {}             # card_id -> TriangleMesh，同一種模型共用
var plate: Node3D
var atk_label: Label3D
var hp_label: Label3D
var shield_label: Label3D
var shield_gem: Sprite3D
var status_label: Label3D
var zzz: Label3D
var bubble: MeshInstance3D
var bubble_mat: ShaderMaterial
var height := 1.5
var floating := false
var dying := false
var asleep := false
var chains: Node3D = null
var flaw: Node3D = null
var highlight := ""
var hover_on := false
var time := 0.0
var _hi := Color(1, 1, 1, 0)
var _flash_tw: Tween
var _step_tw: Tween
var _cuts := [{}, {}]              # 身上的切口：{plane, dir, info, pal, k, tw}


func setup(data: Dictionary, unit_kind: String, color: Color, face: Vector3) -> void:
	info = data.duplicate()
	uid = int(data.get("uid", -1))
	card_id = str(data.get("id", ""))
	owner_seat = int(data.get("owner", -1))
	kind = unit_kind
	team_color = color
	facing = face
	time = randf() * 10.0
	palette = palette_for(card_id, kind)
	holder = Node3D.new()
	add_child(holder)
	var d := ModelLib.make(card_id if ModelLib.has(card_id) else ("student_a" if kind == "hero" else "arcane_jackal"), palette)
	model = d["root"]
	mats = d["mats"]
	holder.add_child(model)
	mesh_node = d["mesh"]
	var box: AABB = mesh_node.mesh.get_aabb()
	_half_width = clampf(maxf(box.size.x, box.size.z) * 0.5, 0.35, 0.95)
	ModelLib.set_param(mats, "form_color", Ink.PALETTES[palette][2])
	height = float(d["height"])
	floating = bool(d["floating"])
	anim = CreatureAnim.new()
	add_child(anim)
	anim.setup(d)
	shape = Body.of(card_id, d, anim)
	_face(face)
	_build_mark()
	_build_plate()
	_build_status()
	update_info(data)


static func palette_for(id: String, unit_kind := "summon") -> String:
	if unit_kind == "hero":
		var f = CardDB.card(id).get("faction")
		return Ink.palette_of(str(f) if f != null else "")
	var c: Dictionary = CardDB.card(id)
	return Ink.palette_of(str(c.get("faction", "")), str(c.get("element", "")))


func _face(face: Vector3) -> void:
	var flat := Vector3(face.x, 0, face.z)
	if flat.length() < 0.01:
		return
	# 模型面向 -Z；讓 -Z 對準 face
	home_yaw = atan2(-flat.x, -flat.z)
	holder.rotation.y = home_yaw


func _build_mark() -> void:
	var r := 1.05 if kind == "hero" else (0.62 if kind == "device" else 0.92)
	_mark_r = r
	mark = MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(r * 2.0, r * 2.0)
	mark.mesh = q
	mark_mat = ShaderMaterial.new()
	mark_mat.shader = MARK
	mark_mat.set_shader_parameter("team", team_color)
	mark.material_override = mark_mat
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.position = Vector3(0, 0.03, 0)
	add_child(mark)


func _label(size: int, color: Color, outline := 14) -> Label3D:
	var l := Label3D.new()
	l.font = UiTheme.font(900)
	l.font_size = size
	l.outline_size = outline
	l.modulate = color
	l.outline_modulate = INK
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.pixel_size = 0.0055
	l.render_priority = 6
	l.outline_render_priority = 5
	return l


func _seal(key: String, size: float) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = SEALS[key]
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.no_depth_test = true
	s.pixel_size = size / 128.0
	s.render_priority = 4
	s.shaded = false
	return s


func _build_plate() -> void:
	plate = Node3D.new()
	add_child(plate)
	var hero := kind == "hero"
	plate.position = Vector3(0, 0.22, 0.98 if hero else 0.66)
	var gs := 0.74 if hero else 0.56
	var fs := 74 if hero else 58
	if kind == "summon":
		var ag := _seal("atk", gs)
		ag.position = Vector3(-0.34, 0, 0)
		plate.add_child(ag)
		atk_label = _label(fs, Color.WHITE)
		atk_label.position = ag.position
		plate.add_child(atk_label)
	var hx := 0.0 if hero else 0.34
	var hg := _seal("uses" if kind == "device" else "hp", gs)
	hg.position = Vector3(hx, 0, 0)
	plate.add_child(hg)
	hp_label = _label(fs, Color.WHITE)
	hp_label.position = hg.position
	plate.add_child(hp_label)
	shield_gem = _seal("shield", gs * 0.86)
	# 召喚物站得密，護盾放在血量上方，才不會蓋住旁邊那隻的攻擊力
	shield_gem.position = Vector3(hx + 0.58, 0.16, 0) if hero else Vector3(hx + 0.06, 0.50, 0)
	plate.add_child(shield_gem)
	shield_label = _label(int(fs * 0.82), Color.WHITE)
	shield_label.position = shield_gem.position
	plate.add_child(shield_label)
	if kind == "device":
		hg.position = Vector3.ZERO
		hp_label.position = Vector3.ZERO
		plate.position = Vector3(0, 0.12, 0.50)
		_plate_scale = 0.85
		plate.scale = Vector3.ONE * _plate_scale
		shield_gem.visible = false
		shield_label.visible = false


## 自己的英雄：數值在身側，護盾疊在上方，不擋旁邊召喚物的攻擊力
func plate_to_corner() -> void:
	plate.position = Vector3(0.80, 0.30, 0.10)
	shield_gem.position = Vector3(0.10, 0.66, 0)
	shield_label.position = shield_gem.position


## 數值移到畫面左側肩膀高度，護盾排在外側
func plate_to_side() -> void:
	plate.position = Vector3(-0.92, height * 0.62, 0.0)
	shield_gem.position.x = -0.58
	shield_label.position = shield_gem.position


## 這個單位的數字排在第幾層（越大越前面）。每個單位佔三層：底章、字的描邊、字
func set_plate_order(i: int) -> void:
	var p := mini(8 + i * 3, 116)
	if p == _plate_order:
		return
	_plate_order = p
	for c in plate.get_children() + [status_label, zzz]:
		if c is Sprite3D:
			c.render_priority = p
		elif c is Label3D:
			c.outline_render_priority = p + 1
			c.render_priority = p + 2
	shield_gem.sorting_offset = 0.3          # 盾牌疊在血量章上面


func _build_status() -> void:
	status_label = _label(36, Color(0.98, 0.93, 0.78), 12)
	status_label.position = Vector3(0, height + 0.30, 0)
	add_child(status_label)
	zzz = _label(44, Color(0.80, 0.92, 1.0), 12)
	zzz.text = "z z"
	zzz.position = Vector3(0.35, height + 0.15, 0)
	zzz.visible = false
	add_child(zzz)
	bubble = MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 1.0
	sp.height = 2.0
	sp.radial_segments = 32
	sp.rings = 16
	bubble.mesh = sp
	bubble_mat = ShaderMaterial.new()
	bubble_mat.shader = WARD
	bubble.material_override = bubble_mat
	bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var egg: Dictionary = shape["idle"]["egg"]           # 剛好包住身體
	bubble.scale = (egg["semi"] as Vector3) * 1.03
	bubble.position = egg["mid"]
	bubble.visible = false
	holder.add_child(bubble)


# ---------------------------------------------------------------- 滑鼠判定（見 picker.gd）

func set_hover(on: bool) -> void:
	if hover_on == on:
		return
	hover_on = on
	_refresh_ring()
	if _plate_tw != null and _plate_tw.is_valid():
		_plate_tw.kill()
	_plate_tw = create_tween()          # 數字跟著放大，看得出現在指到誰
	_plate_tw.tween_property(plate, "scale", Vector3.ONE * _plate_scale * (1.18 if on else 1.0), 0.10)


## 畫面上某個位置，一公尺等於幾個像素
func _px(camera: Camera3D, pos: Vector3) -> float:
	return camera.unproject_position(pos + camera.global_basis.x).distance_to(camera.unproject_position(pos)) * scale.x


## 離最近的數字多遠：0 是正中央，1 是邊緣
func seal_distance(camera: Camera3D, mouse: Vector2) -> float:
	if not plate.visible:
		return INF
	var best := INF
	for s in plate.get_children():
		if s is Sprite3D and s.visible:
			var pos: Vector3 = s.global_position
			var r: float = (s as Sprite3D).pixel_size * 64.0 * plate.scale.x * _px(camera, pos)
			best = minf(best, camera.unproject_position(pos).distance_to(mouse) / maxf(r, 1.0))
	return best


## 射線打到模型的距離；沒打到是 INF
func ray_distance(from: Vector3, dir: Vector3) -> float:
	if mesh_node == null or not mesh_node.is_inside_tree():
		return INF
	var inv := mesh_node.global_transform.affine_inverse()
	var a := inv * from
	var d := (inv.basis * dir).normalized()
	if mesh_node.mesh.get_aabb().grow(0.05).intersects_ray(a, d) == null:
		return INF
	var tri: TriangleMesh = _tris.get(card_id)
	if tri == null:
		tri = mesh_node.mesh.generate_triangle_mesh()
		_tris[card_id] = tri
	var hit := tri.intersect_ray(a, d)
	return INF if hit.is_empty() else from.distance_to(mesh_node.global_transform * (hit["position"] as Vector3))


## 沒有準確指到時離多近：身體或腳下的圓環範圍內是 0～1，外面每超出 margin 加 1
func near_distance(camera: Camera3D, mouse: Vector2, margin: float) -> float:
	var px := _px(camera, global_position)
	var foot := camera.unproject_position(global_position)
	var head := camera.unproject_position(top_position())
	var near := Geometry2D.get_closest_point_to_segment(mouse, foot, head)
	var best := _outside(mouse.distance_to(near), maxf(_half_width * px, 8.0), margin)
	var right := camera.unproject_position(global_position + camera.global_basis.x * _mark_r * scale.x) - foot
	var front := camera.unproject_position(global_position + Vector3(0, 0, _mark_r * scale.x)) - foot
	var rx := maxf(right.length(), 1.0)
	var ry := maxf(absf(front.y), 1.0)
	var v := (mouse - foot) / Vector2(rx, ry)
	best = minf(best, _outside(v.length() * ry, ry, margin) if v.length() > 1.0 else v.length())
	var sd := seal_distance(camera, mouse)
	if sd < INF:
		var r := 0.28 * px
		best = minf(best, _outside(sd * r, r, margin))
	return best


static func _outside(d: float, r: float, margin: float) -> float:
	return d / r if d <= r else 1.0 + (d - r) / margin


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
		if card_id == "trade_guide":                        # 行業指南：顯示層數
			var ly := int(info.get("layers", 0))
			hp_label.text = str(ly)
			status_label.text = "法術 +%d" % floori(ly / 3.0) if ly >= 3 else ""
		elif not (info.get("mods", []) as Array).is_empty():
			status_label.text = "・".join((info["mods"] as Array).map(func(k): return CardDB.MOD_SHORT.get(k, k)))
		return
	hp_label.text = str(hp)
	var max_hp := int(info.get("max_hp", hp))
	var base_hp := int(info.get("base_hp", max_hp))
	var good := Color(0.72, 1.0, 0.62)
	var bad := Color(1.0, 0.72, 0.62)
	if kind == "hero":
		hp_label.modulate = Color.WHITE if hp >= mini(max_hp, 20) else (Color(1, 0.88, 0.80) if hp > 6 else bad)
	else:
		hp_label.modulate = bad if hp < max_hp else (good if max_hp > base_hp else Color.WHITE)
	if atk_label != null:
		var atk := int(info.get("atk", 0))
		atk_label.text = str(atk)
		var base_atk := int(info.get("base_atk", atk))
		atk_label.modulate = good if atk > base_atk else (bad if atk < base_atk else Color.WHITE)
	var sh := int(info.get("shield", 0))
	shield_label.text = str(sh)
	shield_gem.visible = sh > 0
	shield_label.visible = sh > 0
	var statuses := ["沉睡"] if asleep else []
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
	if info.get("chained", false):
		statuses.append("鎖鏈")
	if info.get("ward", false):
		statuses.append("不可見之牆")
	if info.get("covert", false):
		statuses.append("秘密行動")
	if info.get("silenced", false):
		statuses.append("不能施法")
	if info.get("onslaught", false):
		statuses.append("猛攻")
	if info.get("plated", false):
		statuses.append("裝甲")
	if info.get("exposed", false):
		statuses.append("破綻")
	if info.get("charmed", false):
		statuses.append("被魅惑")
	if kind == "hero" and int(info.get("soul", 0)) > 0:
		statuses.push_front("靈能 %d" % int(info["soul"]))
	_set_chained(bool(info.get("chained", false)))
	_set_flaw(bool(info.get("exposed", false)) and not dying)
	status_label.text = "・".join(statuses)
	mark_mat.set_shader_parameter("taunt", 1.0 if bool(info.get("taunt", false)) else 0.0)
	zzz.visible = bool(info.get("sick", false)) and not dying
	var inv := bool(info.get("invincible", false))
	var ward := bool(info.get("ward", false))
	bubble.visible = (inv or ward or sh > 0) and not dying and not asleep
	Ink.tones(bubble_mat, "holy" if inv else ("dream" if ward else "arcane"))
	bubble_mat.set_shader_parameter("alpha", 0.85 if inv or ward else clampf(0.35 + sh * 0.06, 0.4, 0.75))


## 無法掙扎：身上纏著鐵鍊
func _set_chained(on: bool) -> void:
	if on == (chains != null):
		return
	if not on:
		chains.queue_free()
		chains = null
		return
	var d := ModelLib.make("pl_chain", "ink")
	chains = d["root"]
	chains.set_meta("mats", d["mats"])
	var ring: Dictionary = shape["idle"]["ring"]           # 繞在身體外面
	chains.scale = Vector3(maxf(ring["semi"].x / 0.68, 0.55), clampf(height * 0.62, 0.6, 1.2), maxf(ring["semi"].z / 0.60, 0.55))
	chains.position = Vector3(0, height * 0.12, ring["mid"].z)
	holder.add_child(chains)


## 破綻：胸前浮著一個裂開的記號，提醒大家打這裡
func _set_flaw(on: bool) -> void:
	if on == (flaw != null):
		return
	if not on:
		flaw.queue_free()
		flaw = null
		return
	var d := ModelLib.make("pl_flaw", "fallen")
	flaw = d["root"]
	flaw.scale = Vector3.ONE * clampf(height * 0.42, 0.45, 0.8)
	flaw.position = Vector3(0.06, height * 0.52, -Body.reach(shape["idle"], height * 0.52, 0) - 0.16)
	flaw.rotation_degrees = Vector3(0, 0, 9)
	holder.add_child(flaw)


## 見證死亡：倒下（還會回來）與醒來
func set_down(on: bool, speed := 1.0) -> void:
	if on == asleep:
		return
	asleep = on
	plate.visible = not on
	bubble.visible = false
	pickable = not on
	anim.kneel = 1.0 if on else 0.0
	var a := 0.0 if on else 1.0
	var tw := create_tween().set_parallel(true)
	tw.tween_method(func(v: float): ModelLib.set_param(mats, "desat", v), a * 0.85, (1.0 - a) * 0.85, 0.9 / speed)
	tw.tween_method(func(v: float): ModelLib.set_param(mats, "form", v), 1.0 if on else 0.62, 0.62 if on else 1.0, 0.9 / speed)
	status_label.text = "沉睡" if on else ""


func set_highlight(mode: String) -> void:
	highlight = mode
	_refresh_ring()


func _refresh_ring() -> void:
	var c := Color(1, 1, 1, 0)
	match highlight:
		"act":
			c = Color("5fc24a")
		"target":
			c = Color("e2402c")
		"friendly":
			c = Color("38a8dc")
		"selected":
			c = Color("f0b83a")
	if hover_on:
		c = Color(1.0, 0.97, 0.88, 0.75) if c.a <= 0.0 else c.lerp(Color.WHITE, 0.3)
	_hi = c
	mark_mat.set_shader_parameter("hi", c)


func top_position() -> Vector3:
	return global_position + Vector3(0, (height + 0.25) * scale.y, 0)


func center_position() -> Vector3:
	return global_position + Vector3(0, height * 0.55 * scale.y, 0)


## 貫穿類的招式瞄準的地方：人形是胸口，其他是身體中心
func heart_position() -> Vector3:
	return global_position + Vector3(0, height * 0.72 * scale.y, 0) if anim != null and anim.rig in ["mage", "crowd", "biped"] else center_position()


## 法術從哪裡出手：英雄是右手（法杖）前方，其他是身體前緣
func cast_position() -> Vector3:
	var f := Vector3(facing.x, 0, facing.z).normalized()
	if kind == "hero" and anim != null and anim.has("hand_r") and anim.skel.is_inside_tree():
		var p: Vector3 = anim.skel.global_transform * anim.skel.get_bone_global_pose(anim.idx["hand_r"]).origin
		return p + f * 0.45 + Vector3(0, 0.45, 0)
	return center_position() + f * 0.4


## 站在原位時佔的空間（space.gd 的「實體」）
func solid() -> Dictionary:
	return Space.solid(global_position, home_yaw, scale.x, shape["idle"], uid)


## 往左右伸多寬：排隊時留空間用
func half_width() -> float:
	return float(shape["idle"]["side"]) * scale.x


## 從某個方向打過來時，打在身體表面的哪一點
func surface_from(from: Vector3) -> Vector3:
	return Space.enter(solid(), from, center_position())


# ---------------------------------------------------------------- 動畫

func _process(delta: float) -> void:
	time += delta
	if dying:
		return
	if zzz.visible:
		zzz.position.y = height + 0.15 + sin(time * 1.5) * 0.08


func _form(from: float, to: float, dur: float, tw: Tween) -> MethodTweener:
	return tw.tween_method(func(v: float): ModelLib.set_param(mats, "form", v), from, to, dur)


## 由腳往上凝聚成形
func appear(speed := 1.0) -> void:
	ModelLib.set_param(mats, "form", 0.0)
	mark_mat.set_shader_parameter("gone", 1.0)
	plate.scale = Vector3.ZERO
	status_label.visible = false
	holder.scale = Vector3(0.8, 0.8, 0.8)
	var tw := create_tween().set_parallel(true)
	_form(0.0, 1.0, 0.75 / speed, tw).set_ease(Tween.EASE_OUT)
	tw.tween_property(holder, "scale", Vector3.ONE, 0.6 / speed).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float): mark_mat.set_shader_parameter("gone", v), 1.0, 0.0, 0.4 / speed)
	tw.tween_property(plate, "scale", Vector3.ONE * (0.85 if kind == "device" else 1.0), 0.3 / speed).set_delay(0.45 / speed).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func(): status_label.visible = true).set_delay(0.6 / speed)


## 站在原位用射的：飄在空中的，還有塔、弩砲、雕像這些沒有腳的
func shoots() -> bool:
	return floating or anim.rig == "object"


## 攻擊動作伸到最遠的那一刻，與撲擊的路線（見 space.gd 的 pounce）
func plan_strike(foe, solids: Array, limit: float) -> Dictionary:
	return Space.pounce(solid(), shape["strike"], shape["rush"], facing, foe.solid(), foe.facing, solids, limit)


## 近戰撲擊：沿著算好的路線衝過去，擋路的從頭上跳過去；await 到碰到對方的瞬間，之後自己原路退回來
func lunge(path: Dictionary, speed := 1.0) -> void:
	var from: Vector3 = path["from"]
	var windup := 0.13 / speed
	var go := clampf(0.11 + float(path["length"]) * 0.016 + float(path["rise"]) * 0.05, 0.17, 0.40) / speed
	anim.play("attack", (windup + go) / Body.strike_at(anim.rig))
	if _step_tw != null and _step_tw.is_valid():
		_step_tw.kill()
	var crouch := -Vector3(facing.x, 0, facing.z).normalized() * 0.12
	_step_tw = create_tween()
	_step_tw.tween_property(holder, "position", crouch, windup).set_ease(Tween.EASE_OUT)
	_step_tw.parallel().tween_property(holder, "rotation", Vector3(0, holder.rotation.y + wrapf(home_yaw - holder.rotation.y, -PI, PI), 0), windup)
	var leap: bool = path["rise"] > 0.6
	_step_tw.tween_method(_on_path.bind(path, crouch), 0.0, 1.0, go).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE if leap else Tween.TRANS_QUAD)
	_step_tw.tween_callback(func(): freeze(Vector3.ZERO, float(path.get("stop_for", 0.05)) / speed, 0.0))      # 打中的瞬間兩邊一起停住，力道才傳得過去
	_step_tw.tween_interval((0.03 + float(path.get("stop_for", 0.05))) / speed)
	_step_tw.tween_method(_on_path.bind(path, Vector3.ZERO), 1.0, 0.0, clampf(go * 1.25, 0.30 / speed, 0.46 / speed)).set_ease(Tween.EASE_IN_OUT if leap else Tween.EASE_OUT).set_trans(Tween.TRANS_SINE if leap else Tween.TRANS_CUBIC)
	_step_tw.tween_callback(func():
		holder.position = Vector3.ZERO
		holder.rotation = Vector3(0, home_yaw, 0))
	await get_tree().create_timer(windup + go, false).timeout


## 路線上 t（0–1）的樣子；躍起時身體順著弧線抬頭、低頭
func _on_path(t: float, path: Dictionary, crouch: Vector3) -> void:
	var p := Space.pose(path, t)
	var at: Vector3 = p["at"]
	var lift: Vector3 = at - path["from"]
	holder.position = lift / scale.x + crouch * (1.0 - smoothstep(0.0, 0.3, t))
	var q: Vector3 = Space.pose(path, minf(t + 0.04, 1.0))["at"] - Space.pose(path, minf(t + 0.04, 1.0) - 0.04)["at"]
	var tilt := clampf(atan2(q.y, Vector2(q.x, q.z).length()) * 0.45, -0.42, 0.42) * (1.0 - smoothstep(0.75, 1.0, t))
	var most := asin(clampf(lift.y / (float(shape["idle"]["r"]) * scale.x), 0.0, 1.0))      # 離地不夠高就別斜太多，不然腳會插進地板
	most = minf(most, Space.lean(path, t))
	holder.rotation = Vector3(clampf(tilt, -most, most), p["yaw"], 0)


## 遠程攻擊的出手動作：往前踏一步、轉向目標；await 到投射物離手。solids 是場上的實體，翅膀張開才不會掃到旁邊的人
func shoot(target: Vector3, solids: Array, speed := 1.0) -> void:
	var v := target - global_position
	var front := Vector3(facing.x, 0, facing.z).normalized()
	var go := Space.brace(solid(), shape["rush"], front, clampf(wrapf(atan2(-v.x, -v.z) - home_yaw, -PI, PI), -0.6, 0.6), solids)
	anim.play("cast", 0.62 / speed)
	var tw := create_tween()
	tw.tween_property(holder, "position", (front * float(go["step"]) + Vector3(0, 0.12 if floating else 0.0, 0)) / scale.x, 0.13 / speed).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(holder, "rotation:y", home_yaw + float(go["turn"]), 0.13 / speed)
	tw.tween_interval(0.36 / speed)
	tw.tween_property(holder, "position", Vector3.ZERO, 0.28 / speed).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(holder, "rotation:y", home_yaw, 0.28 / speed)
	await get_tree().create_timer(0.2 / speed, false).timeout


## 投射物離手的地方：身體現在的位置，朝目標那一面的外面
func muzzle(target: Vector3) -> Vector3:
	var off := holder.global_position - global_position
	var s := solid()
	s["at"] += off
	s["top"] += off.y
	return Space.leave(s, center_position() + off, target)


func cast(speed := 1.0) -> void:
	anim.play("cast", 0.9 / speed)


func _flash(color: Color, amount: float, dur: float) -> void:
	if _flash_tw != null and _flash_tw.is_valid():
		_flash_tw.kill()
	ModelLib.set_param(mats, "flash_color", color)
	_flash_tw = create_tween()
	_flash_tw.tween_method(func(v: float): ModelLib.set_param(mats, "flash", v), amount, 0.0, dur)


## 受傷。weight 是受到的傷害：越重停頓越久、左右抖得越大；0 就只是抖一下
func hit_react(speed := 1.0, color := Color(0.95, 0.16, 0.08), weight := 0) -> void:
	_flash(color, 0.75, 0.32 / speed)
	anim.play("hit")
	if weight > 0 and wounded() <= 0.0:                          # 被砍的那一刀已經停過了，不再停第二次
		freeze(Vector3(facing.z, 0, -facing.x), hit_stop(weight) / speed, 0.05 + 0.012 * minf(weight, 10))
		return
	var t2 := create_tween()
	for i in 4:
		t2.tween_property(model, "position", Vector3(randf_range(-0.10, 0.10), 0, randf_range(-0.10, 0.10)), 0.04 / speed)
	t2.tween_property(model, "position", Vector3.ZERO, 0.05 / speed)


## 這麼重的一擊該停多久（秒）：輕的 3 格，重的 10 格左右
static func hit_stop(weight: int) -> float:
	return 0.04 + 0.012 * minf(weight, 10)


## 命中的停頓：動作定格，身體沿著 dir 抖，越抖越小
func freeze(dir: Vector3, dur: float, amount := 0.10) -> void:
	anim.frozen = true
	var v := (holder.global_transform.basis.inverse() * Vector3(dir.x, 0, dir.z)).normalized() * amount
	var tw := create_tween()
	var n := maxi(int(dur / 0.022), 2)
	for i in n:
		tw.tween_property(model, "position", v * (1.0 if i % 2 == 0 else -0.7) * (1.0 - 0.7 * i / n), dur / n)
	tw.tween_callback(func():
		model.position = Vector3.ZERO
		anim.frozen = false)


# ---------------------------------------------------------------- 切口

## 刀刃切進身體：at 是切面上的一點，normal 是切面的法線，dir 是刀走的方向（世界座標）。
## hole > 0 時是貫穿的孔，at 是孔心、dir 是孔的方向。回傳編號，接著用 cut_to 推進、cut_close 收掉。
func cut(at: Vector3, normal: Vector3, dir: Vector3, pal: String, hole := 0.0, width := 0.045) -> int:
	var i := 0 if _cuts[0].is_empty() or not _cuts[1].is_empty() else 1
	if _cuts[i].has("tw"):
		(_cuts[i]["tw"] as Tween).kill()
	var inv := mesh_node.global_transform.affine_inverse()
	var p := inv * at
	var d := (inv.basis * dir).normalized()
	var n := (inv.basis * normal).normalized()
	_cuts[i] = {"plane": Vector4(p.x, p.y, p.z, 0) if hole > 0.0 else Vector4(n.x, n.y, n.z, n.dot(p)), "dir": Vector4(d.x, d.y, d.z, -1000.0),
		"info": Vector4(1.0, 0.0, hole, width), "pal": pal, "k": mesh_node.global_transform.basis.get_scale().x}
	_show_cuts()
	return i


## 刀已經走到 at
func cut_to(i: int, at: Vector3, split := 0.0) -> void:
	var c: Dictionary = _cuts[i]
	if c.is_empty():
		return
	var d: Vector4 = c["dir"]
	c["dir"].w = maxf(d.w, (mesh_node.global_transform.affine_inverse() * at).dot(Vector3(d.x, d.y, d.z)) * c["k"])
	c["info"].y = maxf(c["info"].y, split)
	_show_cuts()


## 刀離開後：先留著光 hold 秒，兩半合回去，光冷成一道墨痕再消失
func cut_close(i: int, hold: float, fade := 0.55, speed := 1.0) -> void:
	var c: Dictionary = _cuts[i]
	if c.is_empty():
		return
	c["dir"].w = 1000.0
	var open: float = c["info"].y
	var tw := create_tween()
	c["tw"] = tw
	tw.tween_interval(hold / speed)
	tw.tween_method(func(v: float):
		c["info"].y = v
		_show_cuts(), open, 0.0, 0.20 / speed).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_method(func(v: float):
		c["info"].x = v
		_show_cuts(), 1.0, 0.0, fade / speed)
	tw.tween_callback(func():
		c.clear()
		_show_cuts())


## 身上的切口現在有多亮（0–1）；刀還插在身體裡時不能是 0（tests/clip_test 會檢查）
func wounded() -> float:
	var most := 0.0
	for c in _cuts:
		if not c.is_empty():
			most = maxf(most, c["info"].x)
	return most


func _show_cuts() -> void:
	for i in 2:
		var c: Dictionary = _cuts[i]
		for key in ["plane", "dir", "info"]:
			ModelLib.set_param(mats, "cut_%s_%s" % [key, "ab"[i]], c.get(key, Vector4.ZERO))
		if not c.is_empty():
			var pal: Array = Ink.PALETTES[c["pal"]]
			ModelLib.set_param(mats, "cut_k", c["k"])
			ModelLib.set_param(mats, "cut_hot", pal[3])
			ModelLib.set_param(mats, "cut_mid", pal[2])
			ModelLib.set_param(mats, "cut_deep", pal[0])


func glow_pulse(color: Color, speed := 1.0) -> void:
	_flash(color, 0.6, 0.45 / speed)
	anim.play("cast", 0.7 / speed)


func _hide_marks() -> void:
	plate.visible = false
	status_label.visible = false
	zzz.visible = false
	bubble.visible = false
	pickable = false


## 散去：身體由上往下化成墨點
func die(speed := 1.0) -> void:
	dying = true
	_hide_marks()
	anim.play("hit")
	var tw := create_tween().set_parallel(true)
	_form(1.0, 0.0, 0.75 / speed, tw).set_delay(0.08 / speed)
	tw.tween_property(holder, "scale", Vector3(1.05, 0.88, 1.05), 0.8 / speed).set_ease(Tween.EASE_IN)      # 塌下去，但腳還在地面上
	tw.tween_method(func(v: float): mark_mat.set_shader_parameter("gone", v), 0.0, 1.0, 0.45 / speed).set_delay(0.35 / speed)
	await tw.finished


func vanish(speed := 1.0) -> void:
	dying = true
	_hide_marks()
	var tw := create_tween().set_parallel(true)
	_form(1.0, 0.0, 0.4 / speed, tw)
	tw.tween_property(holder, "position:y", holder.position.y + 0.35, 0.4 / speed).set_ease(Tween.EASE_IN)
	tw.tween_method(func(v: float): mark_mat.set_shader_parameter("gone", v), 0.0, 1.0, 0.35 / speed)
	await tw.finished


## 英雄被淘汰：單膝跪下，褪成還沒上色的插圖
func fall(speed := 1.0) -> void:
	dying = true
	_hide_marks()
	mark_mat.set_shader_parameter("hi", Color(1, 1, 1, 0))
	anim.kneel = 1.0
	var tw := create_tween().set_parallel(true)
	tw.tween_method(func(v: float): ModelLib.set_param(mats, "desat", v), 0.0, 1.0, 1.1 / speed)
	tw.tween_method(func(v: float): ModelLib.set_param(mats, "tint", Color.WHITE.lerp(Color(1.5, 1.42, 1.25), v)), 0.0, 1.0, 1.1 / speed)
	tw.tween_method(func(v: float): mark_mat.set_shader_parameter("team", team_color.lerp(Color(0.45, 0.42, 0.42), v)), 0.0, 1.0, 0.8 / speed)


## 往旁邊跳開、落在地上，再跳回原位。away 是落腳的地方（世界座標）
func dodge(away: Vector3, speed := 1.0) -> void:
	var side := (away - global_position) / maxf(scale.x, 0.01)
	var tw := create_tween()
	tw.tween_interval(0.12 / speed)
	for leg in [[Vector3.ZERO, side, 0.34, 0.0], [side, Vector3.ZERO, 0.40, 0.75]]:
		tw.tween_interval(float(leg[3]) / speed)
		tw.tween_method(func(k: float): holder.position = (leg[0] as Vector3).lerp(leg[1], smoothstep(0.0, 1.0, k)) + Vector3(0, sin(k * PI) * 0.7, 0), 0.0, 1.0, float(leg[2]) / speed)


func move_to(pos: Vector3, speed := 1.0) -> void:
	if global_position.distance_to(pos) < 0.01:
		return
	anim.walk(0.35 / speed)
	var tw := create_tween()
	tw.tween_property(self, "global_position", pos, 0.35 / speed).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

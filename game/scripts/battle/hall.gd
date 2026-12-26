extends RefCounted
## 魔法學院的建築零件：石牆、高窗、柱子、木板圍欄、旗幟、燈、觀戰的學生。
## 決鬥場與穿堂（主選單）都由這裡的零件組成。

const Ink := preload("res://scripts/battle/ink.gd")
const ModelLib := preload("res://scripts/battle/model_lib.gd")
const CreatureAnim := preload("res://scripts/battle/creature_anim.gd")

const STUDENTS := ["student_a", "student_b", "student_c", "student_d", "student_e", "student_f"]

static var _banner_mats := {}


static func prop(parent: Node3D, id: String, pos: Vector3, yaw := 0.0, scl := Vector3.ONE, outline := 1.6) -> Node3D:
	var d := ModelLib.make(id, "arcane", outline)
	var n: Node3D = d["root"]
	parent.add_child(n)
	n.position = pos
	n.rotation.y = yaw
	n.scale = scl
	return n


static func banner(parent: Node3D, pos: Vector3, yaw := 0.0, size := Vector2(1.35, 3.6)) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	root.position = pos
	root.rotation.y = yaw
	prop(root, "banner_rod", Vector3.ZERO, 0.0, Vector3.ONE * (size.x / 1.35))
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = size
	pm.subdivide_width = 14
	pm.subdivide_depth = 18
	pm.orientation = PlaneMesh.FACE_Z
	mi.mesh = pm
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/banner.gdshader")
	m.set_shader_parameter("tex", preload("res://assets/textures/banner.png"))
	m.set_shader_parameter("phase", pos.x * 1.7 + pos.z)
	mi.material_override = m
	mi.position = Vector3(0, -size.y * 0.5, -0.02)
	mi.rotation.y = PI                       # 正面朝 -Z，與其他零件一致
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return root


## 一面牆：沿 right 方向排開 n 段；pattern 逐字：W=窗 B=掛旗 .=素牆
static func wall(parent: Node3D, center: Vector3, yaw: float, pattern: String, scl := 1.0) -> void:
	var n := pattern.length()
	var basis := Basis(Vector3.UP, yaw)
	for i in n:
		var off := (i - (n - 1) * 0.5) * 4.0 * scl
		var pos := center + basis * Vector3(off, 0, 0)
		var ch := pattern[i]
		prop(parent, "wall_window" if ch == "W" else "wall_plain", pos, yaw, Vector3.ONE * scl)
		prop(parent, "pillar", center + basis * Vector3(off + 2.0 * scl, 0, -0.35 * scl), yaw, Vector3.ONE * scl)
		if ch == "B":
			banner(parent, pos + basis * Vector3(0, 6.3 * scl, -0.62 * scl), yaw, Vector2(1.7, 4.5) * scl)


## 木板圍欄；gap 為留給鏡頭的缺口（弧度，中心在 +Z）
static func fence(parent: Node3D, radius: float, gap := 0.0) -> void:
	var n := int(round(TAU * radius / 1.88))
	for i in n:
		var a := TAU * i / n
		if absf(angle_difference(a, PI / 2)) < gap:
			continue
		prop(parent, "fence", Vector3(cos(a) * radius, 0, sin(a) * radius), atan2(cos(a), sin(a)) + PI, Vector3.ONE, 1.4)


static func student(parent: Node3D, kind: int, pos: Vector3, look: Vector3, scl := 1.0) -> Node:
	var d := ModelLib.make(STUDENTS[kind % STUDENTS.size()], "arcane", 1.5)
	var n: Node3D = d["root"]
	parent.add_child(n)
	n.position = pos
	n.scale = Vector3.ONE * scl
	var f := look - pos
	n.rotation.y = atan2(-f.x, -f.z)
	var anim := CreatureAnim.new()
	n.add_child(anim)
	anim.setup(d)
	return anim


## 整間「法術格鬥戰術學」教室
static func duel_hall(parent: Node3D, radius: float) -> Dictionary:
	var out := {"crowd": [], "lamps": []}
	fence(parent, radius, 0.62)
	var back := -(radius + 4.6)
	wall(parent, Vector3(0, 0, back), PI, "B.WBWB.W.B".substr(0, 9) if radius < 10.0 else "WB.WBWB.WBW")
	for sx in [-1.0, 1.0]:
		wall(parent, Vector3(sx * (radius + 9.0), 0, -4.0), sx * PI / 2, "BWBWB")
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	# 場邊的學生：站在木板外
	var idx := 0
	for row in 2:
		var r: float = radius + 0.95 + row * 1.15
		var n := 13 if row == 0 else 11
		for i in n:
			var a := -PI / 2 + lerpf(-1.75, 1.75, (i + (0.5 if row == 1 else 0.0)) / float(n - 1)) + rng.randf_range(-0.04, 0.04)
			if rng.randf() < 0.16:
				continue
			var p := Vector3(cos(a) * r, 0, sin(a) * r)
			out["crowd"].append(student(parent, idx * 3 + row, p, Vector3(0, 0, 0.5), rng.randf_range(0.86, 1.0)))
			idx += 1
	# 角落的靶子、魔杖架與魔晶燈
	for s in [-1.0, 1.0]:
		prop(parent, "barrel_target", Vector3(s * (radius * 0.62 + 2.6), 0, back + 1.5), PI + s * 0.35)
		prop(parent, "barrel_target", Vector3(s * (radius * 0.62 + 4.0), 0, back + 2.3), PI + s * 0.5, Vector3.ONE * 0.92)
	for i in 6:
		var a := -PI / 2 + lerpf(-1.7, 1.7, i / 5.0)
		var p := Vector3(cos(a), 0, sin(a)) * (radius + 0.45)
		out["lamps"].append(prop(parent, "lamp", p, 0.0, Vector3.ONE * 1.12))
	return out

## 石磚地。ring_r：地上刻圓的半徑，30 以上等於沒有圓
static func stone_floor(parent: Node3D, ring_r := 30.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := PlaneMesh.new()
	m.size = Vector2(90, 90)
	mi.mesh = m
	var fm := ShaderMaterial.new()
	fm.shader = preload("res://shaders/floor.gdshader")
	fm.set_shader_parameter("floor_tex", preload("res://assets/textures/floor.png"))
	fm.set_shader_parameter("noise_tex", preload("res://assets/textures/noise.png"))
	fm.set_shader_parameter("ring_r", ring_r)
	mi.material_override = fm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## 穿堂：兩排高窗與尖拱，學生三三兩兩看著 look。回傳學生的動畫控制
static func nave(parent: Node3D, look: Vector3) -> Array:
	var out := []
	stone_floor(parent)
	var z := 12.0
	var i := 0
	while z > -31.0:
		for sx in [-1.0, 1.0]:
			var yaw: float = sx * PI / 2           # 正面（窗格、旗面）朝走道
			var w := prop(parent, "wall_window" if i % 2 == 0 else "wall_plain", Vector3(sx * 6.2, 0, z), yaw)
			for g in w.find_children("*", "GeometryInstance3D", true, false):       # 牆不擋光，地上只留下柱子之間的光帶
				g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			prop(parent, "pillar", Vector3(sx * 5.75, 0, z - 2.0), yaw)
			if i % 2 == 1:
				banner(parent, Vector3(sx * 5.62, 6.4, z), yaw, Vector2(1.7, 4.5))
		prop(parent, "nave_arch", Vector3(0, 0, z - 2.0))
		z -= 4.0
		i += 1
	wall(parent, Vector3(0, 0, -33.0), PI, "WWW")
	for p in [[-4.6, -6.6], [4.7, -10.4], [-4.7, -14.4], [4.7, -18.4]]:
		prop(parent, "lamp", Vector3(p[0], 0, p[1]), 0.0, Vector3.ONE * 1.15)
	prop(parent, "wand_rack", Vector3(5.2, 0, -7.6), PI / 2)
	# 下課的學生：三三兩兩靠在柱邊看熱鬧
	var spots := [[4.2, -1.4, 2], [4.75, -2.3, 0], [3.9, -7.6, 4], [-3.6, -5.4, 1], [-4.4, -4.6, 3], [-3.9, -9.8, 5], [-3.0, -10.4, 0], [1.4, -12.5, 2], [2.2, -13.1, 1], [-0.8, -17.5, 4], [0.1, -18.0, 3]]
	for s in spots:
		out.append(student(parent, s[2], Vector3(s[0], 0, s[1]), look, 0.96))
	return out

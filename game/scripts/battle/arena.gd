extends Node3D
## 戰場：學院裡「法術格鬥戰術學」的教室。石磚地、木板圍欄、奧術結界與場邊的學生。
## 地形權重（火、水、木、風、土、瘟疫、聖光、暗影、奧術）由對戰狀態推算，平滑過渡。

const VFX := preload("res://scripts/battle/vfx.gd")
const TerrainProps := preload("res://scripts/battle/terrain_props.gd")
const Hall := preload("res://scripts/battle/hall.gd")
const Ink := preload("res://scripts/battle/ink.gd")
const Space := preload("res://scripts/battle/space.gd")

const SEAT_COLORS := [Color("2f6fb8"), Color("b83a2c"), Color("3f8a3c"), Color("c98a1f")]
const TEAM_NAMES := ["藍隊", "紅隊"]
const TEAM_COLORS := [Color("2f6fb8"), Color("b83a2c"), Color("2a93a6"), Color("cf6a22")]      # 2v2：同隊同色系
const TERRAIN_KEYS := ["fire", "water", "wood", "wind", "earth", "plague", "holy", "dark", "arcane", "trick", "dream", "fallen", "active", "dead"]
const DAIS_R := 1.36                 # 英雄腳下高台的半徑
const PAPER := Color(0.898, 0.843, 0.714)
const PAPER_SICK := Color(0.80, 0.82, 0.60)

var zones: Array = []          # 每個玩家區域：Dictionary
var env: Environment
var sun: DirectionalLight3D
var floor_mat: ShaderMaterial
var barrier_mat: ShaderMaterial
var direction_arrows: Node3D
var direction := 1
var plague_total := 0
var radius := 9.2
var crowd: Array = []
var lamps: Array = []
var hits: Array = []           # 結界波紋：[落點, 經過時間]
var t := 0.0
var _sick := 0.0
var _murmur := 3.0


func build(player_count: int, local_seat: int, seat_count: int) -> void:
	radius = 9.2 if player_count == 2 else 10.3
	RenderingServer.global_shader_parameter_set("paper_fade", Vector2(radius + 4.5, radius + 13.0))
	_build_environment()
	_build_floor()
	var h := Hall.duel_hall(self, radius)
	crowd = h["crowd"]
	lamps = h["lamps"]
	_build_barrier()
	_layout_zones(player_count, local_seat, seat_count)


# ---------------------------------------------------------------- 環境

static func make_environment() -> Environment:
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = PAPER
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.68, 0.75)
	e.ambient_light_energy = 0.5
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	e.glow_enabled = true
	e.glow_intensity = 0.35
	e.glow_bloom = 0.0
	e.glow_hdr_threshold = 1.02
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	return e


func _build_environment() -> void:
	var we := WorldEnvironment.new()
	env = make_environment()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.95, 0.85)
	sun.light_energy = 0.85
	sun.shadow_enabled = true
	sun.shadow_blur = 0.6
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 42.0
	sun.rotation_degrees = Vector3(-46, -38, 0)       # 光從鏡頭左後上方來
	add_child(sun)


func _build_floor() -> void:
	var mi := MeshInstance3D.new()
	var m := PlaneMesh.new()
	m.size = Vector2(90, 90)
	mi.mesh = m
	floor_mat = ShaderMaterial.new()
	floor_mat.shader = preload("res://shaders/floor.gdshader")
	floor_mat.set_shader_parameter("floor_tex", preload("res://assets/textures/floor.png"))
	floor_mat.set_shader_parameter("noise_tex", preload("res://assets/textures/noise.png"))
	floor_mat.set_shader_parameter("ring_r", radius)
	mi.material_override = floor_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# 瘟疫傳遞方向：法陣外圈繞行的箭頭
	direction_arrows = Node3D.new()
	direction_arrows.position = Vector3(0, 0.05, 0)
	add_child(direction_arrows)
	for i in 7:
		var a := TAU * i / 7.0
		var arrow := MeshInstance3D.new()
		var pr := PrismMesh.new()
		pr.size = Vector3(0.22, 0.34, 0.03)
		arrow.mesh = pr
		arrow.material_override = Ink.plain(Color("b98a35"), 0, 1.6)
		arrow.position = Vector3(cos(a) * 2.62, 0.0, sin(a) * 2.62)
		arrow.rotation = Vector3(-PI / 2, 0, 0)
		arrow.rotate_y(-a)
		arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		direction_arrows.add_child(arrow)


func _build_barrier() -> void:
	var mi := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = radius - 0.3
	m.bottom_radius = radius - 0.3
	m.height = 4.0
	m.radial_segments = 72
	m.rings = 1
	m.cap_top = false
	m.cap_bottom = false
	mi.mesh = m
	mi.position = Vector3(0, 2.0, 0)
	barrier_mat = ShaderMaterial.new()
	barrier_mat.shader = preload("res://shaders/barrier.gdshader")
	mi.material_override = barrier_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_push_hits()


## 法術或重擊的餘波撞上結界
func ripple(from: Vector3) -> void:
	var d := Vector3(from.x, 0, from.z)
	d = Vector3(0, 0, -1) if d.length() < 0.4 else d.normalized()
	if d.z > 0.5:                                      # 鏡頭這一側看不到，改到對面
		d.z = -d.z
	hits.append([d * (radius - 0.3) + Vector3(0, 1.2, 0), 0.0])
	if hits.size() > 4:
		hits.pop_front()


func _push_hits() -> void:
	var arr := PackedVector4Array()
	for i in 4:
		if i < hits.size():
			var p: Vector3 = hits[i][0]
			arr.append(Vector4(p.x, p.y, p.z, hits[i][1]))
		else:
			arr.append(Vector4(0, 0, 0, -1))
	barrier_mat.set_shader_parameter("hits", arr)


## 場邊反應：n 名學生歡呼
func cheer(n := 5) -> void:
	for i in n:
		if crowd.is_empty():
			return
		var c = crowd.pick_random()
		if c.action == "":
			c.play("cheer", randf_range(0.9, 1.6))


# ---------------------------------------------------------------- 區域

static func seat_color(seat: int, count: int) -> Color:
	return (TEAM_COLORS if count == 4 else SEAT_COLORS)[seat % 4]


## 依人數排列區域：本機玩家在下方（+Z，靠近鏡頭），其他人依座位順序逆時針。2v2 時隊友正好在對面
func _layout_zones(n: int, local_seat: int, seat_count: int) -> void:
	zones.clear()
	var anchor := maxi(local_seat, 0)
	var angles := []
	match n:
		2:
			angles = [PI / 2, -PI / 2]
		3:
			angles = [PI / 2, PI / 2 + TAU / 3, PI / 2 + 2 * TAU / 3]
		_:
			angles = [PI / 2, PI, -PI / 2, 0.0]
	for k in n:
		var seat := (anchor + k) % seat_count
		var ang: float = angles[k]
		var outward := Vector3(cos(ang), 0, sin(ang))
		var forward := -outward
		var right := Vector3(-outward.z, 0, outward.x)
		var flank := k > 0 and n > 2 and absf(outward.x) > 0.3                     # 左右兩側的座位
		var row_r := 2.75 if n == 2 else (3.8 if n == 3 else (4.4 if flank else 4.15))
		var hero_r := (6.0 if k == 0 else 6.1) if n == 2 else (6.9 if n == 3 else (7.35 if flank else 7.0))
		var dais := 0.35 if k == 0 else (0.95 if n == 2 else 0.65)     # 高台：讓英雄不被前排召喚物擋住
		var gap := 1.75 if n == 2 else (1.6 if n == 3 else 1.5)
		# 側邊玩家排成朝場中凸的弧：前後才不會互相遮擋、兩端離轉角的鄰家遠一點、每一隻往前撲都不用擠過旁邊的人
		var stagger := [0.40, 0.02, -0.30, 0.02, 0.40] if flank else [0.0, 0.0, 0.0, 0.0, 0.0]
		var hero_at := outward * hero_r
		if k == 0:                         # 自己的英雄站在左側，像越過肩膀看出去，不擋住場上的召喚物
			hero_at = outward * (4.3 if n == 2 else 6.5) - right * (4.9 if n == 2 else 4.6) * signf(right.x)
		var slots := []
		var shift := 0.60 * signf(right.x) if k == 0 and n == 2 else 0.0      # 站滿五隻時，最左邊那隻才不會貼著自己的英雄
		for i in 5:
			var off := (i - 2) * gap + shift
			slots.append(outward * (row_r + float(stagger[i])) + right * off)
		var devs := []
		for i in 4:
			var side := -1.0 if i % 2 == 0 else 1.0
			var lvl := float(i / 2)
			var dx := (2.2 if n == 2 else 1.9) + lvl * 0.35
			if k == 0:
				devs.append(outward * (4.9 if n == 2 else 5.9) - right * signf(right.x) * ((1.8 if n == 2 else 2.5) - i * 1.15))
			else:
				devs.append(outward * (hero_r - 0.3 - lvl * 0.95) + right * side * dx)
		var z := {
			"seat": seat, "angle": ang, "outward": outward, "forward": forward, "right": right,
			"hero_pos": hero_at + Vector3(0, dais, 0), "slots": slots, "gap": gap, "device_slots": devs,
			"color": seat_color(seat, seat_count),
			"target": {}, "current": {}, "emitters": {},
		}
		for key in TERRAIN_KEYS:
			z["target"][key] = 0.0
			z["current"][key] = 0.0
		_build_zone_emitters(z)
		_build_dais(hero_at, dais, z["color"])
		var tp := TerrainProps.new()
		add_child(tp)
		tp.setup(z, n)
		z["props"] = tp
		zones.append(z)
	_push_floor_uniforms()


func _build_dais(pos: Vector3, h: float, color: Color) -> void:
	Hall.prop(self, "dais", pos, 0.0, Vector3(1, h, 1))
	# 隊伍顏色的鑲邊
	var rim := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = 1.31
	cy.bottom_radius = 1.31
	cy.height = 0.07
	cy.radial_segments = 8
	rim.mesh = cy
	rim.material_override = Ink.plain(color, 1, 1.4)
	rim.position = pos + Vector3(0, h - 0.10, 0)
	rim.rotation_degrees.y = 22.5
	add_child(rim)


func zone_of(seat: int) -> Dictionary:
	for z in zones:
		if z["seat"] == seat:
			return z
	return {}


## 場地上會擋路的東西：英雄的高台、長出來的地形物件
func solids() -> Array:
	var out := []
	for z in zones:
		var h: Vector3 = z["hero_pos"]
		out.append(Space.drum(Vector3(h.x, 0, h.z), DAIS_R, h.y, "dais"))
		out.append_array(z["props"].solids())
	return out


func slot_position(seat: int, index: int, count: int) -> Vector3:
	return _slot_at(zone_of(seat), index - (count - 1) / 2.0 + 2.0)


## 一排召喚物各站哪裡。halves 是每一隻往左右伸多寬：體型大的多留一點，才不會穿過旁邊那隻
func row_positions(seat: int, halves: Array) -> Array:
	var z := zone_of(seat)
	if halves.is_empty() or z.is_empty():
		return []
	var gap: float = z["gap"]
	var xs := [0.0]
	for i in range(1, halves.size()):
		xs.append(float(xs[-1]) + maxf(gap, float(halves[i - 1]) + float(halves[i]) + 0.08))
	var span: float = xs[-1]
	var most := gap * 4.0 + (0.7 if zones.size() == 2 else 0.35)
	var least := gap * (halves.size() - 1)
	if span > most:                                    # 站不下：只壓縮多留的部分，數字才不會疊在一起
		var k := (most - least) / (span - least)
		for i in xs.size():
			xs[i] = i * gap + (float(xs[i]) - i * gap) * k
		span = most
	return xs.map(func(x): return _slot_at(z, 2.0 + (float(x) - span * 0.5) / gap))


func _slot_at(z: Dictionary, f: float) -> Vector3:
	if z.is_empty():
		return Vector3.ZERO
	var slots: Array = z["slots"]
	var lo := clampi(floori(f), 0, 3)
	return (slots[lo] as Vector3).lerp(slots[lo + 1], f - lo)


func _build_zone_emitters(z: Dictionary) -> void:
	var center: Vector3 = (z["hero_pos"] as Vector3).lerp(z["slots"][2], 0.45)
	center.y = 0.0
	# 顏色組、數量、速度、大小、重力、形狀
	var spec := {
		"fire": ["fire", 26, Vector3(0, 1.3, 0), 0.13, Vector3(0, 0.4, 0), VFX.BLOB],
		"water": ["water", 22, Vector3(0, 0.5, 0), 0.12, Vector3(0, 0.1, 0), VFX.BLOB],
		"wood": ["wood", 22, Vector3(0.5, 0.5, 0), 0.13, Vector3(0, -0.15, 0), VFX.LEAF],
		"wind": ["wind", 20, Vector3(2.4, 0.3, 0), 0.14, Vector3.ZERO, VFX.STREAK],
		"earth": ["earth", 18, Vector3(0, 0.4, 0), 0.12, Vector3(0, -0.3, 0), VFX.PUFF],
		"plague": ["plague", 24, Vector3(0, 0.35, 0), 0.34, Vector3(0, 0.05, 0), VFX.PUFF],
		"holy": ["holy", 24, Vector3(0, 0.6, 0), 0.15, Vector3.ZERO, VFX.STAR],
		"dark": ["warlock", 24, Vector3(0, 0.6, 0), 0.16, Vector3.ZERO, VFX.BLOB],
		"arcane": ["arcane", 26, Vector3(0, 0.6, 0), 0.15, Vector3.ZERO, VFX.STAR],
		"trick": ["trickster", 14, Vector3(0.4, 0.5, 0), 0.13, Vector3(0, -0.12, 0), VFX.LEAF],
		"dream": ["dream", 26, Vector3(0.1, 0.35, 0), 0.17, Vector3(0, 0.04, 0), VFX.STAR],
		"fallen": ["fallen", 24, Vector3(0.15, 0.7, 0), 0.17, Vector3(0, 0.25, 0), VFX.BLOB],
	}
	for key in spec:
		var s: Array = spec[key]
		var p := VFX.ambient(self, s[0], s[1], 2.4, s[2], s[3], s[4], 1.0, s[5], 0.9)
		var pm := p.process_material as ParticleProcessMaterial
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(4.0, 0.3, 2.6)
		p.position = center + Vector3(0, 0.35, 0)
		p.rotation.y = -float(z["angle"]) + PI * 0.5
		p.amount_ratio = 0.0
		p.visibility_aabb = AABB(Vector3(-6, -1, -6), Vector3(12, 8, 12))
		z["emitters"][key] = p


func set_terrain(seat: int, weights: Dictionary) -> void:
	var z := zone_of(seat)
	if z.is_empty():
		return
	for key in TERRAIN_KEYS:
		z["target"][key] = clampf(float(weights.get(key, 0.0)), 0.0, 1.0)


func set_direction(dir: int) -> void:
	direction = dir


func _process(delta: float) -> void:
	t += delta
	var changed := false
	for z in zones:
		for key in TERRAIN_KEYS:
			var cur: float = z["current"][key]
			var tgt: float = z["target"][key]
			if absf(cur - tgt) > 0.001:
				z["current"][key] = move_toward(cur, tgt, delta * 0.7)
				changed = true
		z["props"].update_weights(z["current"], delta)
		for key in z["emitters"]:
			var p: GPUParticles3D = z["emitters"][key]
			var w: float = z["current"][key]
			p.amount_ratio = clampf(w, 0.0, 1.0)
			p.emitting = w > 0.02
	var pg := clampf(plague_total / 12.0, 0.0, 1.0)
	if absf(pg - _sick) > 0.002:
		_sick = move_toward(_sick, pg, delta * 0.4)
		var paper := PAPER.lerp(PAPER_SICK, _sick)      # 瘟疫蔓延時，連紙頁都泛黃發霉
		env.background_color = paper
		RenderingServer.global_shader_parameter_set("paper_color", paper)
		changed = true
	if changed:
		_push_floor_uniforms()
	if direction_arrows != null:
		direction_arrows.rotation.y -= delta * 0.35 * direction
		direction_arrows.scale.x = move_toward(direction_arrows.scale.x, -1.0 if direction == -1 else 1.0, delta * 3.0)
	if not hits.is_empty():
		for h in hits:
			h[1] += delta * 0.9
		hits = hits.filter(func(h): return h[1] < 1.0)
		_push_hits()
	_murmur -= delta
	if _murmur <= 0.0:
		_murmur = randf_range(3.0, 7.0)
		cheer(1)


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("paper_color", PAPER)


func _push_floor_uniforms() -> void:
	var za := PackedVector4Array()
	var zb := PackedVector4Array()
	var zc := PackedVector4Array()
	var zd := PackedVector4Array()
	var zcol := PackedVector4Array()
	var zang := PackedFloat32Array()
	for i in 4:
		if i < zones.size():
			var c: Dictionary = zones[i]["current"]
			za.append(Vector4(c["fire"], c["water"], c["wood"], c["wind"]))
			zb.append(Vector4(c["earth"], c["plague"], c["holy"], c["dark"]))
			zc.append(Vector4(c["arcane"], c["active"], c["dead"], 0.0))
			zd.append(Vector4(c["trick"], c["dream"], c["fallen"], 0.0))
			var col: Color = zones[i]["color"]
			zcol.append(Vector4(col.r, col.g, col.b, 1.0))
			zang.append(float(zones[i]["angle"]))
		else:
			za.append(Vector4.ZERO)
			zb.append(Vector4.ZERO)
			zc.append(Vector4.ZERO)
			zd.append(Vector4.ZERO)
			zcol.append(Vector4.ZERO)
			zang.append(0.0)
	floor_mat.set_shader_parameter("zone_a", za)
	floor_mat.set_shader_parameter("zone_b", zb)
	floor_mat.set_shader_parameter("zone_c", zc)
	floor_mat.set_shader_parameter("zone_d", zd)
	floor_mat.set_shader_parameter("zone_color", zcol)
	floor_mat.set_shader_parameter("zone_angle", zang)
	floor_mat.set_shader_parameter("zone_count", zones.size())
	floor_mat.set_shader_parameter("plague_global", _sick)
	floor_mat.set_shader_parameter("circle_dir", float(-direction))

extends RefCounted
## 以基本幾何體程式化產生 3D 模型：召喚物、英雄、裝置。
## 模型面向 -Z，腳底在 y=0。中繼資料：height（高度）、float（是否漂浮）。
## 名為 "Spin" 的子節點會由 UnitNode 持續旋轉。

const ELEM := {
	"fire": Color(1.0, 0.45, 0.12), "water": Color(0.25, 0.6, 1.0), "wood": Color(0.35, 0.9, 0.35),
	"wind": Color(0.65, 1.0, 0.92), "earth": Color(0.78, 0.58, 0.3),
}

static var _mats := {}
static var _dot: Texture2D


# ---------------------------------------------------------------- 材質與零件

static func mat(color: Color, emission := 0.0, rough := 0.6, metal := 0.0, unshaded := false) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f|%.2f|%s" % [color.to_html(), emission, rough, metal, unshaded]
	if _mats.has(key):
		return _mats[key]
	if not unshaded and color.s < 0.25 and color.v > 0.78:
		color = Color.from_hsv(color.h, color.s, color.v * 0.8, color.a)     # 白色在強光下會過曝，稍微壓暗
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	if color.a < 0.999:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emission > 0.0 and not unshaded:
		# 壓低亮度並提高飽和度，避免發光色在色調映射後洗成白色
		var energy := emission * 0.7 if emission <= 1.0 else 0.7 + (emission - 1.0) * 0.22
		m.albedo_color = Color.from_hsv(color.h, minf(color.s * 1.15, 1.0), color.v * lerpf(1.0, 0.55, clampf(emission / 2.0, 0.0, 1.0)), color.a)
		m.emission_enabled = true
		m.emission = Color.from_hsv(color.h, minf(color.s * 1.25, 1.0), color.v)
		m.emission_energy_multiplier = energy
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mats[key] = m
	return m


static func crystal(color: Color) -> StandardMaterial3D:
	var key := "crystal|" + color.to_html()
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, 0.82)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic = 0.4
	m.roughness = 0.12
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 0.9
	m.rim_enabled = true
	m.rim = 0.8
	m.rim_tint = 0.3
	_mats[key] = m
	return m


static func part(parent: Node3D, mesh: Mesh, material: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation_degrees = rot
	mi.scale = scl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


static func sphere(r: float, segs := 16) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = segs
	m.rings = maxi(segs / 2, 3)
	return m


static func box(sx: float, sy: float, sz: float) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = Vector3(sx, sy, sz)
	return m


static func cyl(top: float, bottom: float, h: float, segs := 14) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = segs
	return m


static func capsule(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = maxf(h, r * 2.0)
	return m


static func torus(inner: float, outer: float) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = inner
	m.outer_radius = outer
	m.rings = 24
	m.ring_segments = 10
	return m


static func dot_texture() -> Texture2D:
	if _dot != null:
		return _dot
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.35, Color(1, 1, 1, 0.65))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	_dot = t
	return t


## 持續型粒子（光暈、火焰、毒霧…）
static func particles(parent: Node3D, color: Color, amount := 24, life := 1.2, vel := Vector3(0, 0.6, 0), spread := 0.35, size := 0.18, gravity := Vector3.ZERO, radius := 0.25) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius
	pm.direction = vel.normalized() if vel.length() > 0.001 else Vector3.UP
	pm.spread = spread * 180.0
	pm.initial_velocity_min = vel.length() * 0.6
	pm.initial_velocity_max = vel.length() * 1.2
	pm.gravity = gravity
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	var ramp := Gradient.new()
	ramp.set_color(0, Color(color.r, color.g, color.b, 0.0))
	ramp.add_point(0.15, Color(color.r, color.g, color.b, color.a))
	ramp.set_color(ramp.get_point_count() - 1, Color(color.r, color.g, color.b, 0.0))
	var rt := GradientTexture1D.new()
	rt.gradient = ramp
	pm.color_ramp = rt
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.6))
	curve.add_point(Vector2(0.4, 1.0))
	curve.add_point(Vector2(1, 0.2))
	var ct := CurveTexture.new()
	ct.curve = curve
	pm.scale_curve = ct
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.vertex_color_use_as_albedo = true
	qm.albedo_texture = dot_texture()
	qm.disable_receive_shadows = true
	q.material = qm
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 6, 6))
	parent.add_child(p)
	return p


static func glow_light(parent: Node3D, color: Color, energy := 1.2, rng := 2.5, pos := Vector3(0, 1, 0)) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng
	l.position = pos
	l.shadow_enabled = false
	parent.add_child(l)
	return l


static func eyes(parent: Node3D, pos: Vector3, gap: float, r: float, color := Color(0.05, 0.03, 0.06), glow := 0.0) -> void:
	for sx in [-1.0, 1.0]:
		part(parent, sphere(r, 10), mat(color, glow, 0.3), pos + Vector3(gap * sx, 0, 0))
		if glow <= 0.0:
			part(parent, sphere(r * 0.35, 6), mat(Color.WHITE, 0.6, 0.2), pos + Vector3(gap * sx + r * 0.3, r * 0.35, -r * 0.6))


static func root_node(id: String, height: float, floating := false) -> Node3D:
	var r := Node3D.new()
	r.name = id
	r.set_meta("height", height)
	r.set_meta("float", floating)
	return r


# ---------------------------------------------------------------- 入口

static func build(id: String) -> Node3D:
	match id:
		"fire_spirit", "water_spirit", "wood_spirit", "wind_spirit", "earth_spirit":
			return spirit(id.trim_suffix("_spirit"))
		"clay_spirit_king":
			return clay_king()
		"spirit_amalgam":
			return amalgam()
		"rabbit":
			return rabbit()
		"imp":
			return imp()
		"wraith":
			return wraith()
		"underworld_king":
			return underworld_king()
		"twin_demon":
			return twin_demon()
		"gate_of_light":
			return gate_of_light()
		"light_wisp":
			return wisp()
		"light_aegis":
			return aegis()
		"guardian_beast":
			return quadruped(id, {"body": Color(0.95, 0.85, 0.6), "scale": 1.35, "mane": Color(1.0, 0.75, 0.3), "glow": Color(1, 0.9, 0.5), "ears": "round"})
		"angel_statue":
			return angel_statue()
		"arcane_cat":
			return arcane_beast(id, {"scale": 0.7, "ears": "pointy", "tail": 0.6, "snout": 0.1})
		"arcane_dog":
			return arcane_beast(id, {"scale": 0.9, "ears": "floppy", "tail": 0.35, "snout": 0.2})
		"arcane_jackal":
			return arcane_beast(id, {"scale": 0.95, "ears": "tall", "tail": 0.5, "snout": 0.3, "leg": 1.25})
		"arcane_pig":
			return arcane_beast(id, {"scale": 0.85, "ears": "small", "tail": 0.15, "snout": 0.18, "fat": 1.4, "leg": 0.7, "pig": true})
		"arcane_bear":
			return arcane_beast(id, {"scale": 1.35, "ears": "round", "tail": 0.1, "snout": 0.15, "fat": 1.35})
		"arcane_bison":
			return arcane_beast(id, {"scale": 1.3, "ears": "small", "tail": 0.3, "snout": 0.12, "fat": 1.25, "horns": true, "hump": true})
		"arcane_stag":
			return arcane_beast(id, {"scale": 1.15, "ears": "small", "tail": 0.12, "snout": 0.22, "leg": 1.5, "antlers": true})
		"crow":
			return crow()
		"plague_rat":
			return quadruped(id, {"body": Color(0.42, 0.45, 0.36), "scale": 0.7, "ears": "round", "tail": 0.9, "snout": 0.25, "eye": Color(1, 0.2, 0.15), "plague": true, "tail_color": Color(0.85, 0.55, 0.6)})
		"filth_pig":
			return quadruped(id, {"body": Color(0.45, 0.5, 0.25), "scale": 1.15, "ears": "small", "tail": 0.15, "snout": 0.18, "fat": 1.45, "leg": 0.7, "pig": true, "plague": true, "eye": Color(0.9, 0.9, 0.2)})
		"stray_cat":
			return quadruped(id, {"body": Color(0.22, 0.24, 0.2), "scale": 0.75, "ears": "pointy", "tail": 0.7, "snout": 0.08, "eye": Color(0.4, 1.0, 0.3), "plague": true})
	return generic(id)


# ---------------------------------------------------------------- 元素法師

static func spirit(element: String) -> Node3D:
	match element:
		"fire":
			return fire_spirit()
		"water":
			return water_spirit()
		"wood":
			return wood_spirit()
		"wind":
			return wind_spirit()
	return earth_spirit()


static func _brows(parent: Node3D, pos: Vector3, gap: float, w: float, color: Color, tilt := 22.0) -> void:
	for sx in [-1.0, 1.0]:
		part(parent, box(w, w * 0.28, w * 0.3), mat(color, 0.0, 0.8), pos + Vector3(gap * sx, 0, 0), Vector3(0, 0, tilt * sx))


static func _floating_body(id: String, height: float, y: float) -> Array:
	var r := root_node(id, height, true)
	var body := Node3D.new()
	body.position = Vector3(0, y, 0)
	r.add_child(body)
	return [r, body]


## 火精靈：燃燒的火苗，頭頂火焰、雙手火球
static func fire_spirit() -> Node3D:
	var rb := _floating_body("fire_spirit", 1.7, 0.72)
	var r: Node3D = rb[0]
	var body: Node3D = rb[1]
	var outer := mat(Color(0.95, 0.27, 0.05), 1.0, 0.6)
	var mid := mat(Color(1.0, 0.5, 0.08), 1.4, 0.6)
	var core := mat(Color(1.0, 0.82, 0.25), 1.7, 0.5)
	part(body, sphere(0.36, 18), outer, Vector3.ZERO, Vector3.ZERO, Vector3(1, 1.05, 0.95))
	part(body, cyl(0.0, 0.31, 0.62, 12), outer, Vector3(0, 0.44, 0.03), Vector3(8, 0, 0))
	part(body, cyl(0.0, 0.16, 0.42, 10), mid, Vector3(0.21, 0.36, 0.02), Vector3(0, 0, -24))
	part(body, cyl(0.0, 0.15, 0.38, 10), mid, Vector3(-0.21, 0.34, 0.02), Vector3(0, 0, 26))
	part(body, cyl(0.26, 0.02, 0.4, 12), mid, Vector3(0, -0.38, 0))
	part(body, sphere(0.26, 16), core, Vector3(0, -0.05, -0.16), Vector3.ZERO, Vector3(1, 1.05, 0.9))
	eyes(body, Vector3(0, 0.08, -0.36), 0.11, 0.05, Color(0.12, 0.03, 0.02))
	_brows(body, Vector3(0, 0.17, -0.37), 0.11, 0.12, Color(0.35, 0.06, 0.02))
	part(body, box(0.13, 0.035, 0.03), mat(Color(0.35, 0.06, 0.02)), Vector3(0, -0.06, -0.39))
	for sx in [-1.0, 1.0]:
		part(body, sphere(0.11, 12), mid, Vector3(0.52 * sx, 0.02, -0.12))
		part(body, cyl(0.0, 0.09, 0.22, 8), outer, Vector3(0.54 * sx, 0.15, -0.1), Vector3(0, 0, -8 * sx))
	particles(body, Color(1, 0.5, 0.12, 0.8), 26, 0.9, Vector3(0, 1.3, 0), 0.2, 0.24, Vector3(0, 0.5, 0), 0.24)
	glow_light(r, ELEM["fire"], 1.1, 2.6, Vector3(0, 1.0, -0.3))
	return r


## 水精靈：半透明水滴，底部水環
static func water_spirit() -> Node3D:
	var rb := _floating_body("water_spirit", 1.6, 0.75)
	var r: Node3D = rb[0]
	var body: Node3D = rb[1]
	var skin := mat(Color(0.2, 0.52, 0.98, 0.72), 0.35, 0.06, 0.15)
	var light := mat(Color(0.62, 0.88, 1.0), 0.7, 0.15)
	part(body, sphere(0.38, 20), skin)
	part(body, cyl(0.0, 0.29, 0.5, 14), skin, Vector3(0.02, 0.45, 0.04), Vector3(10, 0, -6))
	part(body, sphere(0.2, 14), mat(Color(0.12, 0.36, 0.85), 0.5, 0.2), Vector3(0, -0.06, 0.02))
	part(body, sphere(0.06, 8), light, Vector3(-0.17, 0.2, -0.27))
	eyes(body, Vector3(0, 0.05, -0.36), 0.12, 0.06, Color(0.02, 0.06, 0.2))
	part(body, torus(0.035, 0.05), mat(Color(0.02, 0.1, 0.3)), Vector3(0, -0.1, -0.375), Vector3(90, 0, 0))
	for sx in [-1.0, 1.0]:
		part(body, sphere(0.1, 12), skin, Vector3(0.53 * sx, -0.06, -0.08))
		part(body, cyl(0.0, 0.075, 0.16, 10), skin, Vector3(0.53 * sx, 0.05, -0.08))
	part(body, torus(0.4, 0.49), mat(Color(0.35, 0.72, 1.0, 0.6), 0.6, 0.05), Vector3(0, -0.42, 0), Vector3.ZERO, Vector3(1, 0.6, 1))
	part(body, torus(0.26, 0.32), mat(Color(0.6, 0.88, 1.0, 0.6), 0.6, 0.05), Vector3(0, -0.52, 0), Vector3.ZERO, Vector3(1, 0.6, 1))
	particles(body, Color(0.5, 0.8, 1.0, 0.7), 14, 1.3, Vector3(0, -0.5, 0), 0.5, 0.1, Vector3(0, -1.2, 0), 0.35)
	glow_light(r, ELEM["water"], 0.9, 2.4, Vector3(0, 1.0, -0.3))
	return r


## 木精靈：小樹人，樹冠、枝條手臂與樹根腳
static func wood_spirit() -> Node3D:
	var r := root_node("wood_spirit", 1.8)
	var bark := mat(Color(0.42, 0.27, 0.15), 0.0, 0.95)
	var leaf_a := mat(Color(0.2, 0.58, 0.16), 0.1, 0.9)
	var leaf_b := mat(Color(0.42, 0.75, 0.2), 0.15, 0.9)
	part(r, cyl(0.21, 0.27, 0.8, 9), bark, Vector3(0, 0.62, 0))
	for i in 4:
		var a := TAU * i / 4.0 + 0.4
		part(r, cyl(0.06, 0.02, 0.42, 6), bark, Vector3(cos(a) * 0.24, 0.17, sin(a) * 0.24), Vector3(sin(a) * -38, 0, cos(a) * 38))
	part(r, sphere(0.36, 10), leaf_a, Vector3(0, 1.2, 0.02))
	part(r, sphere(0.25, 9), leaf_b, Vector3(-0.27, 1.12, -0.06))
	part(r, sphere(0.25, 9), leaf_b, Vector3(0.27, 1.14, -0.04))
	part(r, sphere(0.24, 9), leaf_b, Vector3(0.04, 1.48, 0))
	for sx in [-1.0, 1.0]:
		part(r, cyl(0.03, 0.055, 0.5, 6), bark, Vector3(0.38 * sx, 0.78, -0.08), Vector3(-24, 0, -58 * sx))
		part(r, sphere(0.13, 8), leaf_a, Vector3(0.6 * sx, 0.93, -0.16))
		part(r, sphere(0.05, 8), mat(Color(1.0, 0.45, 0.4), 0.4), Vector3(0.2 * sx, 1.36, -0.24))
	eyes(r, Vector3(0, 0.76, -0.23), 0.09, 0.045, Color(0.75, 1.0, 0.35), 2.0)
	part(r, box(0.14, 0.035, 0.03), mat(Color(0.16, 0.09, 0.05)), Vector3(0, 0.6, -0.245))
	part(r, cyl(0.02, 0.05, 0.16, 6), bark, Vector3(0, 0.68, -0.29), Vector3(-80, 0, 0))
	particles(r, Color(0.55, 1.0, 0.4, 0.7), 10, 1.9, Vector3(0, 0.25, 0), 0.8, 0.1, Vector3.ZERO, 0.5).position = Vector3(0, 1.0, 0)
	glow_light(r, ELEM["wood"], 0.7, 2.2, Vector3(0, 1.2, -0.5))
	return r


## 風精靈：雲團身體、龍捲尾巴
static func wind_spirit() -> Node3D:
	var rb := _floating_body("wind_spirit", 1.7, 1.0)
	var r: Node3D = rb[0]
	var body: Node3D = rb[1]
	var cloud := mat(Color(0.8, 0.96, 0.94), 0.18, 0.95)
	var shade := mat(Color(0.52, 0.82, 0.8), 0.15, 0.95)
	part(body, sphere(0.3, 14), cloud)
	part(body, sphere(0.21, 12), cloud, Vector3(-0.27, 0.02, 0.03))
	part(body, sphere(0.21, 12), cloud, Vector3(0.27, 0.02, 0.03))
	part(body, sphere(0.22, 12), cloud, Vector3(0.08, 0.23, 0.02))
	part(body, sphere(0.17, 12), shade, Vector3(-0.15, 0.2, 0.08))
	part(body, sphere(0.2, 12), shade, Vector3(0, -0.12, 0.1))
	eyes(body, Vector3(0, 0.04, -0.29), 0.1, 0.05, Color(0.05, 0.25, 0.28))
	part(body, sphere(0.05, 10), mat(Color(0.05, 0.25, 0.28)), Vector3(0, -0.09, -0.27), Vector3.ZERO, Vector3(1, 1.2, 0.5))
	for sx in [-1.0, 1.0]:
		part(body, sphere(0.045, 8), mat(Color(1.0, 0.7, 0.7), 0.2), Vector3(0.19 * sx, -0.05, -0.23))
	var spin := Node3D.new()
	spin.name = "Spin"
	body.add_child(spin)
	var air := mat(Color(0.62, 0.95, 0.9, 0.55), 0.6, 0.5)
	for i in 5:
		var rr := 0.29 - i * 0.05
		part(spin, torus(rr, rr + 0.05), air, Vector3(sin(i * 1.5) * 0.05, -0.28 - i * 0.12, cos(i * 1.5) * 0.05), Vector3(8 - i * 3, 0, 6))
	part(spin, torus(0.55, 0.575), mat(Color(0.75, 1.0, 0.95, 0.5), 0.8), Vector3.ZERO, Vector3(18, 0, 10))
	particles(body, Color(0.8, 1.0, 0.95, 0.6), 18, 1.0, Vector3(0.6, 0.1, 0), 0.9, 0.12, Vector3.ZERO, 0.5)
	glow_light(r, ELEM["wind"], 0.6, 2.2, Vector3(0, 1.2, -0.4))
	return r


## 土精靈：小石像，漂浮的石拳與背上水晶
static func earth_spirit() -> Node3D:
	var r := root_node("earth_spirit", 1.6)
	var rock := mat(Color(0.52, 0.39, 0.26), 0.0, 1.0)
	var dark := mat(Color(0.36, 0.27, 0.19), 0.0, 1.0)
	part(r, sphere(0.42, 6), rock, Vector3(0, 0.66, 0.02), Vector3(0, 20, 8), Vector3(1.08, 0.95, 0.85))
	part(r, sphere(0.25, 6), rock, Vector3(0, 1.18, -0.1), Vector3(10, 40, 0), Vector3(1.1, 0.95, 1))
	for sx in [-1.0, 1.0]:
		part(r, box(0.24, 0.3, 0.28), dark, Vector3(0.2 * sx, 0.15, 0), Vector3(0, 12 * sx, 0))
		part(r, sphere(0.24, 5), dark, Vector3(0.43 * sx, 0.96, 0.02), Vector3(15, 30 * sx, 0))
		part(r, sphere(0.21, 5), rock, Vector3(0.63 * sx, 0.45, -0.18), Vector3(20, 50 * sx, 10))
		part(r, cyl(0.0, 0.08, 0.36, 5), crystal(Color(1.0, 0.7, 0.25)), Vector3(0.17 * sx, 1.02, 0.32), Vector3(38, 0, -22 * sx))
	part(r, cyl(0.0, 0.1, 0.48, 5), crystal(Color(1.0, 0.7, 0.25)), Vector3(0, 1.12, 0.32), Vector3(30, 0, 0))
	eyes(r, Vector3(0, 1.2, -0.31), 0.09, 0.045, Color(1.0, 0.72, 0.2), 2.4)
	_brows(r, Vector3(0, 1.29, -0.31), 0.09, 0.13, Color(0.3, 0.22, 0.15), 16.0)
	part(r, sphere(0.09, 5), mat(Color(0.35, 0.5, 0.2), 0.0, 1.0), Vector3(-0.3, 1.18, 0.05))
	particles(r, Color(0.8, 0.65, 0.4, 0.5), 8, 1.6, Vector3(0, -0.3, 0), 0.7, 0.12, Vector3(0, -0.5, 0), 0.4).position = Vector3(0, 0.8, 0)
	glow_light(r, Color(1.0, 0.7, 0.35), 0.6, 2.0, Vector3(0, 1.2, -0.5))
	return r


static func clay_king() -> Node3D:
	var r := root_node("clay_spirit_king", 2.5)
	var clay := mat(Color(0.62, 0.42, 0.28), 0.0, 0.95)
	var dark := mat(Color(0.45, 0.3, 0.2), 0.0, 1.0)
	part(r, box(0.35, 0.7, 0.4), dark, Vector3(-0.3, 0.35, 0))
	part(r, box(0.35, 0.7, 0.4), dark, Vector3(0.3, 0.35, 0))
	part(r, box(1.2, 1.0, 0.75), clay, Vector3(0, 1.2, 0))
	part(r, box(0.9, 0.3, 0.6), dark, Vector3(0, 0.72, 0))
	part(r, box(0.32, 0.95, 0.35), clay, Vector3(-0.8, 1.15, 0), Vector3(0, 0, 8))
	part(r, box(0.32, 0.95, 0.35), clay, Vector3(0.8, 1.15, 0), Vector3(0, 0, -8))
	part(r, sphere(0.25, 10), dark, Vector3(-0.85, 0.6, 0))
	part(r, sphere(0.25, 10), dark, Vector3(0.85, 0.6, 0))
	part(r, box(0.6, 0.5, 0.55), clay, Vector3(0, 1.95, 0))
	eyes(r, Vector3(0, 2.0, -0.28), 0.14, 0.06, Color(1, 0.85, 0.4), 3.0)
	var gold := mat(Color(1.0, 0.8, 0.3), 0.6, 0.3, 0.8)
	part(r, cyl(0.36, 0.36, 0.12, 12), gold, Vector3(0, 2.26, 0))
	for i in 5:
		var a := TAU * i / 5.0
		part(r, cyl(0.0, 0.06, 0.22, 6), gold, Vector3(cos(a) * 0.33, 2.42, sin(a) * 0.33))
	var cols := ["fire", "water", "wood", "wind", "earth"]
	for i in 5:
		part(r, sphere(0.09, 10), mat(ELEM[cols[i]], 2.5, 0.2), Vector3(-0.4 + i * 0.2, 1.35, -0.39))
	glow_light(r, Color(1, 0.8, 0.5), 0.8, 3.0, Vector3(0, 1.5, -0.8))
	return r


static func amalgam() -> Node3D:
	var r := root_node("spirit_amalgam", 1.3, true)
	var body := Node3D.new()
	body.position = Vector3(0, 0.8, 0)
	r.add_child(body)
	var spin := Node3D.new()
	spin.name = "Spin"
	body.add_child(spin)
	var cols := ["fire", "water", "wood", "wind", "earth"]
	for i in 5:
		var a := TAU * i / 5.0
		part(spin, sphere(0.18, 12), mat(ELEM[cols[i]], 1.8, 0.3), Vector3(cos(a) * 0.17, sin(a * 3.0) * 0.08, sin(a) * 0.17))
	part(body, sphere(0.3, 16), mat(Color(1, 1, 1, 0.25), 0.6, 0.1))
	eyes(body, Vector3(0, 0.05, -0.3), 0.09, 0.045)
	particles(body, Color(1, 0.9, 0.7, 0.6), 14, 1.2, Vector3(0, 0.4, 0), 0.9, 0.1, Vector3.ZERO, 0.3)
	glow_light(r, Color(1, 0.9, 0.8), 0.8, 2.0, Vector3(0, 0.8, 0))
	return r


# ---------------------------------------------------------------- 邪靈術士

static func rabbit() -> Node3D:
	var r := root_node("rabbit", 1.0)
	var fur := mat(Color(0.93, 0.9, 0.95), 0.0, 0.9)
	var pink := mat(Color(1.0, 0.65, 0.75), 0.0, 0.8)
	part(r, sphere(0.3, 14), fur, Vector3(0, 0.32, 0.05), Vector3.ZERO, Vector3(1, 0.9, 1.25))
	part(r, sphere(0.2, 14), fur, Vector3(0, 0.6, -0.25))
	for sx in [-1.0, 1.0]:
		part(r, capsule(0.05, 0.42), fur, Vector3(0.08 * sx, 0.92, -0.22), Vector3(-10, 0, 10 * sx))
		part(r, capsule(0.03, 0.3), pink, Vector3(0.08 * sx, 0.92, -0.255), Vector3(-10, 0, 10 * sx))
		part(r, sphere(0.08, 8), fur, Vector3(0.14 * sx, 0.06, -0.15), Vector3.ZERO, Vector3(1, 0.6, 1.6))
	part(r, sphere(0.09, 10), fur, Vector3(0, 0.38, 0.42))
	eyes(r, Vector3(0, 0.66, -0.42), 0.09, 0.035, Color(0.9, 0.1, 0.2), 1.5)
	part(r, sphere(0.025, 6), pink, Vector3(0, 0.58, -0.44))
	return r


static func imp() -> Node3D:
	var r := root_node("imp", 1.2)
	var skin := mat(Color(0.75, 0.15, 0.12), 0.0, 0.7)
	var dark := mat(Color(0.25, 0.05, 0.08), 0.0, 0.8)
	part(r, sphere(0.26, 14), skin, Vector3(0, 0.5, 0), Vector3.ZERO, Vector3(1, 1.15, 0.9))
	part(r, sphere(0.22, 14), skin, Vector3(0, 0.92, -0.04))
	for sx in [-1.0, 1.0]:
		part(r, cyl(0.0, 0.05, 0.22, 6), dark, Vector3(0.12 * sx, 1.14, -0.02), Vector3(-10, 0, -25 * sx))
		part(r, capsule(0.05, 0.3), skin, Vector3(0.12 * sx, 0.15, 0))
		part(r, capsule(0.045, 0.32), skin, Vector3(0.3 * sx, 0.55, -0.05), Vector3(20, 0, 35 * sx))
		var wing := part(r, box(0.5, 0.36, 0.02), mat(Color(0.35, 0.05, 0.1, 0.92), 0.3), Vector3(0.32 * sx, 0.78, 0.22), Vector3(15, -30 * sx, 25 * sx))
		wing.name = "Wing%d" % (1 if sx > 0 else 0)
	part(r, cyl(0.015, 0.03, 0.45, 6), skin, Vector3(0, 0.38, 0.32), Vector3(60, 0, 0))
	part(r, cyl(0.0, 0.06, 0.1, 4), dark, Vector3(0, 0.25, 0.52), Vector3(-30, 0, 0))
	eyes(r, Vector3(0, 0.95, -0.2), 0.08, 0.04, Color(1.0, 0.85, 0.2), 3.0)
	glow_light(r, Color(1, 0.3, 0.1), 0.6, 1.8, Vector3(0, 0.9, -0.4))
	return r


static func wraith() -> Node3D:
	var r := root_node("wraith", 1.9, true)
	var body := Node3D.new()
	body.position = Vector3(0, 0.35, 0)
	r.add_child(body)
	var cloth := mat(Color(0.32, 0.28, 0.42, 0.78), 0.4, 0.6)
	part(body, cyl(0.28, 0.08, 1.1, 14), cloth, Vector3(0, 0.55, 0), Vector3(180, 0, 0))
	part(body, sphere(0.3, 14), cloth, Vector3(0, 1.2, 0), Vector3.ZERO, Vector3(1, 1.1, 1))
	part(body, sphere(0.2, 12), mat(Color(0.02, 0.0, 0.05)), Vector3(0, 1.18, -0.14))
	eyes(body, Vector3(0, 1.2, -0.3), 0.08, 0.04, Color(0.4, 1.0, 1.0), 4.0)
	for sx in [-1.0, 1.0]:
		part(body, capsule(0.06, 0.6), cloth, Vector3(0.32 * sx, 0.75, -0.1), Vector3(-30, 0, 25 * sx))
	particles(body, Color(0.6, 0.5, 0.9, 0.5), 20, 1.6, Vector3(0, -0.4, 0.2), 0.5, 0.25, Vector3.ZERO, 0.25)
	glow_light(r, Color(0.5, 0.8, 1.0), 0.7, 2.2, Vector3(0, 1.5, -0.4))
	return r


static func underworld_king() -> Node3D:
	var r := root_node("underworld_king", 2.9)
	var armor := mat(Color(0.12, 0.1, 0.14), 0.0, 0.35, 0.85)
	var crack := mat(Color(1.0, 0.2, 0.08), 3.0, 0.4)
	var gold := mat(Color(0.95, 0.7, 0.2), 0.4, 0.25, 0.9)
	for sx in [-1.0, 1.0]:
		part(r, box(0.3, 0.9, 0.35), armor, Vector3(0.25 * sx, 0.45, 0))
		part(r, sphere(0.28, 12), armor, Vector3(0.62 * sx, 2.0, 0), Vector3.ZERO, Vector3(1.2, 0.9, 1))
		part(r, box(0.25, 0.9, 0.28), armor, Vector3(0.72 * sx, 1.45, 0), Vector3(0, 0, 6 * sx))
	part(r, box(1.0, 1.2, 0.6), armor, Vector3(0, 1.5, 0))
	part(r, box(0.12, 0.8, 0.02), crack, Vector3(0, 1.5, -0.31))
	part(r, box(0.6, 0.06, 0.02), crack, Vector3(0, 1.7, -0.31))
	part(r, box(0.42, 0.45, 0.42), armor, Vector3(0, 2.32, 0))
	eyes(r, Vector3(0, 2.35, -0.22), 0.1, 0.045, Color(1, 0.15, 0.05), 5.0)
	part(r, cyl(0.26, 0.26, 0.1, 10), gold, Vector3(0, 2.6, 0))
	for i in 7:
		var a := TAU * i / 7.0
		part(r, cyl(0.0, 0.05, 0.3, 5), gold, Vector3(cos(a) * 0.24, 2.78, sin(a) * 0.24))
	part(r, box(1.1, 1.8, 0.05), mat(Color(0.35, 0.02, 0.06), 0.1, 0.9), Vector3(0, 1.3, 0.35), Vector3(-8, 0, 0))
	part(r, box(0.08, 1.6, 0.18), mat(Color(0.75, 0.75, 0.85), 0.5, 0.2, 0.9), Vector3(0.95, 1.1, -0.25), Vector3(-20, 0, -10))
	particles(r, Color(1, 0.25, 0.05, 0.6), 18, 1.4, Vector3(0, 0.8, 0), 0.5, 0.2, Vector3.ZERO, 0.6)
	glow_light(r, Color(1, 0.25, 0.1), 1.4, 3.5, Vector3(0, 2.0, -0.6))
	return r


static func twin_demon() -> Node3D:
	var r := root_node("twin_demon", 1.7)
	var skin := mat(Color(0.55, 0.15, 0.45), 0.0, 0.7)
	var horn := mat(Color(0.95, 0.9, 0.8), 0.0, 0.4)
	part(r, sphere(0.36, 14), skin, Vector3(0, 0.85, 0), Vector3.ZERO, Vector3(1.25, 1.1, 0.9))
	for sx in [-1.0, 1.0]:
		part(r, capsule(0.08, 0.6), skin, Vector3(0.18 * sx, 0.3, 0))
		part(r, capsule(0.07, 0.55), skin, Vector3(0.5 * sx, 0.85, -0.05), Vector3(10, 0, 30 * sx))
		var head := Node3D.new()
		head.position = Vector3(0.22 * sx, 1.38, -0.02)
		r.add_child(head)
		part(head, sphere(0.2, 12), skin)
		part(head, cyl(0.0, 0.05, 0.25, 6), horn, Vector3(0.1 * sx, 0.2, 0), Vector3(0, 0, -30 * sx))
		eyes(head, Vector3(0, 0.03, -0.18), 0.07, 0.035, Color(1.0, 0.9, 0.2) if sx > 0 else Color(0.3, 1.0, 0.9), 3.0)
	glow_light(r, Color(0.9, 0.3, 0.8), 0.6, 2.0, Vector3(0, 1.3, -0.5))
	return r


# ---------------------------------------------------------------- 聖光法師

static func gate_of_light() -> Node3D:
	var r := root_node("gate_of_light", 2.5)
	var stone := mat(Color(0.92, 0.88, 0.8), 0.0, 0.7)
	var gold := mat(Color(1.0, 0.82, 0.35), 0.8, 0.3, 0.8)
	for sx in [-1.0, 1.0]:
		part(r, cyl(0.13, 0.17, 2.0, 10), stone, Vector3(0.72 * sx, 1.0, 0))
		part(r, box(0.42, 0.18, 0.42), stone, Vector3(0.72 * sx, 0.09, 0))
	for i in 9:
		var a := PI * i / 8.0
		part(r, box(0.26, 0.2, 0.3), gold if i % 2 == 0 else stone, Vector3(cos(a) * 0.72, 2.0 + sin(a) * 0.45, 0), Vector3(0, 0, rad_to_deg(a) - 90))
	var q := QuadMesh.new()
	q.size = Vector2(1.25, 2.0)
	part(r, q, mat(Color(1.0, 0.92, 0.6, 0.7), 2.5, 0.1, 0.0, true), Vector3(0, 1.05, 0))
	particles(r, Color(1, 0.95, 0.7, 0.8), 24, 1.6, Vector3(0, 0.5, -0.4), 0.4, 0.12, Vector3.ZERO, 0.6)
	glow_light(r, Color(1, 0.9, 0.6), 2.0, 4.0, Vector3(0, 1.2, -0.4))
	return r


static func wisp() -> Node3D:
	var r := root_node("light_wisp", 1.4, true)
	var body := Node3D.new()
	body.position = Vector3(0, 0.95, 0)
	r.add_child(body)
	part(body, sphere(0.18, 16), mat(Color(1, 0.95, 0.75), 4.0, 0.1, 0.0, true))
	part(body, sphere(0.3, 16), mat(Color(1, 0.9, 0.5, 0.25), 1.5, 0.1))
	var spin := Node3D.new()
	spin.name = "Spin"
	body.add_child(spin)
	part(spin, torus(0.4, 0.43), mat(Color(1, 0.85, 0.4), 2.0, 0.2), Vector3.ZERO, Vector3(70, 0, 0))
	part(spin, torus(0.48, 0.5), mat(Color(1, 0.95, 0.7), 1.5, 0.2), Vector3.ZERO, Vector3(-40, 0, 50))
	particles(body, Color(1, 0.95, 0.6, 0.8), 18, 1.5, Vector3(0, 0.4, 0), 1.0, 0.09, Vector3.ZERO, 0.35)
	glow_light(r, Color(1, 0.9, 0.6), 1.5, 3.0, Vector3(0, 1.0, 0))
	return r


static func aegis() -> Node3D:
	var r := root_node("light_aegis", 1.7, true)
	var body := Node3D.new()
	body.position = Vector3(0, 0.95, 0)
	r.add_child(body)
	var silver := mat(Color(0.9, 0.92, 1.0), 0.2, 0.25, 0.85)
	var gold := mat(Color(1.0, 0.8, 0.3), 1.0, 0.3, 0.9)
	part(body, box(0.6, 0.75, 0.08), silver, Vector3(0, 0.05, -0.1))
	part(body, box(0.42, 0.42, 0.08), silver, Vector3(0, -0.38, -0.1), Vector3(0, 0, 45))
	part(body, sphere(0.12, 12), gold, Vector3(0, 0.05, -0.16))
	part(body, box(0.06, 0.6, 0.02), gold, Vector3(0, 0.0, -0.15))
	for sx in [-1.0, 1.0]:
		for i in 4:
			part(body, box(0.55 - i * 0.08, 0.1, 0.03), mat(Color(1, 1, 1), 0.6, 0.5), Vector3((0.45 + i * 0.05) * sx, 0.3 - i * 0.13, 0.05), Vector3(0, 0, (25 - i * 14) * sx))
	glow_light(r, Color(0.9, 0.95, 1.0), 1.0, 2.5, Vector3(0, 1.0, -0.4))
	return r


static func angel_statue() -> Node3D:
	var r := root_node("angel_statue", 2.9)
	var stone := mat(Color(0.78, 0.78, 0.8), 0.0, 0.85)
	part(r, cyl(0.6, 0.7, 0.3, 12), mat(Color(0.6, 0.6, 0.64), 0.0, 0.9), Vector3(0, 0.15, 0))
	part(r, cyl(0.2, 0.5, 1.6, 14), stone, Vector3(0, 1.1, 0))
	part(r, sphere(0.25, 14), stone, Vector3(0, 2.15, 0))
	part(r, torus(0.22, 0.27), mat(Color(1, 0.88, 0.45), 3.0, 0.2), Vector3(0, 2.55, 0))
	for sx in [-1.0, 1.0]:
		part(r, capsule(0.07, 0.7), stone, Vector3(0.3 * sx, 1.55, -0.15), Vector3(-40, 0, 15 * sx))
		for i in 5:
			part(r, box(1.0 - i * 0.12, 0.14, 0.05), stone, Vector3((0.55 + i * 0.04) * sx, 2.0 - i * 0.22, 0.25), Vector3(0, -15 * sx, (35 - i * 12) * sx))
	part(r, box(0.08, 1.2, 0.08), mat(Color(0.85, 0.85, 0.9), 0.6, 0.3, 0.8), Vector3(0, 1.55, -0.5), Vector3(-10, 0, 0))
	eyes(r, Vector3(0, 2.18, -0.22), 0.08, 0.035, Color(1, 0.95, 0.7), 3.0)
	glow_light(r, Color(1, 0.92, 0.7), 1.0, 3.0, Vector3(0, 2.4, -0.4))
	return r


# ---------------------------------------------------------------- 四足動物

static func quadruped(id: String, o: Dictionary) -> Node3D:
	var s: float = o.get("scale", 1.0)
	var fat: float = o.get("fat", 1.0)
	var legl: float = o.get("leg", 1.0)
	var r := root_node(id, 1.2 * s + 0.3, false)
	var body_m: Material = o.get("material", mat(o.get("body", Color(0.6, 0.5, 0.4)), 0.0, 0.85))
	var leg_h := 0.42 * s * legl
	var body := Node3D.new()
	body.position = Vector3(0, leg_h + 0.22 * s * fat, 0)
	r.add_child(body)
	part(body, sphere(0.3 * s, 14), body_m, Vector3.ZERO, Vector3.ZERO, Vector3(1.0 * fat, 0.85 * fat, 1.6))
	if o.get("hump", false):
		part(body, sphere(0.25 * s, 12), body_m, Vector3(0, 0.2 * s, -0.15 * s))
	for lx in [-1.0, 1.0]:
		for lz in [-1.0, 1.0]:
			part(r, cyl(0.055 * s * fat, 0.045 * s, leg_h + 0.1, 8), body_m, Vector3(0.17 * s * lx * fat, leg_h * 0.5, 0.3 * s * lz))
	var head := Node3D.new()
	head.position = body.position + Vector3(0, 0.22 * s, -0.52 * s)
	r.add_child(head)
	part(head, sphere(0.2 * s, 12), body_m)
	var snout: float = o.get("snout", 0.15)
	if o.get("pig", false):
		part(head, cyl(0.09 * s, 0.1 * s, 0.12 * s, 10), mat(Color(0.95, 0.65, 0.65) if not o.get("plague", false) else Color(0.6, 0.55, 0.35)), Vector3(0, -0.03 * s, -0.2 * s), Vector3(90, 0, 0))
	elif snout > 0.0:
		part(head, sphere(0.11 * s, 10), body_m, Vector3(0, -0.05 * s, -0.16 * s - snout * s * 0.5), Vector3.ZERO, Vector3(0.9, 0.8, 1.0 + snout * 3.0))
		part(head, sphere(0.035 * s, 6), mat(Color(0.08, 0.05, 0.05)), Vector3(0, -0.02 * s, -0.24 * s - snout * s))
	match str(o.get("ears", "")):
		"pointy":
			for sx in [-1.0, 1.0]:
				part(head, cyl(0.0, 0.07 * s, 0.16 * s, 4), body_m, Vector3(0.11 * s * sx, 0.18 * s, 0), Vector3(0, 0, -15 * sx))
		"tall":
			for sx in [-1.0, 1.0]:
				part(head, cyl(0.0, 0.06 * s, 0.28 * s, 4), body_m, Vector3(0.09 * s * sx, 0.24 * s, 0.02), Vector3(0, 0, -10 * sx))
		"floppy":
			for sx in [-1.0, 1.0]:
				part(head, capsule(0.05 * s, 0.22 * s), body_m, Vector3(0.18 * s * sx, 0.02, 0), Vector3(0, 0, 20 * sx))
		"round":
			for sx in [-1.0, 1.0]:
				part(head, sphere(0.07 * s, 8), body_m, Vector3(0.14 * s * sx, 0.16 * s, 0.02))
		"small":
			for sx in [-1.0, 1.0]:
				part(head, sphere(0.05 * s, 6), body_m, Vector3(0.14 * s * sx, 0.14 * s, 0.03), Vector3.ZERO, Vector3(1, 1.4, 0.6))
	if o.has("mane"):
		part(head, sphere(0.3 * s, 12), mat(o["mane"], 0.3, 0.9), Vector3(0, 0, 0.06 * s), Vector3.ZERO, Vector3(1.1, 1.1, 0.7))
	if o.get("horns", false):
		for sx in [-1.0, 1.0]:
			part(head, cyl(0.0, 0.05 * s, 0.32 * s, 8), mat(Color(0.95, 0.9, 0.8), 0.2, 0.3), Vector3(0.2 * s * sx, 0.12 * s, -0.02), Vector3(0, 0, -70 * sx))
	if o.get("antlers", false):
		var am := mat(Color(0.95, 0.85, 0.6), 0.6, 0.4)
		for sx in [-1.0, 1.0]:
			part(head, cyl(0.015 * s, 0.025 * s, 0.4 * s, 6), am, Vector3(0.1 * s * sx, 0.32 * s, 0), Vector3(0, 0, -25 * sx))
			part(head, cyl(0.012 * s, 0.02 * s, 0.25 * s, 6), am, Vector3(0.2 * s * sx, 0.44 * s, -0.04), Vector3(-20, 0, -60 * sx))
			part(head, cyl(0.012 * s, 0.02 * s, 0.22 * s, 6), am, Vector3(0.14 * s * sx, 0.55 * s, 0.02), Vector3(10, 0, 10 * sx))
	var tail: float = o.get("tail", 0.3)
	if tail > 0.0:
		var tm: Material = mat(o["tail_color"], 0.0, 0.8) if o.has("tail_color") else body_m
		part(body, cyl(0.015 * s, 0.04 * s, tail * s, 6), tm, Vector3(0, 0.08 * s, 0.48 * s + tail * s * 0.4), Vector3(-60, 0, 0))
	var eye_col: Color = o.get("eye", Color(0.05, 0.03, 0.05))
	var glow := 2.5 if o.has("eye") else 0.0
	eyes(head, Vector3(0, 0.05 * s, -0.17 * s), 0.08 * s, 0.035 * s, eye_col, glow)
	if o.get("plague", false):
		particles(r, Color(0.5, 0.9, 0.2, 0.45), 12, 2.0, Vector3(0, 0.25, 0), 1.0, 0.22, Vector3.ZERO, 0.4 * s)
	if o.has("glow"):
		glow_light(r, o["glow"], 1.0, 3.0, Vector3(0, 1.2, -0.4))
	return r


static func arcane_beast(id: String, o: Dictionary) -> Node3D:
	var c := Color(0.45, 0.55, 1.0)
	o["material"] = crystal(c)
	o["eye"] = Color(0.85, 0.95, 1.0)
	var r := quadruped(id, o)
	var ring := Node3D.new()
	ring.name = "Spin"
	ring.position = Vector3(0, 0.05, 0)
	r.add_child(ring)
	var s: float = o.get("scale", 1.0)
	part(ring, torus(0.55 * s, 0.6 * s), mat(Color(0.6, 0.7, 1.0, 0.7), 2.5, 0.2, 0.0, true), Vector3.ZERO, Vector3.ZERO, Vector3(1, 0.05, 1))
	for i in 6:
		var a := TAU * i / 6.0
		part(ring, box(0.07 * s, 0.01, 0.07 * s), mat(Color(0.8, 0.85, 1.0), 3.0, 0.2, 0.0, true), Vector3(cos(a) * 0.68 * s, 0, sin(a) * 0.68 * s), Vector3(0, rad_to_deg(a), 0))
	particles(r, Color(0.6, 0.7, 1.0, 0.7), 14, 1.4, Vector3(0, 0.6, 0), 0.4, 0.1, Vector3.ZERO, 0.5 * s)
	glow_light(r, c, 1.0, 2.5, Vector3(0, 0.8, 0))
	return r


static func crow() -> Node3D:
	var r := root_node("crow", 1.1, true)
	var body := Node3D.new()
	body.position = Vector3(0, 0.75, 0)
	r.add_child(body)
	var black := mat(Color(0.06, 0.06, 0.09), 0.0, 0.4, 0.3)
	part(body, sphere(0.2, 12), black, Vector3.ZERO, Vector3.ZERO, Vector3(0.9, 0.9, 1.5))
	part(body, sphere(0.13, 12), black, Vector3(0, 0.12, -0.27))
	part(body, cyl(0.0, 0.045, 0.16, 6), mat(Color(0.85, 0.7, 0.2)), Vector3(0, 0.1, -0.44), Vector3(-90, 0, 0))
	eyes(body, Vector3(0, 0.16, -0.36), 0.06, 0.025, Color(1, 0.15, 0.1), 3.0)
	for sx in [-1.0, 1.0]:
		var w := part(body, box(0.55, 0.03, 0.26), black, Vector3(0.32 * sx, 0.05, 0.02), Vector3(0, 0, 20 * sx))
		w.name = "Wing%d" % (1 if sx > 0 else 0)
	part(body, box(0.18, 0.03, 0.3), black, Vector3(0, 0.0, 0.38), Vector3(-15, 0, 0))
	particles(body, Color(0.4, 0.8, 0.2, 0.35), 8, 1.8, Vector3(0, -0.2, 0), 0.8, 0.15, Vector3.ZERO, 0.2)
	return r


# ---------------------------------------------------------------- 其他

static func generic(id: String) -> Node3D:
	var r := root_node(id, 1.4, true)
	var c: Color = CardDB.card_color(id)
	part(r, sphere(0.35, 16), mat(c, 1.5, 0.3), Vector3(0, 0.9, 0))
	return r


## 英雄：法師造型 + 各英雄配件
static func hero(id: String, faction) -> Node3D:
	var fc: Color = CardDB.faction_color(faction) if faction != null else Color(0.7, 0.7, 0.7)
	var r := root_node(id, 2.3)
	var robe := mat(fc.darkened(0.35), 0.0, 0.8)
	var trim := mat(fc.lerp(Color(1, 0.85, 0.4), 0.5), 0.5, 0.4, 0.6)
	var skin := mat(Color(0.95, 0.8, 0.68), 0.0, 0.7)
	if id == "ernest":
		part(r, box(0.5, 0.5, 0.3), mat(Color(0.25, 0.3, 0.55), 0.0, 0.8), Vector3(0, 0.55, 0))
		part(r, box(0.7, 0.7, 0.38), skin, Vector3(0, 1.25, 0))
		for sx in [-1.0, 1.0]:
			part(r, capsule(0.12, 0.7), skin, Vector3(0.48 * sx, 1.2, -0.1), Vector3(-35, 0, 15 * sx))
			part(r, sphere(0.14, 10), mat(Color(0.55, 0.65, 1.0), 2.5, 0.2), Vector3(0.55 * sx, 0.95, -0.42))
		part(r, sphere(0.24, 14), skin, Vector3(0, 1.82, 0))
		part(r, torus(0.22, 0.26), mat(Color(0.85, 0.15, 0.15), 0.3), Vector3(0, 1.9, 0))
		eyes(r, Vector3(0, 1.84, -0.22), 0.08, 0.03)
		glow_light(r, Color(0.5, 0.6, 1.0), 1.0, 3.0, Vector3(0, 1.2, -0.6))
		return r
	part(r, cyl(0.22, 0.6, 1.4, 16), robe, Vector3(0, 0.7, 0))
	part(r, torus(0.24, 0.3), trim, Vector3(0, 1.0, 0))
	part(r, sphere(0.28, 12), robe, Vector3(0, 1.45, 0), Vector3.ZERO, Vector3(1.4, 0.7, 1))
	part(r, box(0.85, 1.3, 0.04), mat(fc.darkened(0.55), 0.0, 0.9), Vector3(0, 0.9, 0.28), Vector3(-6, 0, 0))
	var head := Node3D.new()
	head.position = Vector3(0, 1.75, 0)
	r.add_child(head)
	if id == "lelaiye":
		part(head, sphere(0.23, 14), mat(Color(0.92, 0.9, 0.85), 0.0, 0.6))
		eyes(head, Vector3(0, 0.03, -0.2), 0.08, 0.05, Color(0.7, 0.2, 1.0), 4.0)
	else:
		part(head, sphere(0.23, 14), skin)
		eyes(head, Vector3(0, 0.03, -0.21), 0.08, 0.03)
	match id:
		"bell":
			part(head, sphere(0.3, 14), mat(Color(0.3, 0.25, 0.15), 0.0, 0.9), Vector3(0, 0.05, 0.12), Vector3.ZERO, Vector3(1.05, 1.1, 1.05))
			part(r, torus(0.4, 0.44), mat(Color(0.55, 0.35, 0.15)), Vector3(0.1, 1.4, 0.35), Vector3(0, 90, 70), Vector3(1, 1, 0.5))
			part(r, cyl(0.07, 0.07, 0.6, 8), mat(Color(0.4, 0.25, 0.1)), Vector3(-0.25, 1.35, 0.32), Vector3(20, 0, 20))
		"patty":
			part(head, cyl(0.0, 0.32, 0.6, 12), mat(fc.darkened(0.2), 0.0, 0.8), Vector3(0, 0.38, 0), Vector3(-8, 0, 0))
			var spin := Node3D.new()
			spin.name = "Spin"
			spin.position = Vector3(0, 1.2, 0)
			r.add_child(spin)
			var cols := ["fire", "water", "wood", "wind", "earth"]
			for i in 5:
				var a := TAU * i / 5.0
				part(spin, sphere(0.08, 10), mat(ELEM[cols[i]], 2.5, 0.2), Vector3(cos(a) * 0.8, 0, sin(a) * 0.8))
		"professor_elun":
			part(head, cyl(0.18, 0.18, 0.4, 12), mat(Color(0.1, 0.08, 0.12)), Vector3(0, 0.35, 0))
			part(head, cyl(0.3, 0.3, 0.03, 12), mat(Color(0.1, 0.08, 0.12)), Vector3(0, 0.16, 0))
			for sx in [-1.0, 1.0]:
				part(head, torus(0.04, 0.055), mat(Color(0.9, 0.8, 0.4), 0.4, 0.3, 0.8), Vector3(0.08 * sx, 0.03, -0.22), Vector3(90, 0, 0))
		"lelaiye":
			part(head, sphere(0.3, 14), mat(Color(0.12, 0.05, 0.18), 0.0, 0.9), Vector3(0, 0.05, 0.12), Vector3.ZERO, Vector3(1.05, 1.15, 1.05))
		"tewen":
			part(r, box(0.08, 0.35, 0.02), mat(Color(0.3, 0.95, 0.4), 1.5), Vector3(0, 1.15, -0.45))
			part(r, box(0.25, 0.08, 0.02), mat(Color(0.3, 0.95, 0.4), 1.5), Vector3(0, 1.2, -0.45))
			part(head, sphere(0.25, 14), mat(Color(0.95, 0.95, 0.9), 0.0, 0.8), Vector3(0, 0.1, 0.07), Vector3.ZERO, Vector3(1.0, 0.85, 1.0))
		"mule":
			var steel := mat(Color(0.75, 0.78, 0.85), 0.1, 0.3, 0.9)
			for sx in [-1.0, 1.0]:
				part(r, sphere(0.2, 10), steel, Vector3(0.38 * sx, 1.5, 0))
			part(r, cyl(0.35, 0.35, 0.06, 16), steel, Vector3(-0.55, 1.05, -0.15), Vector3(0, 0, 90))
			part(r, sphere(0.1, 10), mat(Color(1, 0.85, 0.4), 1.5, 0.3, 0.8), Vector3(-0.6, 1.05, -0.15))
			part(head, sphere(0.25, 14), steel, Vector3(0, 0.09, 0.07), Vector3.ZERO, Vector3(1.0, 0.9, 1.0))
		"rhine_maxwell":
			part(head, cyl(0.0, 0.3, 0.7, 12), mat(Color(0.15, 0.2, 0.55), 0.0, 0.8), Vector3(0, 0.42, 0.05), Vector3(-12, 0, 0))
			part(head, cyl(0.42, 0.42, 0.03, 16), mat(Color(0.15, 0.2, 0.55)), Vector3(0, 0.14, 0))
			part(head, sphere(0.05, 8), mat(Color(0.6, 0.8, 1.0), 3.0), Vector3(0, 0.78, 0.15))
		"ubuntu":
			var dark := mat(Color(0.12, 0.14, 0.1), 0.0, 0.8)
			part(head, cyl(0.0, 0.07, 0.35, 8), mat(Color(0.85, 0.8, 0.65), 0.0, 0.6), Vector3(0, -0.04, -0.33), Vector3(-90, 0, 0))
			part(head, cyl(0.45, 0.45, 0.04, 16), dark, Vector3(0, 0.18, 0))
			part(head, cyl(0.18, 0.22, 0.3, 12), dark, Vector3(0, 0.33, 0))
			for sx in [-1.0, 1.0]:
				part(head, sphere(0.06, 8), mat(Color(0.5, 1.0, 0.3), 2.0, 0.1), Vector3(0.09 * sx, 0.05, -0.2))
			particles(r, Color(0.45, 0.85, 0.2, 0.4), 14, 2.0, Vector3(0, 0.3, 0), 1.0, 0.3, Vector3.ZERO, 0.6)
		"dora":
			part(head, sphere(0.3, 14), mat(Color(0.25, 0.4, 0.2), 0.0, 0.9), Vector3(0, 0.05, 0.12), Vector3.ZERO, Vector3(1.05, 1.15, 1.05))
			particles(r, Color(0.55, 0.9, 0.3, 0.45), 16, 2.0, Vector3(0, 0.4, 0), 1.0, 0.25, Vector3.ZERO, 0.5)
		_:
			part(head, cyl(0.0, 0.3, 0.6, 12), robe, Vector3(0, 0.38, 0))
	var staff := Node3D.new()
	staff.position = Vector3(0.55, 0, -0.15)
	r.add_child(staff)
	part(staff, cyl(0.03, 0.04, 1.9, 8), mat(Color(0.35, 0.22, 0.12), 0.0, 0.8), Vector3(0, 0.95, 0))
	part(staff, sphere(0.11, 12), mat(fc.lerp(Color.WHITE, 0.3), 3.0, 0.2), Vector3(0, 1.98, 0))
	glow_light(staff, fc, 1.2, 3.0, Vector3(0, 2.0, 0))
	return r


## 裝置：小台座 + 圖示物件
static func device(id: String) -> Node3D:
	var d: Dictionary = CardDB.card(id)
	var c: Color = CardDB.card_color(id)
	var r := root_node(id, 1.0)
	part(r, cyl(0.28, 0.32, 0.14, 12), mat(Color(0.3, 0.27, 0.32), 0.0, 0.8), Vector3(0, 0.07, 0))
	var item := Node3D.new()
	item.name = "Spin"
	item.position = Vector3(0, 0.15, 0)
	r.add_child(item)
	if id.ends_with("_totem"):
		part(item, cyl(0.09, 0.12, 0.6, 8), mat(Color(0.45, 0.3, 0.18), 0.0, 0.9), Vector3(0, 0.3, 0))
		part(item, sphere(0.13, 12), mat(c, 2.5, 0.2), Vector3(0, 0.72, 0))
	else:
		match id:
			"holy_sword":
				part(item, box(0.07, 0.7, 0.02), mat(Color(0.9, 0.92, 1.0), 1.2, 0.2, 0.9), Vector3(0, 0.55, 0))
				part(item, box(0.3, 0.05, 0.06), mat(Color(1, 0.8, 0.3), 0.8, 0.3, 0.9), Vector3(0, 0.2, 0))
				part(item, cyl(0.025, 0.025, 0.18, 6), mat(Color(0.4, 0.25, 0.1)), Vector3(0, 0.08, 0))
			"blessed_disciple", "silent_disciple":
				var col := Color(0.95, 0.92, 0.8) if id == "blessed_disciple" else Color(0.35, 0.35, 0.42)
				part(item, cyl(0.06, 0.16, 0.42, 10), mat(col, 0.0, 0.8), Vector3(0, 0.21, 0))
				part(item, sphere(0.08, 10), mat(Color(0.95, 0.8, 0.68)), Vector3(0, 0.5, 0))
				part(item, torus(0.07, 0.09), mat(Color(1, 0.9, 0.5), 2.0), Vector3(0, 0.65, 0))
			"doom_necklace":
				part(item, torus(0.16, 0.19), mat(Color(0.75, 0.7, 0.6), 0.2, 0.3, 0.9), Vector3(0, 0.4, 0), Vector3(90, 0, 0))
				part(item, sphere(0.07, 10), mat(Color(0.6, 0.1, 0.8), 2.5), Vector3(0, 0.22, 0))
			"old_tome":
				part(item, box(0.36, 0.08, 0.28), mat(Color(0.45, 0.2, 0.12), 0.0, 0.9), Vector3(0, 0.25, 0), Vector3(0, 0, -15))
				part(item, box(0.3, 0.02, 0.24), mat(Color(0.95, 0.9, 0.75), 1.0), Vector3(0, 0.3, 0), Vector3(0, 0, -15))
			"arcane_gun":
				part(item, box(0.14, 0.18, 0.34), mat(Color(0.3, 0.3, 0.4), 0.0, 0.4, 0.8), Vector3(0, 0.35, 0))
				part(item, cyl(0.04, 0.04, 0.35, 8), mat(Color(0.5, 0.6, 1.0), 2.5), Vector3(0, 0.4, -0.3), Vector3(90, 0, 0))
			"arcane_battery":
				part(item, cyl(0.1, 0.1, 0.4, 10), mat(Color(0.5, 0.6, 1.0, 0.6), 1.0, 0.1), Vector3(0, 0.3, 0))
				part(item, cyl(0.05, 0.05, 0.36, 8), mat(Color(0.7, 0.8, 1.0), 3.0), Vector3(0, 0.3, 0))
			"quack_luggage":
				part(item, box(0.36, 0.26, 0.2), mat(Color(0.45, 0.3, 0.18), 0.0, 0.8), Vector3(0, 0.25, 0))
				part(item, torus(0.06, 0.08), mat(Color(0.2, 0.15, 0.1)), Vector3(0, 0.42, 0), Vector3(90, 0, 0))
			"terminal_care":
				part(item, box(0.1, 0.42, 0.06), mat(Color(0.4, 0.95, 0.3), 1.5), Vector3(0, 0.35, 0))
				part(item, box(0.32, 0.1, 0.06), mat(Color(0.4, 0.95, 0.3), 1.5), Vector3(0, 0.4, 0))
			"gas_device":
				part(item, cyl(0.13, 0.13, 0.45, 10), mat(Color(0.35, 0.4, 0.3), 0.0, 0.5, 0.6), Vector3(0, 0.3, 0))
				particles(item, Color(0.5, 0.9, 0.2, 0.5), 12, 1.6, Vector3(0, 0.5, 0), 0.4, 0.2, Vector3.ZERO, 0.1).position = Vector3(0, 0.6, 0)
			"crow_doctor_mask":
				part(item, sphere(0.16, 12), mat(Color(0.12, 0.12, 0.1), 0.0, 0.6), Vector3(0, 0.4, 0))
				part(item, cyl(0.0, 0.07, 0.3, 8), mat(Color(0.85, 0.8, 0.65)), Vector3(0, 0.38, -0.22), Vector3(-90, 0, 0))
			_:
				part(item, cyl(0.025, 0.03, 0.6, 8), mat(Color(0.4, 0.28, 0.15)), Vector3(0, 0.3, 0))
				part(item, sphere(0.1, 12), mat(c, 2.5, 0.2), Vector3(0, 0.65, 0))
	if d.get("faction", "") == "arcane" or d.has("element"):
		glow_light(r, c, 0.6, 1.5, Vector3(0, 0.8, 0))
	return r

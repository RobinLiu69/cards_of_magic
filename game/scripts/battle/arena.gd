extends Node3D
## 戰場：天空與燈光、石造競技場、各玩家區域與會隨戰況改變的地形。
## 地形權重（火、水、木、風、土、瘟疫、聖光、暗影、奧術）由對戰狀態推算，平滑過渡。

const MF := preload("res://scripts/battle/monster_factory.gd")
const VFX := preload("res://scripts/battle/vfx.gd")
const TerrainProps := preload("res://scripts/battle/terrain_props.gd")

## 競技場下方翻騰的雲海
const CLOUD_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec3 tint : source_color = vec3(0.34, 0.24, 0.5);
varying vec3 wpos;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) { float v = 0.0; float a = 0.5; for (int i = 0; i < 5; i++) { v += a * noise(p); p = p * 2.03 + 7.1; a *= 0.5; } return v; }
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wpos.xz * 0.06;
	vec2 q = vec2(fbm(p + TIME * 0.018), fbm(p + 5.2 - TIME * 0.014));
	float n = fbm(p * 1.4 + q * 1.8);
	float hi = smoothstep(0.42, 0.78, n);
	vec3 deep = tint * 0.10;
	vec3 mid = tint * 0.42;
	vec3 top = mix(tint * 1.25, vec3(1.0, 0.72, 0.62), 0.25);
	ALBEDO = mix(mix(deep, mid, smoothstep(0.2, 0.55, n)), top, hi * 0.6);
}
"""

const SEAT_COLORS := [Color(0.35, 0.65, 1.0), Color(1.0, 0.38, 0.32), Color(0.45, 0.9, 0.4), Color(0.95, 0.7, 0.25)]
const TERRAIN_KEYS := ["fire", "water", "wood", "wind", "earth", "plague", "holy", "dark", "arcane", "active", "dead"]

const FLOOR_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform vec4 zone_a[4];
uniform vec4 zone_b[4];
uniform vec4 zone_c[4];
uniform vec4 zone_color[4];
uniform float zone_angle[4];
uniform int zone_count = 2;
uniform vec3 base_color : source_color = vec3(0.27, 0.26, 0.27);
uniform float plague_global = 0.0;
varying vec3 wpos;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) { float v = 0.0; float a = 0.5; for (int i = 0; i < 4; i++) { v += a * noise(p); p *= 2.03; a *= 0.5; } return v; }
float adiff(float a, float b) { float d = mod(a - b + 3.14159265, 6.2831853) - 3.14159265; return abs(d); }

void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 p = wpos.xz;
	float r = length(p);
	float th = atan(p.y, p.x);
	vec4 A = vec4(0.0); vec4 B = vec4(0.0); vec4 C = vec4(0.0); vec4 TC = vec4(0.0);
	float wsum = 0.0;
	float half_w = 3.14159265 / float(max(zone_count, 1));
	for (int i = 0; i < 4; i++) {
		if (i >= zone_count) break;
		float d = adiff(th, zone_angle[i]);
		float w = 1.0 - smoothstep(half_w - 0.22, half_w + 0.22, d);
		A += zone_a[i] * w; B += zone_b[i] * w; C += zone_c[i] * w; TC += zone_color[i] * w;
		wsum += w;
	}
	if (wsum > 0.0) { A /= wsum; B /= wsum; C /= wsum; TC /= wsum; }
	float zmask = smoothstep(2.4, 3.0, r) * (1.0 - smoothstep(10.2, 10.8, r));
	A *= zmask; B *= zmask; C *= zmask;

	// 石板
	float n = fbm(p * 1.2);
	vec2 tile = p * 0.85;
	vec2 g = abs(fract(vec2(tile.x + floor(tile.y) * 0.5, tile.y)) - 0.5);
	float grout = smoothstep(0.44, 0.5, max(g.x, g.y));
	vec3 col = base_color * (0.72 + 0.55 * n) * (1.0 - grout * 0.5);
	float rough = 0.88;
	float metal = 0.0;
	vec3 emit = vec3(0.0);

	// 中央法陣
	float ring1 = smoothstep(0.04, 0.0, abs(r - 2.55));
	float ring2 = smoothstep(0.025, 0.0, abs(r - 2.25));
	emit += vec3(0.75, 0.55, 1.0) * (ring1 + ring2) * 0.7;
	col = mix(col, vec3(0.18, 0.16, 0.22), smoothstep(2.6, 2.5, r) * 0.6);
	// 外圈
	col = mix(col, vec3(0.2, 0.19, 0.22), smoothstep(10.4, 10.6, r));
	emit += vec3(0.9, 0.7, 0.4) * smoothstep(0.03, 0.0, abs(r - 10.45)) * 0.5;

	// 土
	col = mix(col, vec3(0.42, 0.3, 0.19) * (0.65 + 0.7 * fbm(p * 2.6)), B.x * 0.85);
	// 木
	float moss = smoothstep(0.3, 0.62, fbm(p * 1.6 + 3.0));
	col = mix(col, vec3(0.16, 0.4, 0.1) * (0.7 + 0.6 * fbm(p * 7.0)), A.z * mix(0.45, 1.0, moss));
	// 水
	float pud = smoothstep(0.42, 0.56, fbm(p * 0.8 + 7.0));
	col = mix(col, vec3(0.04, 0.14, 0.3), A.y * pud * 0.9);
	rough = mix(rough, 0.04, A.y * pud);
	metal = mix(metal, 0.35, A.y * pud);
	emit += vec3(0.1, 0.35, 0.7) * A.y * pud * (0.08 + 0.06 * sin(TIME * 1.7 + p.x * 2.0));
	// 火
	float crack = smoothstep(0.035, 0.0, abs(fbm(p * 1.35 + 11.0) - 0.5));
	col = mix(col, col * 0.3, A.x * 0.75);
	emit += vec3(1.0, 0.33, 0.04) * crack * A.x * (1.3 + 0.6 * sin(TIME * 2.3 + p.x * 1.3));
	// 風
	float streak = smoothstep(0.93, 1.0, sin(p.x * 2.4 + p.y * 1.3 + TIME * 2.2 + fbm(p * 1.8) * 5.0));
	emit += vec3(0.65, 0.95, 0.9) * streak * A.w * 0.5;
	col = mix(col, col * 1.15 + vec3(0.04), A.w * 0.4);
	// 瘟疫
	float pl = clamp(B.y + plague_global * 0.15, 0.0, 1.0);
	float slime = smoothstep(0.38, 0.62, fbm(p * 1.05 + vec2(TIME * 0.04, -TIME * 0.03)));
	col = mix(col, vec3(0.2, 0.32, 0.07), pl * (0.35 + 0.65 * slime));
	emit += vec3(0.28, 0.85, 0.08) * pl * slime * (0.22 + 0.2 * sin(TIME * 3.1 + p.y * 2.4));
	rough = mix(rough, 0.25, pl * slime);
	// 聖光
	emit += vec3(1.0, 0.82, 0.4) * B.z * (0.06 + 0.3 * smoothstep(0.62, 0.92, fbm(p * 2.8 + TIME * 0.08)));
	col = mix(col, col * vec3(1.15, 1.08, 0.9), B.z * 0.5);
	// 暗影
	float vein = smoothstep(0.03, 0.0, abs(fbm(p * 2.1 + 5.0) - 0.5));
	emit += vec3(0.62, 0.12, 0.95) * vein * B.w * (0.45 + 0.25 * sin(TIME * 1.4 + p.y));
	col = mix(col, col * vec3(0.75, 0.65, 0.85), B.w * 0.6);
	// 奧術
	vec2 ag = abs(fract(p * 1.25) - 0.5);
	float gridl = smoothstep(0.035, 0.0, min(ag.x, ag.y));
	emit += vec3(0.3, 0.45, 1.0) * gridl * C.x * (0.6 + 0.4 * sin(TIME * 2.0 + p.x * 0.8 + p.y * 0.5));
	// 回合中的玩家：隊伍色微光；淘汰：變暗
	emit += TC.rgb * C.y * 0.10 * zmask;
	col = mix(col, vec3(dot(col, vec3(0.33))) * 0.45, C.z);
	emit *= (1.0 - C.z * 0.85);

	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = emit;
}
"""

var zones: Array = []          # 每個玩家區域：Dictionary
var env: Environment
var sun: DirectionalLight3D
var floor_mat: ShaderMaterial
var center_circle: MeshInstance3D
var center_mat: ShaderMaterial
var direction_arrows: Node3D
var cloud_mat: ShaderMaterial
var direction := 1
var plague_total := 0
var braziers: Array = []
var t := 0.0


func build(player_count: int, local_seat: int, seat_count: int) -> void:
	_build_environment()
	_build_floor()
	_build_ring()
	_build_backdrop()
	_layout_zones(player_count, local_seat, seat_count)


# ---------------------------------------------------------------- 環境

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.07, 0.06, 0.18)
	sm.sky_horizon_color = Color(0.45, 0.27, 0.42)
	sm.ground_bottom_color = Color(0.03, 0.02, 0.05)
	sm.ground_horizon_color = Color(0.3, 0.2, 0.3)
	sm.sun_angle_max = 20.0
	sm.sun_curve = 0.1
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.6, 0.72)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.05
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.fog_enabled = true
	env.fog_light_color = Color(0.32, 0.25, 0.42)
	env.fog_density = 0.008
	env.fog_sky_affect = 0.25
	env.ssao_enabled = true
	env.ssao_intensity = 1.4
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.08
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_color = Color(0.95, 0.93, 1.0)
	sun.light_energy = 0.95
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	sun.rotation_degrees = Vector3(-52, -35, 0)
	add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(1.0, 0.6, 0.45)
	rim.light_energy = 0.35
	rim.rotation_degrees = Vector3(-20, 150, 0)
	add_child(rim)


func _build_floor() -> void:
	var mi := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = 11.0
	m.bottom_radius = 11.3
	m.height = 0.6
	m.radial_segments = 96
	m.rings = 1
	mi.mesh = m
	floor_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = FLOOR_SHADER
	floor_mat.shader = sh
	mi.material_override = floor_mat
	mi.position = Vector3(0, -0.3, 0)
	add_child(mi)
	center_circle = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(5.2, 5.2)
	center_circle.mesh = pm
	center_mat = ShaderMaterial.new()
	center_mat.shader = VFX.circle_shader()
	center_mat.set_shader_parameter("color", Color(0.65, 0.45, 1.0))
	center_mat.set_shader_parameter("alpha", 0.8)
	center_mat.set_shader_parameter("glow", 1.2)
	center_circle.material_override = center_mat
	center_circle.position = Vector3(0, 0.02, 0)
	center_circle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(center_circle)
	# 中央浮空水晶
	var crystal := MeshInstance3D.new()
	var cm := SphereMesh.new()
	cm.radius = 0.35
	cm.height = 1.1
	cm.radial_segments = 6
	cm.rings = 2
	crystal.mesh = cm
	crystal.material_override = MF.crystal(Color(0.6, 0.4, 1.0))
	crystal.position = Vector3(0, 1.4, 0)
	crystal.name = "Crystal"
	add_child(crystal)
	MF.glow_light(self, Color(0.6, 0.45, 1.0), 1.5, 6.0, Vector3(0, 1.6, 0))
	MF.particles(self, Color(0.7, 0.55, 1.0, 0.6), 30, 2.5, Vector3(0, 0.5, 0), 0.6, 0.12, Vector3.ZERO, 1.6).position = Vector3(0, 0.6, 0)
	# 瘟疫傳遞方向箭頭
	direction_arrows = Node3D.new()
	direction_arrows.position = Vector3(0, 0.05, 0)
	add_child(direction_arrows)
	for i in 6:
		var a := TAU * i / 6.0
		var arrow := MeshInstance3D.new()
		var pr := PrismMesh.new()
		pr.size = Vector3(0.35, 0.5, 0.05)
		arrow.mesh = pr
		arrow.material_override = MF.mat(Color(0.5, 0.95, 0.35), 1.6, 0.4)
		arrow.position = Vector3(cos(a) * 1.95, 0.02, sin(a) * 1.95)
		arrow.rotation = Vector3(-PI / 2, 0, 0)
		arrow.rotate_y(-a)
		arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		direction_arrows.add_child(arrow)


func _build_ring() -> void:
	var stone := MF.mat(Color(0.36, 0.33, 0.38), 0.0, 0.9)
	var dark := MF.mat(Color(0.22, 0.2, 0.25), 0.0, 0.95)
	var wall := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 11.0
	tm.outer_radius = 12.4
	tm.rings = 96
	tm.ring_segments = 8
	wall.mesh = tm
	wall.material_override = dark
	wall.scale = Vector3(1, 0.7, 1)
	wall.position = Vector3(0, 0.1, 0)
	add_child(wall)
	for i in 12:
		var a := TAU * (i + 0.5) / 12.0
		var pos := Vector3(cos(a) * 12.2, 0, sin(a) * 12.2)
		if pos.z > 6.0 and absf(pos.x) < 7.0:
			continue
		var pillar := Node3D.new()
		pillar.position = pos
		add_child(pillar)
		MF.part(pillar, MF.box(0.9, 0.4, 0.9), stone, Vector3(0, 0.2, 0))
		MF.part(pillar, MF.cyl(0.32, 0.38, 3.2, 10), stone, Vector3(0, 1.9, 0))
		MF.part(pillar, MF.box(0.85, 0.3, 0.85), stone, Vector3(0, 3.6, 0))
		if i % 2 == 0:
			MF.part(pillar, MF.cyl(0.35, 0.2, 0.35, 10), MF.mat(Color(0.25, 0.2, 0.18), 0.0, 0.7, 0.6), Vector3(0, 3.9, 0))
			var fire := MF.particles(pillar, Color(1.0, 0.5, 0.15, 0.9), 26, 0.8, Vector3(0, 1.4, 0), 0.25, 0.32, Vector3(0, 0.6, 0), 0.18)
			fire.position = Vector3(0, 4.1, 0)
			var l := MF.glow_light(pillar, Color(1.0, 0.55, 0.25), 1.6, 7.0, Vector3(0, 4.4, 0))
			braziers.append(l)
		else:
			var c := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.22
			sm.height = 0.7
			sm.radial_segments = 6
			sm.rings = 2
			c.mesh = sm
			c.material_override = MF.crystal(Color(0.5, 0.55, 1.0))
			c.position = Vector3(0, 4.3, 0)
			c.name = "Spin"
			pillar.add_child(c)


func _build_backdrop() -> void:
	var sea := MeshInstance3D.new()
	var sea_mesh := PlaneMesh.new()
	sea_mesh.size = Vector2(170, 170)
	sea.mesh = sea_mesh
	cloud_mat = ShaderMaterial.new()
	var csh := Shader.new()
	csh.code = CLOUD_SHADER
	cloud_mat.shader = csh
	sea.material_override = cloud_mat
	sea.position = Vector3(0, -7.0, 0)
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)
	# 競技場下方的浮島岩體
	var under := MF.mat(Color(0.2, 0.17, 0.23), 0.0, 1.0)
	MF.part(self, MF.cyl(12.3, 7.0, 3.4, 28), under, Vector3(0, -2.3, 0))
	MF.part(self, MF.cyl(7.0, 1.0, 5.0, 18), under, Vector3(0, -6.4, 0))
	var rock := MF.mat(Color(0.12, 0.1, 0.15), 0.0, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 26:
		var a := TAU * i / 26.0 + rng.randf_range(-0.1, 0.1)
		var d := rng.randf_range(32, 46)
		var h := rng.randf_range(6, 18)
		var m := MeshInstance3D.new()
		m.mesh = MF.cyl(0.0, rng.randf_range(4, 9), h, 6)
		m.material_override = rock
		m.position = Vector3(cos(a) * d, h * 0.5 - 2.0, sin(a) * d)
		m.rotation.y = rng.randf() * TAU
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
	for i in 7:
		var a := TAU * i / 7.0 + 0.4
		var d := rng.randf_range(18, 26)
		var island := Node3D.new()
		island.position = Vector3(cos(a) * d, rng.randf_range(5, 10), sin(a) * d)
		island.name = "Island%d" % i
		add_child(island)
		MF.part(island, MF.cyl(rng.randf_range(1.2, 2.2), 0.1, rng.randf_range(1.8, 3.0), 7), rock, Vector3(0, -1.0, 0))
		MF.part(island, MF.cyl(rng.randf_range(1.3, 2.3), rng.randf_range(1.3, 2.3), 0.35, 7), MF.mat(Color(0.2, 0.3, 0.18), 0.0, 1.0), Vector3(0, 0.1, 0))
		if i % 2 == 0:
			var c := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.3
			sm.height = 1.0
			sm.radial_segments = 6
			sm.rings = 2
			c.mesh = sm
			c.material_override = MF.crystal(Color(0.4, 0.8, 1.0) if i % 4 == 0 else Color(1.0, 0.5, 0.7))
			c.position = Vector3(0, 0.9, 0)
			island.add_child(c)
	# 星空與漂浮微光
	var motes := MF.particles(self, Color(0.8, 0.75, 1.0, 0.5), 80, 6.0, Vector3(0, 0.3, 0), 1.0, 0.1, Vector3.ZERO, 12.0)
	motes.position = Vector3(0, 2.5, 0)
	motes.visibility_aabb = AABB(Vector3(-20, -5, -20), Vector3(40, 20, 40))


# ---------------------------------------------------------------- 區域

## 依人數排列區域：本機玩家在下方（+Z，靠近鏡頭），其他人依座位順序逆時針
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
		var row_r := 3.3 if n == 2 else (4.3 if n == 3 else 4.7)
		var hero_r := (6.0 if k == 0 else 6.8) if n == 2 else (7.6 if n == 3 else 7.9)
		var dais := 0.35 if k == 0 else (0.95 if n == 2 else 0.65)     # 高台：讓英雄不被前排召喚物擋住
		var gap := 1.75 if n == 2 else (1.6 if n == 3 else 1.5)
		var stagger := 0.0 if k == 0 or n == 2 or absf(outward.x) < 0.3 else 0.62   # 側邊玩家交錯排列，避免前後遮擋
		var slots := []
		for i in 5:
			var off := (i - 2) * gap
			slots.append(outward * (row_r + (stagger if i % 2 == 1 else -stagger * 0.4)) + right * off)
		var devs := []
		for i in 4:
			var side := -1.0 if i % 2 == 0 else 1.0
			var lvl := float(i / 2)
			var dx := (2.2 if n == 2 else 1.9) + lvl * 0.35
			devs.append(outward * (hero_r - 0.3 - lvl * 0.95) + right * side * dx)
		var z := {
			"seat": seat, "angle": ang, "outward": outward, "forward": forward, "right": right,
			"hero_pos": outward * hero_r + Vector3(0, dais, 0), "slots": slots, "device_slots": devs,
			"color": SEAT_COLORS[seat % SEAT_COLORS.size()],
			"target": {}, "current": {}, "emitters": {},
		}
		for key in TERRAIN_KEYS:
			z["target"][key] = 0.0
			z["current"][key] = 0.0
		_build_zone_emitters(z)
		_build_dais(outward * hero_r, dais, z["color"])
		var tp := TerrainProps.new()
		add_child(tp)
		tp.setup(z, n)
		z["props"] = tp
		zones.append(z)
	_push_floor_uniforms()


func _build_dais(pos: Vector3, h: float, color: Color) -> void:
	var stone := MF.mat(Color(0.34, 0.31, 0.38), 0.0, 0.9)
	var dark := MF.mat(Color(0.23, 0.21, 0.27), 0.0, 0.95)
	var n := Node3D.new()
	n.position = pos
	add_child(n)
	if h > 0.5:
		MF.part(n, MF.cyl(1.5, 1.62, h * 0.5, 8), dark, Vector3(0, h * 0.25, 0), Vector3(0, 22.5, 0))
	MF.part(n, MF.cyl(1.22, 1.32, h, 8), stone, Vector3(0, h * 0.5, 0), Vector3(0, 22.5, 0))
	MF.part(n, MF.cyl(1.24, 1.24, 0.05, 8), MF.mat(color.darkened(0.25), 0.5), Vector3(0, h - 0.06, 0), Vector3(0, 22.5, 0))


func zone_of(seat: int) -> Dictionary:
	for z in zones:
		if z["seat"] == seat:
			return z
	return {}


func slot_position(seat: int, index: int, count: int) -> Vector3:
	var z := zone_of(seat)
	if z.is_empty():
		return Vector3.ZERO
	var slots: Array = z["slots"]
	# 置中排列
	var start := 2 - (count - 1) / 2.0
	var f := clampf(start + index, 0, 4)
	var lo := int(floor(f))
	var hi := mini(lo + 1, 4)
	return (slots[lo] as Vector3).lerp(slots[hi], f - lo)


func _build_zone_emitters(z: Dictionary) -> void:
	var center: Vector3 = (z["hero_pos"] as Vector3).lerp(z["slots"][2], 0.45)
	center.y = 0.0
	var spec := {
		"fire": [Color(1.0, 0.45, 0.12, 0.9), Vector3(0, 1.5, 0), 0.14, Vector3(0, 0.5, 0), 3.5],
		"water": [Color(0.55, 0.8, 1.0, 0.35), Vector3(0, 0.25, 0), 0.6, Vector3.ZERO, 3.5],
		"wood": [Color(0.5, 1.0, 0.35, 0.7), Vector3(0.3, 0.4, 0), 0.12, Vector3(0, -0.1, 0), 3.5],
		"wind": [Color(0.8, 1.0, 0.95, 0.5), Vector3(2.0, 0.3, 0), 0.1, Vector3.ZERO, 3.5],
		"earth": [Color(0.75, 0.6, 0.4, 0.5), Vector3(0, 0.3, 0), 0.25, Vector3(0, -0.3, 0), 3.5],
		"plague": [Color(0.4, 0.85, 0.15, 0.32), Vector3(0, 0.25, 0), 1.2, Vector3(0, 0.05, 0), 3.0],
		"holy": [Color(1.0, 0.9, 0.55, 0.8), Vector3(0, 0.6, 0), 0.1, Vector3.ZERO, 3.5],
		"dark": [Color(0.65, 0.25, 1.0, 0.6), Vector3(0, 0.5, 0), 0.18, Vector3.ZERO, 3.5],
		"arcane": [Color(0.45, 0.6, 1.0, 0.7), Vector3(0, 0.8, 0), 0.08, Vector3.ZERO, 3.5],
	}
	for key in spec:
		var s: Array = spec[key]
		var amount := 70 if key == "plague" else 40
		var p := MF.particles(self, s[0], amount, 2.2, s[1], 0.6, s[2], s[3], s[4])
		p.position = center + Vector3(0, 0.3, 0)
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
	if changed:
		_push_floor_uniforms()
	if center_mat != null:
		center_mat.set_shader_parameter("spin", t * 0.15)
	if direction_arrows != null:
		direction_arrows.rotation.y -= delta * 0.35 * direction
		var target_scale := -1.0 if direction == -1 else 1.0
		direction_arrows.scale.x = move_toward(direction_arrows.scale.x, target_scale, delta * 3.0)
	var crystal := get_node_or_null("Crystal")
	if crystal != null:
		crystal.rotation.y += delta * 0.6
		crystal.position.y = 1.4 + sin(t * 1.3) * 0.15
	for l in braziers:
		(l as OmniLight3D).light_energy = 1.4 + sin(t * 9.0 + l.get_instance_id() % 7) * 0.15 + randf() * 0.12
	for c in get_children():
		if c.name.begins_with("Island"):
			c.position.y += sin(t * 0.5 + c.get_index()) * delta * 0.15
	if env != null:
		var pg := clampf(plague_total / 12.0, 0.0, 1.0)
		env.fog_light_color = Color(0.32, 0.25, 0.42).lerp(Color(0.22, 0.38, 0.14), pg)
		env.fog_density = lerpf(0.008, 0.02, pg)
		cloud_mat.set_shader_parameter("tint", Color(0.34, 0.24, 0.5).lerp(Color(0.24, 0.42, 0.16), pg))


func _push_floor_uniforms() -> void:
	var za := PackedVector4Array()
	var zb := PackedVector4Array()
	var zc := PackedVector4Array()
	var zcol := PackedVector4Array()
	var zang := PackedFloat32Array()
	for i in 4:
		if i < zones.size():
			var c: Dictionary = zones[i]["current"]
			za.append(Vector4(c["fire"], c["water"], c["wood"], c["wind"]))
			zb.append(Vector4(c["earth"], c["plague"], c["holy"], c["dark"]))
			zc.append(Vector4(c["arcane"], c["active"], c["dead"], 0.0))
			var col: Color = zones[i]["color"]
			zcol.append(Vector4(col.r, col.g, col.b, 1.0))
			zang.append(float(zones[i]["angle"]))
		else:
			za.append(Vector4.ZERO)
			zb.append(Vector4.ZERO)
			zc.append(Vector4.ZERO)
			zcol.append(Vector4.ZERO)
			zang.append(0.0)
	floor_mat.set_shader_parameter("zone_a", za)
	floor_mat.set_shader_parameter("zone_b", zb)
	floor_mat.set_shader_parameter("zone_c", zc)
	floor_mat.set_shader_parameter("zone_color", zcol)
	floor_mat.set_shader_parameter("zone_angle", zang)
	floor_mat.set_shader_parameter("zone_count", zones.size())
	floor_mat.set_shader_parameter("plague_global", clampf(plague_total / 10.0, 0.0, 1.0))

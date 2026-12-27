extends RefCounted
## 3D 特效庫。白紙上不能靠「發光疊加」，所以全部用有墨線的實體：
## 魔力凝成的彗星、新月、巨劍、藤蔓（scripts/modelkit/effects.py），加上一滴滴會被紙吃掉的顏料粒子。
## pal 是 Ink.PALETTES 的顏色組；speed 為動畫倍率，所有等待都會除以 speed。

const Ink := preload("res://scripts/battle/ink.gd")
const ModelLib := preload("res://scripts/battle/model_lib.gd")
const UiTheme := preload("res://scripts/ui/ui_theme.gd")
const PIGMENT := preload("res://shaders/pigment.gdshader")
const RUNE := preload("res://shaders/rune.gdshader")
const WARD := preload("res://shaders/ward.gdshader")

enum { BLOB, STAR, STREAK, LEAF, DROP, PUFF, FEATHER }
const SHAPES := {"fire": BLOB, "water": DROP, "wood": LEAF, "wind": STREAK, "earth": PUFF, "holy": STAR, "arcane": STAR,
	"warlock": BLOB, "epic": STAR, "plague": PUFF, "blood": DROP, "ink": BLOB, "paper": BLOB}

static var _pig := {}
static var _curve: CurveTexture
static var _ramp: GradientTexture1D

var root: Node3D
var speed := 1.0
var shake_request := 0.0
var on_impact := Callable()          # func(pos, 強度)：讓場地的結界與學生有反應


func _init(world_root: Node3D) -> void:
	root = world_root


func wait(t: float) -> void:
	if t <= 0.0:
		return
	await root.get_tree().create_timer(t / speed, false).timeout


func tween() -> Tween:
	return root.create_tween()


func free_later(n: Node, t: float) -> void:
	var id := n.get_instance_id()                     # 只記編號：場景先收掉時，節點可能已經不在了
	root.get_tree().create_timer(t / speed + 0.1, false).timeout.connect(func():
		var x = instance_from_id(id)
		if x != null:
			x.queue_free())


func shake(amount: float) -> void:
	shake_request = maxf(shake_request, amount)


# ---------------------------------------------------------------- 粒子

static func pigment(pal: String, shape: int, opacity := 1.0) -> ShaderMaterial:
	var key := "%s|%d|%.2f" % [pal, shape, opacity]
	if not _pig.has(key):
		var m := ShaderMaterial.new()
		m.shader = PIGMENT
		Ink.tones(m, pal)
		m.set_shader_parameter("shape", shape)
		m.set_shader_parameter("opacity", opacity)
		_pig[key] = m
	return _pig[key]


static func _process_mat(vel: float, gravity: Vector3, spread: float, dir: Vector3, radius: float, damping: float, shape: int) -> ParticleProcessMaterial:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = maxf(radius, 0.01)
	pm.direction = dir
	pm.spread = spread
	pm.initial_velocity_min = vel * 0.45
	pm.initial_velocity_max = vel
	pm.gravity = gravity
	pm.damping_min = damping
	pm.damping_max = damping * 2.0
	pm.scale_min = 0.45
	pm.scale_max = 1.25
	pm.angle_min = -40.0
	pm.angle_max = 40.0
	pm.angular_velocity_min = -90.0
	pm.angular_velocity_max = 90.0
	if shape == STREAK or shape == DROP:
		pm.particle_flag_align_y = true
	if _curve == null:
		var c := Curve.new()
		c.add_point(Vector2(0, 0.35))
		c.add_point(Vector2(0.15, 1.0))
		c.add_point(Vector2(1, 0.45))
		_curve = CurveTexture.new()
		_curve.curve = c
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.add_point(0.85, Color(1, 1, 1, 1))
		g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0))
		_ramp = GradientTexture1D.new()
		_ramp.gradient = g
	pm.scale_curve = _curve
	pm.color_ramp = _ramp
	return pm


static func _emitter(pal: String, shape: int, size: float, opacity := 1.0) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size * (2.6 if shape == STREAK else (1.5 if shape in [DROP, LEAF, FEATHER] else 1.0)))
	q.material = pigment(pal, shape, opacity)
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## 持續飄散的粒子（環境、火焰、投射物尾跡）
static func ambient(parent: Node3D, pal: String, amount: int, life: float, vel: Vector3, size: float, gravity := Vector3.ZERO, radius := 0.4, shape := -1, opacity := 1.0) -> GPUParticles3D:
	var sh: int = SHAPES.get(pal, BLOB) if shape < 0 else shape
	var p := _emitter(pal, sh, size, opacity)
	p.amount = amount
	p.lifetime = life
	p.process_material = _process_mat(vel.length(), gravity, 25.0, vel.normalized() if vel.length() > 0.01 else Vector3.UP, radius, 0.0, sh)
	parent.add_child(p)
	return p


func burst(pos: Vector3, pal: String, amount := 24, vel := 4.0, size := 0.26, life := 0.8, gravity := Vector3(0, -5, 0),
		spread := 180.0, dir := Vector3.UP, radius := 0.15, shape := -1) -> GPUParticles3D:
	var sh: int = SHAPES.get(pal, BLOB) if shape < 0 else shape
	var p := _emitter(pal, sh, size)
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = maxi(amount, 1)
	p.lifetime = life
	p.local_coords = false
	p.speed_scale = speed
	p.process_material = _process_mat(vel, gravity, spread, dir, radius, 1.2, sh)
	p.visibility_aabb = AABB(Vector3(-8, -4, -8), Vector3(16, 14, 16))
	root.add_child(p)
	p.global_position = pos
	p.emitting = true
	free_later(p, life + 0.4)
	return p


func flash_light(pos: Vector3, pal: String, energy := 5.0, rng := 5.0, dur := 0.45) -> void:
	var l := OmniLight3D.new()
	l.light_color = Ink.PALETTES[pal][2]
	l.light_energy = energy
	l.omni_range = rng
	l.shadow_enabled = false
	root.add_child(l)
	l.global_position = pos
	var tw := tween()
	tw.tween_property(l, "light_energy", 0.0, dur / speed).set_ease(Tween.EASE_OUT)
	tw.tween_callback(l.queue_free)


# ---------------------------------------------------------------- 魔力實體

## 生成一個 fx_ 模型。回傳 {root, mats}
func thing(id: String, pal: String, pos: Vector3, scl := 1.0, form := 1.0) -> Dictionary:
	var d := ModelLib.make(id, pal, 2.0)
	var n: Node3D = d["root"]
	root.add_child(n)
	n.global_position = pos
	n.scale = Vector3.ONE * scl
	if d["mesh"] != null:
		(d["mesh"] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ModelLib.set_param(d["mats"], "form", form)
	return d


func _form(d: Dictionary, from: float, to: float, dur: float, tw: Tween) -> MethodTweener:
	var mats: Array = d["mats"]
	return tw.tween_method(func(v: float): ModelLib.set_param(mats, "form", v), from, to, dur / speed)


static func _aim(n: Node3D, dir: Vector3) -> void:
	if dir.length() < 0.001:
		return
	var up := Vector3.UP if absf(dir.normalized().dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	n.look_at(n.global_position + dir, up)


func _decal(pos: Vector3, pal: String, radius: float, style: int, y := 0.04) -> Dictionary:
	var mi := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(2, 2)
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = RUNE
	Ink.tones(m, pal)
	m.set_shader_parameter("style", style)
	m.set_shader_parameter("draw", 0.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.global_position = Vector3(pos.x, maxf(pos.y, 0.0) + y, pos.z)
	mi.scale = Vector3(radius, 1, radius)
	return {"node": mi, "mat": m}


## 貼地的衝擊環
func shockwave(pos: Vector3, pal: String, radius := 2.0, dur := 0.5) -> void:
	var d := _decal(pos, pal, radius, 1, 0.06)
	var m: ShaderMaterial = d["mat"]
	var tw := tween().set_parallel(true)
	tw.tween_method(func(v: float): m.set_shader_parameter("draw", v), 0.1, 1.0, dur / speed).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_method(func(v: float): m.set_shader_parameter("erase", v), 0.0, 1.0, dur * 0.5 / speed).set_delay(dur * 0.5 / speed)
	tw.chain().tween_callback(d["node"].queue_free)


## 留在石磚上的墨漬
func stain(pos: Vector3, pal: String, radius := 1.0, dur := 2.4) -> void:
	var d := _decal(Vector3(pos.x, 0.0, pos.z), pal, radius, 2, 0.035)
	(d["node"] as Node3D).rotation.y = randf() * TAU
	var m: ShaderMaterial = d["mat"]
	var tw := tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("draw", v), 0.2, 1.0, 0.18 / speed).set_ease(Tween.EASE_OUT)
	tw.tween_interval(dur * 0.4 / speed)
	tw.tween_method(func(v: float): m.set_shader_parameter("erase", v), 0.0, 1.0, dur * 0.6 / speed)
	tw.tween_callback(d["node"].queue_free)


func explosion(pos: Vector3, pal: String, scale := 1.0) -> void:
	var d := thing("fx_burst", pal, pos - Vector3(0, 0.25 * scale, 0), 0.35 * scale)
	var n: Node3D = d["root"]
	n.rotation.y = randf() * TAU
	var tw := tween().set_parallel(true)
	tw.tween_property(n, "scale", Vector3.ONE * 1.25 * scale, 0.26 / speed).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_form(d, 1.0, 0.0, 0.34, tw).set_delay(0.16 / speed)
	tw.chain().tween_callback(n.queue_free)
	burst(pos, pal, int(22 * scale), 5.5 * scale, 0.30 * scale, 0.75, Vector3(0, -6, 0))
	burst(pos, "ink", int(8 * scale), 4.0 * scale, 0.16 * scale, 0.7, Vector3(0, -8, 0), 180.0, Vector3.UP, 0.1, BLOB)
	flash_light(pos + Vector3(0, 0.5, 0), pal, 5.0 * scale, 5.0 * scale, 0.4)
	shockwave(Vector3(pos.x, 0.02, pos.z), pal, 2.0 * scale)
	stain(pos, "ink" if pal in ["fire", "warlock", "ink"] else pal, 0.75 * scale)
	shake(0.12 * scale)
	if on_impact.is_valid():
		on_impact.call(pos, scale)


# ---------------------------------------------------------------- 投射物

## 從 from 飛到 to；await 直到抵達。size 為半徑
func projectile(from: Vector3, to: Vector3, pal: String, size := 0.24, dur := 0.45, arc := 0.8, id := "fx_comet") -> void:
	var d := thing(id, pal, from, size * 0.3)
	var n: Node3D = d["root"]
	var tr := ambient(n, pal, 18, 0.45, Vector3(0, 0, 1.2), size * 1.3, Vector3.ZERO, size * 0.5)
	tr.local_coords = false
	tr.speed_scale = speed
	tr.top_level = false
	var tw := tween().set_parallel(true)
	tw.tween_property(n, "scale", Vector3.ONE * size, minf(0.12, dur * 0.3) / speed)
	tw.tween_method(func(t: float):
		if is_instance_valid(n):
			var p := from.lerp(to, t) + Vector3(0, sin(t * PI) * arc, 0)
			var t2 := minf(t + 0.04, 1.0) if t < 0.98 else t - 0.04
			var q := from.lerp(to, t2) + Vector3(0, sin(t2 * PI) * arc, 0)
			n.global_position = p
			_aim(n, (q - p) if t < 0.98 else (p - q)), 0.0, 1.0, dur / speed).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tw.finished
	if is_instance_valid(n):
		(d["mesh"] as MeshInstance3D).visible = false
		tr.emitting = false
		free_later(n, 0.5)


## 多發投射物（奧術飛彈等），每發間隔 gap；await 直到最後一發抵達
## 一張牌背朝上的牌打著轉飛過去
func card_fly(from: Vector3, to: Vector3, pal: String, dur := 0.55) -> void:
	var s := Sprite3D.new()
	s.texture = preload("res://assets/textures/card_back.webp")
	s.pixel_size = 0.95 / s.texture.get_height()
	s.double_sided = true
	s.shaded = false
	s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	s.render_priority = 5
	root.add_child(s)
	s.global_position = from
	burst(from, "paper", 8, 2.0, 0.14, 0.5, Vector3(0, -3, 0))
	var mid := (from + to) * 0.5 + Vector3(0, 1.8, 0)
	var tw := tween()
	tw.tween_method(func(v: float):
		if is_instance_valid(s):
			s.global_position = from.lerp(mid, v).lerp(mid.lerp(to, v), v)
			s.rotation.z = v * TAU
			s.scale = Vector3.ONE * lerpf(1.0, 0.55, v), 0.0, 1.0, dur / speed).set_trans(Tween.TRANS_SINE)
	await wait(dur)
	if is_instance_valid(s):
		s.queue_free()
	burst(to, pal, 14, 2.4, 0.18, 0.6)


func volley(from: Vector3, targets: Array, pal: String, gap := 0.12, size := 0.2, dur := 0.4, id := "fx_dart") -> void:
	for i in targets.size():
		var to: Vector3 = targets[i]
		var offset := Vector3(randf_range(-0.7, 0.7), randf_range(0.2, 0.9), randf_range(-0.3, 0.3))
		if i == targets.size() - 1:
			await projectile(from + offset, to, pal, size, dur, randf_range(0.4, 1.4), id)
		else:
			projectile(from + offset, to, pal, size, dur, randf_range(0.4, 1.4), id)
			await wait(gap)


## 奧術波動：貼地橫掃的新月
func crescent(from: Vector3, to: Vector3, pal: String, width := 1.6, dur := 0.32) -> void:
	var a := Vector3(from.x, maxf(from.y, 0.6), from.z)
	var d := thing("fx_crescent", pal, a, width * 0.3)
	var n: Node3D = d["root"]
	_aim(n, Vector3(to.x - a.x, (to.y - a.y) * 0.9, to.z - a.z))
	n.rotate_object_local(Vector3(0, 0, 1), deg_to_rad(randf_range(-22, 22)))
	var over := (to - a).normalized() * 1.2
	var tw := tween().set_parallel(true)
	tw.tween_property(n, "scale", Vector3.ONE * width, dur * 0.7 / speed).set_ease(Tween.EASE_OUT)
	tw.tween_property(n, "global_position", to + over * 0.2, dur / speed).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_property(n, "global_position", to + over, 0.2 / speed)
	_form(d, 1.0, 0.0, 0.2, tw)
	tw.chain().tween_callback(n.queue_free)
	await wait(dur)


# ---------------------------------------------------------------- 範圍與地面特效

func magic_circle(pos: Vector3, pal: String, radius := 1.2, dur := 1.0) -> void:
	var d := _decal(pos, pal, radius, 0, 0.055)
	var m: ShaderMaterial = d["mat"]
	var tw := tween().set_parallel(true)
	tw.tween_method(func(v: float): m.set_shader_parameter("draw", v), 0.0, 1.0, dur * 0.35 / speed).set_ease(Tween.EASE_IN_OUT)
	tw.tween_method(func(v: float): m.set_shader_parameter("spin", v), 0.0, 1.6, dur * 1.35 / speed)
	tw.tween_method(func(v: float): m.set_shader_parameter("erase", v), 0.0, 1.0, dur * 0.4 / speed).set_delay(dur * 0.95 / speed)
	tw.chain().tween_callback(d["node"].queue_free)


func pillar(pos: Vector3, pal: String, radius := 0.7, dur := 1.0, height := 12.0) -> void:
	var d := thing("fx_pillar", pal, pos + Vector3(0, height * 0.6, 0))
	var n: Node3D = d["root"]
	var sy := height / 8.0
	n.scale = Vector3(radius * 0.4, sy, radius * 0.4)
	var tw := tween().set_parallel(true)
	tw.tween_property(n, "global_position", pos, 0.16 / speed).set_ease(Tween.EASE_IN)
	tw.tween_property(n, "scale", Vector3(radius, sy, radius), dur * 0.3 / speed).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_property(n, "rotation:y", TAU * 0.8, dur / speed)
	tw.tween_property(n, "scale", Vector3(0.02, sy, 0.02), dur * 0.35 / speed).set_delay(dur * 0.65 / speed).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(n.queue_free)
	burst(pos + Vector3(0, 0.3, 0), pal, 22, 3.2, 0.22, 1.1, Vector3(0, 2.0, 0), 45.0, Vector3.UP, radius)
	flash_light(pos + Vector3(0, 2, 0), pal, 4.0, 6.0, dur)
	shockwave(Vector3(pos.x, pos.y, pos.z), pal, radius * 2.4, 0.5)


## 審判之劍從天而降；await 到插入的瞬間
func sword_fall(pos: Vector3, pal := "holy", scale := 1.2) -> void:
	var d := thing("fx_sword", pal, pos + Vector3(0, 7.0, 0), scale)
	var n: Node3D = d["root"]
	n.rotation = Vector3(0, randf_range(-0.6, 0.6), deg_to_rad(10))
	var tw := tween()
	tw.tween_interval(0.22 / speed)
	tw.tween_property(n, "global_position", pos, 0.16 / speed).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_interval(0.45 / speed)
	_form(d, 1.0, 0.0, 0.4, tw)
	tw.tween_callback(n.queue_free)
	await wait(0.38)


## 影之手破土而出、握緊、縮回；await 到握緊
func shadow_hand(pos: Vector3, pal := "warlock", scale := 1.0) -> void:
	var g := Vector3(pos.x, 0, pos.z)
	stain(g, "ink", 0.9 * scale, 2.0)
	var d := thing("fx_hand", pal, g + Vector3(0, -1.6 * scale, 0), scale)
	var n: Node3D = d["root"]
	n.rotation.y = randf() * TAU
	var tw := tween()
	tw.tween_property(n, "global_position", g, 0.24 / speed).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_property(n, "scale", Vector3(scale * 0.7, scale * 1.05, scale * 0.7), 0.12 / speed)
	tw.tween_interval(0.15 / speed)
	tw.tween_property(n, "global_position", g + Vector3(0, -1.7 * scale, 0), 0.35 / speed).set_ease(Tween.EASE_IN)
	tw.tween_callback(n.queue_free)
	await wait(0.34)


## 藤蔓繞著目標長上來
func vine(pos: Vector3, pal := "wood", height := 2.0, dur := 1.0) -> void:
	var d := thing("fx_vine", pal, Vector3(pos.x, maxf(pos.y, 0.0), pos.z), 1.0, 0.0)
	var n: Node3D = d["root"]
	n.scale = Vector3(1.05, height / 2.0, 1.05)
	var tw := tween().set_parallel(true)
	_form(d, 0.05, 1.0, dur * 0.5, tw)
	tw.tween_property(n, "rotation:y", PI, dur * 1.3 / speed)
	_form(d, 1.0, 0.0, dur * 0.35, tw).set_delay(dur * 0.95 / speed)
	tw.chain().tween_callback(n.queue_free)
	burst(pos + Vector3(0, 0.4, 0), pal, 14, 1.4, 0.18, 1.2, Vector3(0, 0.8, 0), 60.0, Vector3.UP, 0.5)


## 道具憑空出現、停一下、再化成墨點散掉（蛋糕、床、門、大眼睛……）。drop > 0 時從天上落下來
func apparition(id: String, pal: String, pos: Vector3, scale := 1.4, dur := 1.2, yaw := PI, drop := 0.0, sway := 0.10) -> void:
	var d := thing(id, pal, pos + Vector3(0, drop, 0), scale, 0.0)
	var n: Node3D = d["root"]
	n.rotation.y = yaw - sway
	n.scale = Vector3.ONE * scale * 0.55
	var tw := tween().set_parallel(true)
	_form(d, 0.1, 1.0, 0.22, tw)
	tw.tween_property(n, "scale", Vector3.ONE * scale, 0.30 / speed).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	if drop > 0.0:
		tw.tween_property(n, "global_position", pos, 0.34 / speed).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BOUNCE)
	tw.tween_property(n, "rotation:y", yaw + sway, dur / speed).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	_form(d, 1.0, 0.0, 0.32, tw).set_delay(maxf(dur - 0.32, 0.3) / speed)
	tw.chain().tween_callback(n.queue_free)
	burst(pos + Vector3(0, 0.5 * scale, 0), pal, 12, 2.0, 0.17, 0.7, Vector3(0, 0.6, 0), 180.0, Vector3.UP, 0.4 * scale)


## 幾張牌在兩點之間灑開（詐術）
func card_shower(pos: Vector3, pal := "trickster", count := 5, height := 2.0) -> void:
	for i in count:
		var d := thing("pl_card" if i % 2 == 0 else "pl_cardr", pal, pos + Vector3(0, 0.3, 0), 0.55)
		var n: Node3D = d["root"]
		var a := TAU * i / count + randf() * 0.5
		var out := pos + Vector3(cos(a) * 1.2, height * randf_range(0.7, 1.0), sin(a) * 1.2)
		n.rotation = Vector3(randf_range(-0.4, 0.4), randf() * TAU, randf_range(-0.6, 0.6))
		var tw := tween().set_parallel(true)
		tw.tween_property(n, "global_position", out, 0.32 / speed).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tw.tween_property(n, "rotation", n.rotation + Vector3(randf_range(-2, 2), 5.0, randf_range(-2, 2)), 0.95 / speed)
		tw.tween_property(n, "global_position", out + Vector3(cos(a) * 0.5, -height * 0.8, sin(a) * 0.5), 0.6 / speed).set_delay(0.34 / speed).set_ease(Tween.EASE_IN)
		_form(d, 1.0, 0.0, 0.25, tw).set_delay(0.72 / speed)
		tw.chain().tween_callback(n.queue_free)


func wings(pos: Vector3, pal := "holy", yaw := 0.0, scale := 1.0, dur := 1.0) -> void:
	var d := thing("fx_wings", pal, pos, scale, 0.0)
	var n: Node3D = d["root"]
	n.rotation.y = yaw
	n.scale = Vector3(scale * 0.35, scale, scale)
	var tw := tween().set_parallel(true)
	_form(d, 0.2, 1.0, dur * 0.3, tw)
	tw.tween_property(n, "scale", Vector3.ONE * scale, dur * 0.4 / speed).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_form(d, 1.0, 0.0, dur * 0.4, tw).set_delay(dur * 0.8 / speed)
	tw.chain().tween_callback(n.queue_free)
	burst(pos + Vector3(0, 1.4, 0), pal, 12, 1.4, 0.22, 1.4, Vector3(0, -0.8, 0), 180.0, Vector3.UP, 0.8, FEATHER)


func bubble(pos: Vector3, pal: String, radius := 1.0, dur := 0.9) -> void:
	var mi := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 1.0
	sp.height = 2.0
	sp.radial_segments = 32
	sp.rings = 16
	mi.mesh = sp
	var m := ShaderMaterial.new()
	m.shader = WARD
	Ink.tones(m, pal)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.global_position = pos
	mi.scale = Vector3.ONE * radius
	var tw := tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("grow", v), 0.0, 1.0, dur * 0.35 / speed).set_ease(Tween.EASE_OUT)
	tw.tween_interval(dur * 0.3 / speed)
	tw.tween_method(func(v: float): m.set_shader_parameter("alpha", v), 1.0, 0.0, dur * 0.35 / speed)
	tw.tween_callback(mi.queue_free)


func tornado(pos: Vector3, pal: String, dur := 1.1, height := 3.0) -> void:
	var d := thing("fx_tornado", pal, pos, 1.0, 0.0)
	var n: Node3D = d["root"]
	n.scale = Vector3(0.5, height / 3.0, 0.5)
	var p := ambient(n, pal, 20, 0.7, Vector3(0, 3.0, 0), 0.20, Vector3.ZERO, 0.8, STREAK)
	p.speed_scale = speed
	var q := ambient(n, "wood" if pal == "wind" else pal, 10, 0.8, Vector3(0, 2.4, 0), 0.16, Vector3.ZERO, 0.8, LEAF)
	q.speed_scale = speed
	var tw := tween().set_parallel(true)
	_form(d, 0.1, 1.0, 0.25, tw)
	tw.tween_property(n, "scale", Vector3(1, height / 3.0, 1), 0.35 / speed).set_ease(Tween.EASE_OUT)
	tw.tween_property(n, "rotation:y", -TAU * 3.0, (dur + 0.35) / speed)
	_form(d, 1.0, 0.0, 0.35, tw).set_delay(dur / speed)
	tw.chain().tween_callback(func():
		p.emitting = false
		q.emitting = false)
	free_later(n, dur + 1.1)
	await wait(dur * 0.6)


func rock_fall(pos: Vector3, count := 4, spread := 0.7) -> void:
	for i in count:
		var s := randf_range(0.45, 0.85)
		var target := pos + Vector3(randf_range(-spread, spread), s * 0.35, randf_range(-spread, spread))
		var d := thing("fx_rock", "earth", target + Vector3(randf_range(-1, 1), 7.0 + i * 0.7, randf_range(-1, 1)), s)
		var rock: Node3D = d["root"]
		(d["mesh"] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		rock.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		var tw := tween()
		tw.tween_interval(i * 0.07 / speed)
		tw.tween_property(rock, "global_position", target, 0.38 / speed).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tw.tween_callback(func():
			burst(target, "earth", 9, 2.6, 0.42, 0.8, Vector3(0, -2, 0), 75.0)
			shockwave(Vector3(target.x, 0.02, target.z), "earth", 1.1, 0.35)
			shake(0.08))
		tw.tween_interval(0.5 / speed)
		_form(d, 1.0, 0.0, 0.35, tw)
		tw.tween_callback(rock.queue_free)
	await wait(0.38 + count * 0.07)


func wave(from: Vector3, to: Vector3, pal: String, width := 3.0, dur := 0.7) -> void:
	var d := thing("fx_wave", pal, Vector3(from.x, -0.2, from.z))
	var n: Node3D = d["root"]
	_aim(n, Vector3(to.x - from.x, 0, to.z - from.z))
	n.scale = Vector3(width * 0.4, 0.25, 0.8)
	var p := ambient(n, pal, 26, 0.6, Vector3(0, 2.4, 0), 0.20, Vector3(0, -5, 0), 0.8, DROP)
	p.local_coords = false
	p.speed_scale = speed
	p.position = Vector3(0, 0.9, -0.3)
	var tw := tween().set_parallel(true)
	tw.tween_property(n, "global_position", Vector3(to.x, 0, to.z), dur / speed).set_trans(Tween.TRANS_SINE)
	tw.tween_property(n, "scale", Vector3(width * 0.5, 1.35, 1.2), dur * 0.5 / speed)
	tw.chain().tween_property(n, "scale", Vector3(width * 0.55, 0.08, 1.8), 0.32 / speed).set_ease(Tween.EASE_IN)
	_form(d, 1.0, 0.0, 0.32, tw)
	tw.chain().tween_callback(func(): p.emitting = false)
	free_later(n, dur + 0.9)
	await wait(dur)


## 毒霧、塵煙：一團團有墨邊的煙；skull 時中間浮出骷髏
func cloud(pos: Vector3, pal: String, radius := 1.4, dur := 1.2, skull := false) -> void:
	var p := _emitter(pal, PUFF, 0.72, 0.9)
	p.amount = int(9 + radius * 6)
	p.lifetime = dur
	p.one_shot = true
	p.explosiveness = 0.55
	p.speed_scale = speed
	var pm := _process_mat(0.8, Vector3(0, 0.5, 0), 65.0, Vector3.UP, radius, 0.0, PUFF)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = radius
	pm.emission_ring_inner_radius = 0.0
	pm.emission_ring_height = 0.3
	pm.angular_velocity_min = -30.0
	pm.angular_velocity_max = 30.0
	p.process_material = pm
	p.visibility_aabb = AABB(Vector3(-6, -2, -6), Vector3(12, 8, 12))
	root.add_child(p)
	p.global_position = pos + Vector3(0, 0.35, 0)
	p.emitting = true
	free_later(p, dur + 0.5)
	if skull:
		var d := thing("fx_skull", pal, pos + Vector3(0, 0.1, 0), 0.6, 0.0)
		var n: Node3D = d["root"]
		n.rotation.y = PI                       # 面向鏡頭
		var tw := tween().set_parallel(true)
		_form(d, 0.1, 1.0, dur * 0.35, tw)
		tw.tween_property(n, "scale", Vector3.ONE * 1.15, dur / speed)
		tw.tween_property(n, "global_position", pos + Vector3(0, 0.9, 0), dur / speed).set_ease(Tween.EASE_OUT)
		_form(d, 1.0, 0.0, dur * 0.4, tw).set_delay(dur * 0.6 / speed)
		tw.chain().tween_callback(n.queue_free)


## 光束：一道會抖動的折線，由粗變細
func beam(from: Vector3, to: Vector3, pal: String, width := 0.12, dur := 0.5, jag := 0.18) -> void:
	var length := from.distance_to(to)
	if length < 0.05:
		return
	var n := Node3D.new()
	root.add_child(n)
	var steps := maxi(int(length / 0.8), 2)
	var pts := [from]
	for i in range(1, steps):
		pts.append(from.lerp(to, float(i) / steps) + Vector3(randf_range(-jag, jag), randf_range(-jag, jag), randf_range(-jag, jag)))
	pts.append(to)
	var m := Ink.mana(pal)
	m.set_shader_parameter("raw_mesh", true)
	(m.next_pass as ShaderMaterial).set_shader_parameter("raw_mesh", true)
	var segs := []
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var mi := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 1.0
		c.bottom_radius = 1.0
		c.height = 1.0
		c.radial_segments = 8
		c.rings = 1
		mi.mesh = c
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
		mi.global_position = (a + b) * 0.5
		_aim(mi, b - a)
		mi.rotate_object_local(Vector3.RIGHT, PI * 0.5)
		mi.scale = Vector3(width, a.distance_to(b) * 1.06, width)
		segs.append(mi)
	var tw := tween()
	tw.tween_method(func(v: float):
		for s in segs:
			if is_instance_valid(s):
				s.scale.x = maxf(width * v, 0.002)
				s.scale.z = maxf(width * v, 0.002), 1.0, 0.0, dur / speed).set_ease(Tween.EASE_IN)
	tw.tween_callback(n.queue_free)
	burst(from, pal, 6, 1.6, 0.16, 0.4)


## 靈魂鎖鏈：一環一環從施法者伸到目標
func chain(from: Vector3, to: Vector3, pal: String, dur := 0.9) -> void:
	var n := Node3D.new()
	root.add_child(n)
	var count := clampi(int(from.distance_to(to) / 0.24), 4, 40)
	var mat := Ink.plain(Ink.PALETTES[pal][2], 1, 1.6)
	var t := TorusMesh.new()
	t.inner_radius = 0.075
	t.outer_radius = 0.125
	t.rings = 12
	t.ring_segments = 6
	for i in count:
		var mi := MeshInstance3D.new()
		mi.mesh = t
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
		var k := float(i) / (count - 1)
		mi.global_position = from.lerp(to, k) - Vector3(0, sin(k * PI) * 0.35, 0)
		_aim(mi, to - from)
		mi.rotate_object_local(Vector3(0, 0, 1), PI * 0.5 * (i % 2))
		mi.scale = Vector3(0.001, 0.001, 0.001)
		var tw := tween()
		tw.tween_interval(k * 0.28 / speed)
		tw.tween_property(mi, "scale", Vector3(1, 1, 1.5), 0.06 / speed)
		tw.tween_interval((dur - 0.35) / speed)
		tw.tween_property(mi, "scale", Vector3(0.001, 0.001, 0.001), 0.15 / speed)
	free_later(n, dur + 0.6)
	await wait(0.34)


## 從 from 吸取靈魂到 to
func soul_stream(from: Vector3, to: Vector3, pal: String, count := 6, dur := 0.7, size := 0.15) -> void:
	for i in count:
		var f := from + Vector3(randf_range(-0.3, 0.3), randf_range(0, 0.6), randf_range(-0.3, 0.3))
		if i == count - 1:
			await projectile(f, to, pal, size, dur, randf_range(0.5, 1.5))
		else:
			projectile(f, to, pal, size, dur, randf_range(0.5, 1.5))
			await wait(0.06)


## 三枚碎晶繞著目標旋上去
func spiral(pos: Vector3, pal: String, height := 2.2, dur := 1.0, radius := 0.7) -> void:
	var n := Node3D.new()
	root.add_child(n)
	n.global_position = pos
	var trails := []
	for i in 3:
		var d := ModelLib.make("fx_shard", pal, 1.6)
		var s: Node3D = d["root"]
		n.add_child(s)
		var a := TAU * i / 3.0
		s.position = Vector3(cos(a) * radius, 0.1, sin(a) * radius)
		s.scale = Vector3.ONE * 0.34
		(d["mesh"] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var tr := ambient(s, pal, 12, 0.45, Vector3.ZERO, 0.50, Vector3.ZERO, 0.1)
		tr.local_coords = false
		tr.speed_scale = speed
		trails.append(tr)
	magic_circle(pos, pal, 1.1, dur * 0.8)
	var tw := tween().set_parallel(true)
	tw.tween_property(n, "rotation:y", TAU * 1.6, dur / speed)
	tw.tween_property(n, "position:y", pos.y + height, dur / speed).set_ease(Tween.EASE_OUT)
	tw.tween_property(n, "scale", Vector3(0.15, 0.6, 0.15), dur * 0.5 / speed).set_ease(Tween.EASE_IN).set_delay(dur * 0.5 / speed)
	tw.chain().tween_callback(func():
		for tr in trails:
			tr.emitting = false
		n.visible = false)
	free_later(n, dur + 0.6)


# ---------------------------------------------------------------- 文字

func floating_text(pos: Vector3, text: String, color: Color, size := 72, rise := 1.3, dur := 1.1) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = UiTheme.font(900)
	l.font_size = size
	l.outline_size = 16
	l.modulate = color
	l.outline_modulate = Color(0.094, 0.082, 0.137, 1.0)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = false
	l.pixel_size = 0.0075
	l.render_priority = 125              # 跳出來的傷害數字蓋過所有單位的數字
	l.outline_render_priority = 124
	root.add_child(l)
	pos = _keep_on_screen(pos, l.font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * l.pixel_size * 0.5 + 0.1)
	l.global_position = pos
	l.scale = Vector3.ONE * 0.4
	var tw := tween().set_parallel(true)
	tw.tween_property(l, "scale", Vector3.ONE, 0.15 / speed).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "global_position", pos + Vector3(0, rise, 0), dur / speed).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(l, "modulate:a", 0.0, 0.3 / speed)
	tw.parallel().tween_property(l, "outline_modulate:a", 0.0, 0.3 / speed)
	tw.chain().tween_callback(l.queue_free)


## 自己的英雄站在畫面左緣，長一點的字會被切掉：把它沿著鏡頭的水平方向推回畫面裡
func _keep_on_screen(pos: Vector3, half: float) -> Vector3:
	var cam := root.get_viewport().get_camera_3d()
	if cam == null or cam.is_position_behind(pos):
		return pos
	var x := cam.unproject_position(pos).x
	var right := cam.global_basis.x
	var per := cam.unproject_position(pos + right).x - x        # 這個深度下，一公尺等於幾個像素
	if per < 1.0:
		return pos
	var w := root.get_viewport().get_visible_rect().size.x
	var lack := maxf(half * per + 8.0 - x, 0.0) - maxf(x + half * per + 8.0 - w, 0.0)
	return pos + right * lack / per

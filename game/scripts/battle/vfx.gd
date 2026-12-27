extends RefCounted
## 3D 特效庫。白紙上不能靠「發光疊加」，所以全部用有墨線的實體：
## 魔力凝成的彗星、新月、巨劍、藤蔓（scripts/modelkit/effects.py），加上一滴滴會被紙吃掉的顏料粒子。
## pal 是 Ink.PALETTES 的顏色組；speed 為動畫倍率，所有等待都會除以 speed。

const Ink := preload("res://scripts/battle/ink.gd")
const ModelLib := preload("res://scripts/battle/model_lib.gd")
const UiTheme := preload("res://scripts/ui/ui_theme.gd")
const Space := preload("res://scripts/battle/space.gd")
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
var bodies := Callable()             # func() -> Array：場上所有會擋路的東西（見 space.gd），特效才不會穿過去
var arena_r := 9.0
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
	n.set_meta("fx", id)
	n.set_meta("mesh", d["mesh"])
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


func _solids() -> Array:
	return bodies.call() if bodies.is_valid() else []


## 誰站在這裡；特效的大小照著身體調整。沒有人是 null
func _who(pos: Vector3):
	return Space.standing(_solids(), pos)


## 套在身體外面的橢圓：回傳一個節點，裡面半徑 1 的東西放大後剛好繞著身體（再多留 pad），但不擠到旁邊的人
func _cage(pos: Vector3, pad: float, radius: float) -> Node3D:
	var n := Node3D.new()
	root.add_child(n)
	n.global_position = pos
	var s = _who(pos)
	var wide := Vector3(radius, 1, radius)
	var yaw := 0.0
	if s != null:
		var w := Space.wrap(s, "ring")
		n.global_position = Vector3(w["mid"].x, pos.y, w["mid"].z)
		yaw = w["yaw"]
		wide = Vector3(maxf(w["semi"].x + pad, 0.55), 1, maxf(w["semi"].z + pad, 0.55))
	for o in _solids():
		if o["rows"].is_empty() or (s != null and o["who"] == s["who"]):
			continue
		var v: Vector3 = o["at"] - n.global_position
		v.y = 0.0
		var far := v.length()
		if far > 3.2 or far < 0.1:
			continue
		var free := maxf(far - Space.reach(o, pos.y, pos.y + 1.6, Space.bearing(-v)) - 0.03, 0.5)
		var dir := v.rotated(Vector3.UP, -yaw) / far
		if absf(dir.x) > 0.5:
			wide.x = minf(wide.x, free / absf(dir.x))
		if absf(dir.z) > 0.5:
			wide.z = minf(wide.z, free / absf(dir.z))
	n.rotation.y = yaw
	n.scale = wide
	return n


## 誰的身體前面、朝鏡頭那一側，放得下半徑 r 的位置
func _before(s: Dictionary, r: float) -> Vector3:
	var best: Vector3 = s["at"]
	var least := INF
	var side := 1.0 if s["at"].x < 0.0 else -1.0
	for a in [0.35, 0.0, -0.35, 0.8, -0.8, 1.2]:
		var out := Vector3(0, 0, 1).rotated(Vector3.UP, a * side)
		var p: Vector3 = s["at"] + out * (Space.reach(s, s["at"].y, s["at"].y + 2.6, Space.bearing(out)) + r)
		var cost := absf(a - 0.35) * 0.2
		for o in _solids():
			if not o["rows"].is_empty() and o["who"] != s["who"]:
				cost += maxf(o["r"] + r - Vector2(p.x - o["at"].x, p.z - o["at"].z).length(), 0.0)
		if cost < least:
			least = cost
			best = p
	return best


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
	var ground := Space.floor_at(_solids(), pos)             # 高台上的畫在台面上，不要被台子蓋住，也不要懸在台子外面
	if ground > 0.0:
		radius = minf(radius, 1.24)
	mi.global_position = Vector3(pos.x, ground + y, pos.z)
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
	var wide := Vector3.ONE * 1.25 * scale
	var skin := Space.skin(_solids(), pos, 0.8)
	if not skin.is_empty():                          # 炸在身體表面：尖刺沿著表面攤開，不往身體裡面插，也不掃到旁邊的人
		var out: Vector3 = skin["out"]
		var at: Vector3 = skin["s"]["at"]
		var tall := minf(1.1 * scale, 1.45)
		var far := minf(Space.reach(skin["s"], pos.y - tall * 0.4, pos.y + tall * 0.7, Space.bearing(out)), Vector2(pos.x - at.x, pos.z - at.z).length() + 0.5)
		n.global_position = Vector3(at.x, pos.y - 0.3 * tall, at.z) + out * (far + 0.30)
		n.rotation.y = atan2(out.x, out.z)
		wide = Vector3(minf(wide.x, 1.05), tall, 0.36)
		n.scale = wide * 0.3
	var tw := tween().set_parallel(true)
	tw.tween_property(n, "scale", wide, 0.26 / speed).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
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

## 從 from 飛到 to；await 直到抵達，回傳命中的點。size 為半徑。to 在誰身上就停在誰的表面，途中擋路的從上面飛過去
func projectile(from: Vector3, to: Vector3, pal: String, size := 0.24, dur := 0.45, arc := 0.8, id := "fx_comet") -> Vector3:
	var path := Space.route(from, to, size * 0.9, arc, _solids(), size * (1.0 if id == "fx_comet" else 1.3), size * 0.8)
	dur *= 1.0 + maxf(path["rise"] - arc, 0.0) * 0.07
	var d := thing(id, pal, path["start"], size * 0.3)
	var n: Node3D = d["root"]
	var tr := ambient(n, pal, 18, 0.45, Vector3(0, 0, 1.2), size * 1.3, Vector3.ZERO, size * 0.5)
	tr.local_coords = false
	tr.speed_scale = speed
	tr.top_level = false
	var tail: float = ModelLib.box(id).end.z
	var tw := tween()
	tw.tween_method(func(t: float):
		if is_instance_valid(n):
			var p := Space.along(path, t)
			n.global_position = p
			_aim(n, Space.along(path, minf(t + 0.03, 1.0)) - Space.along(path, minf(t + 0.03, 1.0) - 0.03))
			var big := size * minf(0.3 + t * 3.0, 1.0)
			n.scale = Vector3(big, big, minf(big, (p.distance_to(path["start"]) + 0.12) / tail)), 0.0, 1.0, dur / speed).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)      # 尾巴只拖到出手的地方，不穿回施法者身體裡
	await tw.finished
	if is_instance_valid(n):
		(d["mesh"] as MeshInstance3D).visible = false
		tr.emitting = false
		free_later(n, 0.5)
	return path["hit"]


## 一張牌背朝上的牌打著轉飛過去
func card_fly(from: Vector3, to: Vector3, pal: String, dur := 0.55) -> void:
	var path := Space.route(from, to, 0.4, 0.9, _solids())
	var s := Sprite3D.new()
	s.texture = preload("res://assets/textures/card_back.webp")
	s.pixel_size = 0.95 / s.texture.get_height()
	s.double_sided = true
	s.shaded = false
	s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	s.render_priority = 5
	root.add_child(s)
	s.global_position = path["start"]
	burst(path["start"], "paper", 8, 2.0, 0.14, 0.5, Vector3(0, -3, 0))
	var tw := tween()
	tw.tween_method(func(v: float):
		if is_instance_valid(s):
			s.global_position = Space.along(path, v)
			s.rotation.z = v * TAU
			s.scale = Vector3.ONE * lerpf(1.0, 0.55, v), 0.0, 1.0, dur / speed).set_trans(Tween.TRANS_SINE)
	await wait(dur)
	if is_instance_valid(s):
		s.queue_free()
	burst(to, pal, 14, 2.4, 0.18, 0.6)


## 多發投射物（奧術飛彈等），每發間隔 gap；await 直到最後一發抵達
func volley(from: Vector3, targets: Array, pal: String, gap := 0.12, size := 0.2, dur := 0.4, id := "fx_dart") -> void:
	for i in targets.size():
		var to: Vector3 = targets[i]
		var offset := Vector3(randf_range(-0.7, 0.7), randf_range(0.2, 0.9), randf_range(-0.3, 0.3))
		if i == targets.size() - 1:
			await projectile(from + offset, to, pal, size, dur, randf_range(0.4, 1.4), id)
		else:
			projectile(from + offset, to, pal, size, dur, randf_range(0.4, 1.4), id)
			await wait(gap)


## 奧術波動：斜斜飛出去的新月，砍在目標的表面上碎開；越靠近越窄，才不會掃到旁邊的人
func crescent(from: Vector3, to: Vector3, pal: String, width := 1.6, dur := 0.32) -> void:
	var a := Vector3(from.x, maxf(from.y, 0.6), from.z)
	width = minf(width, 1.05)
	var path := Space.route(a, to, 0.75 * width, 0.0, _solids(), 0.62 * width, 1.1 * width)
	dur *= 1.0 + maxf(path["rise"], 0.0) * 0.08
	var d := thing("fx_crescent", pal, path["start"], width * 0.3)
	var n: Node3D = d["root"]
	var roll := deg_to_rad(randf_range(62, 72)) * (1.0 if randf() < 0.5 else -1.0)
	var tw := tween()
	tw.tween_method(func(t: float):
		if is_instance_valid(n):
			n.global_position = Space.along(path, t)
			_aim(n, Space.along(path, minf(t + 0.03, 1.0)) - Space.along(path, minf(t + 0.03, 1.0) - 0.03))
			n.rotate_object_local(Vector3(0, 0, 1), roll)
			n.scale = Vector3.ONE * lerpf(width * 0.3, width, minf(t * 1.6, 1.0)), 0.0, 1.0, dur / speed).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(n, "scale", Vector3(1.1, 1.1, 0.25) * width, 0.18 / speed).set_ease(Tween.EASE_OUT)
	_form(d, 1.0, 0.0, 0.18, tw.parallel())
	tw.tween_callback(n.queue_free)
	await wait(dur)


## 貼著身體表面劃過去的一刀。at：身體表面上被砍到的點；out：表面朝外的方向；side：從哪一邊劃過來（1 或 -1）
func slash(at: Vector3, out: Vector3, pal: String, width := 1.1, dur := 0.2, side := 1.0) -> void:
	out = Vector3(out.x, 0, out.z).normalized()
	var skin := Space.skin(_solids(), at)
	if not skin.is_empty():                          # 手和武器伸出來的地方，刀要離遠一點
		var mid: Vector3 = skin["s"]["at"]
		at = Vector3(mid.x, at.y, mid.z) + out * Space.reach(skin["s"], at.y - 0.6, at.y + 0.8, Space.bearing(out))
		if at.y < 2.0 and mid.y < 0.1:
			width = minf(width, 0.85)
	var across := out.cross(Vector3.UP) * side
	var d := thing("fx_crescent", pal, at, width * 0.5)
	var n: Node3D = d["root"]
	var from := at + out * 0.28 + across * 0.40 + Vector3(0, 0.28, 0)      # 左右站著別人：刀刃直立、橫著掃過去，兩邊不要超出太多
	var to := at + out * 0.20 - across * 0.40 + Vector3(0, 0.02, 0)
	n.global_position = from
	_aim(n, to - from)
	n.rotate_object_local(Vector3(0, 0, 1), PI * 0.5 - 0.2 * side)      # 刀刃立起來，跟身體表面平行
	var tw := tween().set_parallel(true)
	tw.tween_property(n, "scale", Vector3.ONE * width, dur * 0.7 / speed).set_ease(Tween.EASE_OUT)
	tw.tween_property(n, "global_position", to, dur / speed).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_form(d, 1.0, 0.0, 0.2, tw).set_delay(dur * 0.85 / speed)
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


## 光柱：中間的光從頭頂上方照下來，外圈的光帶繞著身體轉
func pillar(pos: Vector3, pal: String, radius := 0.7, dur := 1.0, height := 12.0) -> void:
	var s = _who(pos)
	if s == null:                                    # 腳下沒有人：縮到旁邊的人之間塞得下
		for o in _solids():
			if not o["rows"].is_empty():
				radius = clampf(Vector2(pos.x - o["at"].x, pos.z - o["at"].z).length() - o["r"] * 0.7, 0.3, radius)
	var cage := _cage(pos, 0.10, radius)
	var wide := cage.scale
	var foot := pos.y if s == null else float(s["top"]) + 0.12      # 光柱粗的那一根停在頭頂，不從身體中間穿過去
	var d := thing("fx_pillar", pal, pos)
	var n: Node3D = d["root"]
	n.reparent(cage, false)
	n.position = Vector3(0, height * 0.6, 0)
	n.scale = Vector3(0.4, height / 8.0, 0.4)
	var tw := tween().set_parallel(true)
	tw.tween_property(n, "position:y", foot - pos.y, 0.16 / speed).set_ease(Tween.EASE_IN)
	tw.tween_property(n, "scale", Vector3(1.0, height / 8.0, 1.0), dur * 0.3 / speed).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_property(n, "rotation:y", TAU * 0.8, dur / speed)
	tw.tween_property(n, "scale", Vector3(0.02, height / 8.0, 0.02), dur * 0.35 / speed).set_delay(dur * 0.65 / speed).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(cage.queue_free)
	if s != null:
		_ribbons(pos, pal, wide, foot - pos.y, dur)
	burst(pos + Vector3(0, 0.3, 0), pal, 22, 3.2, 0.22, 1.1, Vector3(0, 2.0, 0), 45.0, Vector3.UP, radius)
	flash_light(pos + Vector3(0, 2, 0), pal, 4.0, 6.0, dur)
	shockwave(Vector3(pos.x, pos.y, pos.z), pal, radius * 2.4, 0.5)


## 繞著身體往上轉的光點（光柱照在人身上時）
func _ribbons(pos: Vector3, pal: String, wide: Vector3, height: float, dur: float) -> void:
	var cage := _cage(pos, 0.12, maxf(wide.x, wide.z))
	for i in 6:
		var d := ModelLib.make("fx_shard", pal, 1.6)
		var n: Node3D = d["root"]
		cage.add_child(n)
		(d["mesh"] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a := TAU * i / 6.0
		var k := Vector3(0.24 / cage.scale.x, 0.42, 0.24 / cage.scale.z)
		n.scale = k
		var tw := tween().set_parallel(true)
		tw.tween_method(func(t: float): n.position = Vector3(cos(a + t * 5.0), t * height + 0.05, sin(a + t * 5.0)), 0.0, 1.0, dur / speed).set_delay(i * 0.03 / speed)
		tw.tween_property(n, "scale", k * 0.1, 0.2 / speed).set_delay(dur * 0.85 / speed)
	free_later(cage, dur + 0.25)


## 審判之劍從天而降，插在目標跟前（劍身貼著表面，不從身體中間穿過去）；await 到插入的瞬間，回傳身體上被劈中的點
func sword_fall(pos: Vector3, pal := "holy", scale := 1.2) -> Vector3:
	var at := pos
	var hit := pos + Vector3(0, 0.8, 0)
	var yaw := randf_range(-0.6, 0.6)
	var s = _who(pos)
	if s != null:
		var side := -1.0 if pos.x > 0.0 else 1.0
		var out := Vector3(0, 0, -1).rotated(Vector3.UP, s["yaw"] + 0.75 * side)
		var far := 0.0
		for i in 12:
			far = maxf(far, Space.width(s, pos.y + 0.1 + i * 0.3, Space.bearing(out)))
		at = pos + out * (far + 0.22)
		hit = Space.enter(s, at + Vector3(0, 0.9, 0), pos + Vector3(0, 0.9, 0))
		yaw = atan2(out.x, out.z)
	at.y = Space.floor_at(_solids(), at)
	var d := thing("fx_sword", pal, at + Vector3(0, 7.0, 0), scale)
	var n: Node3D = d["root"]
	n.rotation = Vector3(0, yaw, deg_to_rad(5))
	var tw := tween()
	tw.tween_interval(0.22 / speed)
	tw.tween_property(n, "global_position", at - Vector3(0, 0.12, 0), 0.16 / speed).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_interval(0.45 / speed)
	_form(d, 1.0, 0.0, 0.4, tw)
	tw.tween_callback(n.queue_free)
	await wait(0.38)
	burst(at + Vector3(0, 0.15, 0), "earth", 10, 3.0, 0.22, 0.6, Vector3(0, -7, 0), 60.0)
	return hit


## 影之手破土而出、從四周抓住目標、縮回地底；await 到握緊
func shadow_hand(pos: Vector3, pal := "warlock", scale := 1.0) -> void:
	var g := Vector3(pos.x, Space.floor_at(_solids(), pos), pos.z)
	stain(g, "ink", 0.9 * scale, 2.0)
	var s = _who(pos)
	var spots := []                                   # 每隻手：位置、手心朝向的方位、多大
	if s == null:
		var free := Space.free_spot(pos, 0.45 * scale, _solids(), arena_r)
		spots.append([Vector3(free.x, g.y, free.z), randf() * TAU, scale])
	else:
		for i in 4:                                   # 前後左右斜角各一隻，隔壁的人站得近，手小一點
			var b: float = -s["yaw"] + deg_to_rad([38, -38, 142, -142][i])
			var out := Vector3(sin(b), 0, -cos(b))
			var far := Space.reach(s, g.y, g.y + 1.0 * scale, b) + 0.30
			if g.y > 0.0:                                 # 站在高台上：手從台面伸出來，不能長在台子外面
				far = minf(far, 1.22)
			spots.append([g + out * far, atan2(out.x, out.z) + PI, (0.62 if g.y <= 0.0 else 0.5) * scale])
	for i in spots.size():
		var at: Vector3 = spots[i][0]
		var k: float = spots[i][2]
		var d := thing("fx_hand", pal, at + Vector3(0, -1.6 * k, 0), k)
		var n: Node3D = d["root"]
		n.rotation.y = float(spots[i][1]) + PI          # 手指往前彎，朝著目標
		var tw := tween()
		tw.tween_interval(i * 0.03 / speed)
		tw.tween_property(n, "global_position", at, 0.22 / speed).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		tw.tween_property(n, "scale", Vector3(k * 0.8, k * 1.08, k * 0.8), 0.10 / speed)
		tw.tween_interval(0.18 / speed)
		tw.tween_property(n, "global_position", at + Vector3(0, -1.75 * k, 0), 0.32 / speed).set_ease(Tween.EASE_IN)
		tw.tween_callback(n.queue_free)
	await wait(0.34)


## 藤蔓繞著目標長上來
func vine(pos: Vector3, pal := "wood", height := 2.0, dur := 1.0) -> void:
	var cage := _cage(pos, 0.10, 0.75)
	var d := thing("fx_vine", pal, pos, 1.0, 0.0)
	var n: Node3D = d["root"]
	n.reparent(cage, false)
	n.position = Vector3.ZERO
	n.scale = Vector3(1.0 / 0.80, height / 2.0, 1.0 / 0.80)          # 模型的藤在半徑 0.72（底）～0.47（頂），葉子再往外一點
	var tw := tween().set_parallel(true)
	_form(d, 0.05, 1.0, dur * 0.5, tw)
	tw.tween_property(n, "rotation:y", PI, dur * 1.3 / speed)
	_form(d, 1.0, 0.0, dur * 0.35, tw).set_delay(dur * 0.95 / speed)
	tw.chain().tween_callback(cage.queue_free)
	burst(pos + Vector3(0, 0.4, 0), pal, 14, 1.4, 0.18, 1.2, Vector3(0, 0.8, 0), 60.0, Vector3.UP, 0.5)


## 道具憑空出現、停一下、再化成墨點散掉（蛋糕、床、門、大眼睛……）。drop > 0 時從天上落下來。
## 位置只是大概：會挪到附近放得下的空地；exact 才照給的位置放
func apparition(id: String, pal: String, pos: Vector3, scale := 1.4, dur := 1.2, yaw := PI, drop := 0.0, sway := 0.10, exact := false) -> Vector3:
	var box: AABB = ModelLib.box(id)
	var mid := Vector3(box.get_center().x, 0, box.get_center().z).rotated(Vector3.UP, yaw) * scale       # 有些模型的中心不在原點
	if not exact:
		var spot := Space.free_spot(pos, maxf(box.size.x, box.size.z) * 0.5 * scale, _solids(), arena_r)
		pos = Vector3(spot.x, pos.y, spot.z)
	pos -= mid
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
	return pos + mid


## 幾張牌在兩點之間灑開（詐術）
func card_shower(pos: Vector3, pal := "trickster", count := 5, height := 2.0) -> void:
	var s = _who(pos)
	for i in count:
		var a := TAU * i / count + randf() * 0.5
		for turn in 6:                               # 旁邊有別人的方向不要撒
			var there := pos + Vector3(cos(a), 0, sin(a)) * 1.7
			if _solids().any(func(o): return o["who"] is int and (s == null or o["who"] != s["who"]) and Vector2(there.x - o["at"].x, there.z - o["at"].z).length() < o["r"] + 0.35):
				a += 0.7
		var dir := Vector3(cos(a), 0, sin(a))
		var near: float = 0.3 if s == null else Space.reach(s, pos.y - 0.3, pos.y + height + 0.6, Space.bearing(dir)) + 0.3      # 從身體外面撒出去
		var d := thing("pl_card" if i % 2 == 0 else "pl_cardr", pal, pos + dir * near + Vector3(0, 0.3, 0), 0.55)
		var n: Node3D = d["root"]
		var out := pos + dir * maxf(1.2, near + 0.3) + Vector3(0, height * randf_range(0.7, 1.0), 0)
		n.rotation = Vector3(randf_range(-0.4, 0.4), randf() * TAU, randf_range(-0.6, 0.6))
		var tw := tween().set_parallel(true)
		tw.tween_property(n, "global_position", out, 0.32 / speed).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tw.tween_property(n, "rotation", n.rotation + Vector3(randf_range(-2, 2), 5.0, randf_range(-2, 2)), 0.95 / speed)
		tw.tween_property(n, "global_position", out + Vector3(cos(a) * 0.5, -height * 0.8, sin(a) * 0.5), 0.6 / speed).set_delay(0.34 / speed).set_ease(Tween.EASE_IN)
		_form(d, 1.0, 0.0, 0.25, tw).set_delay(0.72 / speed)
		tw.chain().tween_callback(n.queue_free)


func wings(pos: Vector3, pal := "holy", yaw := 0.0, scale := 1.0, dur := 1.0) -> void:
	var s = _who(pos)
	if s != null:                                    # 從背後（披風外面）長出來
		pos += Vector3(0, 0, 1).rotated(Vector3.UP, yaw) * maxf(Space.reach(s, pos.y + 0.3, pos.y + 2.2, Space.bearing(Vector3(0, 0, 1).rotated(Vector3.UP, yaw))) + 0.02, 0.0)
	pos.y += 0.32 * scale                            # 翅膀下緣不要插進台面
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
	var s = _who(pos)
	if s != null:                                    # 剛好包住身體：不露出頭尾，也不擠到旁邊的人
		var w := Space.wrap(s, "egg")
		mi.global_position = w["mid"]
		mi.rotation.y = w["yaw"]
		mi.scale = (w["semi"] as Vector3) * 1.05
	var tw := tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("grow", v), 0.0, 1.0, dur * 0.35 / speed).set_ease(Tween.EASE_OUT)
	tw.tween_interval(dur * 0.3 / speed)
	tw.tween_method(func(v: float): m.set_shader_parameter("alpha", v), 1.0, 0.0, dur * 0.35 / speed)
	tw.tween_callback(mi.queue_free)


func tornado(pos: Vector3, pal: String, dur := 1.1, height := 3.0) -> void:
	var s = _who(pos)
	var cage := _cage(pos, 0.12, 0.95)
	if s != null:
		height = maxf(height, (float(s["top"]) - pos.y) * 1.25)
	var d := thing("fx_tornado", pal, pos, 1.0, 0.0)
	var n: Node3D = d["root"]
	n.reparent(cage, false)
	# 漏斗底下很細，會跟腳交錯：有人在裡面時，放大到腰部以上包得住，底部沉到地面下
	var k := 1.05 if s == null else 1.55
	var sink := 0.0 if s == null else -height * 0.45
	var tall := (height - sink) / 3.0
	n.position = Vector3(0, sink, 0)
	n.scale = Vector3(k * 0.5, tall, k * 0.5)
	var p := ambient(n, pal, 20, 0.7, Vector3(0, 3.0, 0), 0.20, Vector3.ZERO, 0.8, STREAK)
	p.speed_scale = speed
	var q := ambient(n, "wood" if pal == "wind" else pal, 10, 0.8, Vector3(0, 2.4, 0), 0.16, Vector3.ZERO, 0.8, LEAF)
	q.speed_scale = speed
	var tw := tween().set_parallel(true)
	_form(d, 0.1, 1.0, 0.25, tw)
	tw.tween_property(n, "scale", Vector3(k, tall, k), 0.35 / speed).set_ease(Tween.EASE_OUT)
	tw.tween_property(n, "rotation:y", -TAU * 3.0, (dur + 0.35) / speed)
	_form(d, 1.0, 0.0, 0.35, tw).set_delay(dur / speed)
	tw.chain().tween_callback(func():
		p.emitting = false
		q.emitting = false)
	free_later(cage, dur + 1.1)
	await wait(dur * 0.6)


## 落石：砸在身上的會彈開、滾到旁邊的地上，不會直接穿過身體
func rock_fall(pos: Vector3, count := 4, spread := 0.7) -> void:
	var who = _who(pos)
	for i in count:
		var s := randf_range(0.45, 0.85) if who == null else randf_range(0.42, 0.62)
		var target := pos + Vector3(randf_range(-spread, spread), s * 0.35, randf_range(-spread, spread))
		var rest := target
		if who != null:
			var a: float = -who["yaw"] + deg_to_rad([0, 180, 32, -148, -32][i % 5] + randf_range(-10, 10))     # 前後兩邊滾：左右站著別人
			var out := Vector3(sin(a), 0, -cos(a))
			var on := pos + out * Space.width(who, pos.y + 0.6, a) * 0.3
			target = Vector3(on.x, maxf(Space.crest(who, on.x, on.z, s * 0.45), pos.y) + s * 0.42, on.z)
			rest = pos + out * (Space.reach(who, pos.y, target.y, a) + s * 0.62)
			rest.y = Space.floor_at(_solids(), rest) + s * 0.36
		var d := thing("fx_rock", "earth", target + Vector3(randf_range(-0.5, 0.5), 7.0 + i * 0.7, randf_range(-1, 1)), s)
		var rock: Node3D = d["root"]
		(d["mesh"] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		rock.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		var tw := tween()
		tw.tween_interval(i * 0.07 / speed)
		tw.tween_property(rock, "global_position", target, 0.38 / speed).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tw.tween_callback(func():
			burst(target, "earth", 9, 2.6, 0.42, 0.8, Vector3(0, -2, 0), 75.0)
			shockwave(target, "earth", 1.1, 0.35)
			shake(0.08))
		if who != null:
			var hop := Space.hop(target, rest, s * 0.42, who, 0.35)
			tw.tween_method(func(t: float): rock.global_position = Space.along(hop, t), 0.0, 1.0, 0.26 / speed)
			tw.parallel().tween_property(rock, "rotation", rock.rotation + Vector3(2.2, 0.6, 1.4), 0.26 / speed)
			tw.tween_interval(0.28 / speed)
		else:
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
		var s = _who(pos)
		if s != null and s["at"].y > 0.1:            # 英雄：從身體前面（朝鏡頭那一側）浮起來
			pos = _before(s, 0.6)
		else:                                        # 召喚物排得密：從頭頂浮上去
			for o in _solids():
				if not o["rows"].is_empty() and Vector2(pos.x - o["at"].x, pos.z - o["at"].z).length() < o["r"] + 0.5:
					pos.y = maxf(pos.y, o["top"] + 0.05)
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
	var path := Space.route(from, to, width + jag, 0.0, _solids())     # 有人擋著就從上面彎過去，打到表面為止
	from = path["start"]
	to = path["stop"]
	var length := from.distance_to(to) + float(path["rise"])
	if length < 0.05:
		return
	var n := Node3D.new()
	n.set_meta("fx", "beam")
	root.add_child(n)
	var steps := maxi(int(length / 0.8), 2) if path["rise"] < 0.05 else maxi(int(length / 0.35), 6)
	var pts := [from]
	for i in range(1, steps):
		pts.append(Space.along(path, float(i) / steps) + Vector3(randf_range(-jag, jag), randf_range(-jag, jag), randf_range(-jag, jag)))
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
	var path := Space.route(from, to, 0.15, 0.0, _solids())
	from = path["start"]
	to = path["stop"]
	var sag := 0.35 if path["rise"] < 0.05 else 0.0
	var n := Node3D.new()
	n.set_meta("fx", "chain")
	root.add_child(n)
	var count := clampi(int((from.distance_to(to) + path["rise"] * 1.6) / 0.24), 4, 56)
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
		mi.global_position = Space.along(path, k) - Vector3(0, sin(k * PI) * sag, 0)
		_aim(mi, Space.along(path, minf(k + 0.02, 1.0)) - Space.along(path, minf(k + 0.02, 1.0) - 0.02))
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


## 三枚碎晶繞著目標旋上去，過了頭頂才收攏
func spiral(pos: Vector3, pal: String, height := 2.2, dur := 1.0, radius := 0.7) -> void:
	var s = _who(pos)
	var n := _cage(pos, 0.24, radius)
	var wide := n.scale
	if s != null:
		height = maxf(float(s["top"]) - pos.y + 0.35, 1.2)
	var spin := Node3D.new()
	n.add_child(spin)
	var trails := []
	for i in 3:
		var d := ModelLib.make("fx_shard", pal, 1.6)
		var c: Node3D = d["root"]
		spin.add_child(c)
		var a := TAU * i / 3.0
		c.position = Vector3(cos(a), 0.1, sin(a))
		c.scale = Vector3(0.34 / wide.x, 0.34, 0.34 / wide.z)
		(d["mesh"] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var tr := ambient(c, pal, 12, 0.45, Vector3.ZERO, 0.50, Vector3.ZERO, 0.1)
		tr.local_coords = false
		tr.speed_scale = speed
		trails.append(tr)
	magic_circle(pos, pal, 1.1, dur * 0.8)
	var tw := tween().set_parallel(true)
	tw.tween_property(spin, "rotation:y", TAU * 1.6, dur / speed)
	tw.tween_property(n, "position:y", pos.y + height, dur * 0.8 / speed).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	tw.tween_property(spin, "scale", Vector3(0.15, 0.6, 0.15), dur * 0.3 / speed).set_ease(Tween.EASE_IN).set_delay(dur * 0.7 / speed)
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

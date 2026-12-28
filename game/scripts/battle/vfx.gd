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
const MOON := [[-1.22, -0.95], [-0.9, -0.25], [-0.45, 0.4], [0.0, 0.59], [0.45, 0.4], [0.9, -0.25], [1.22, -0.95]]      # fx_crescent 的輪廓：往旁邊多遠、往前多遠
const SWOOSH := preload("res://shaders/swoosh.gdshader")
const IMPRINT := preload("res://shaders/imprint.gdshader")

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
var unit_of := Callable()            # func(編號) -> 場上的單位節點：刀切進身體時，身體要跟著裂開
var arena_r := 9.0
var on_impact := Callable()          # func(pos, 強度)：讓場地的結界與學生有反應


func _init(world_root: Node3D) -> void:
	root = world_root


func wait(t: float) -> void:
	if t <= 0.0:
		return
	var tw := tween()                      # 跟著對戰畫面走：畫面收掉之後，演到一半的法術就停在這裡
	tw.tween_interval(t / speed)
	await tw.finished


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
		var near := _around(at, skin["s"], 2.6)
		var deep := Vector2(pos.x - at.x, pos.z - at.z).length() + 0.5
		var least := INF
		var face := out
		for go in [[0.0, 1.0], [0.0, 0.8], [0.5, 1.0], [-0.5, 1.0], [0.0, 0.6], [0.5, 0.7], [-0.5, 0.7], [1.0, 0.8], [-1.0, 0.8], [1.6, 0.8], [-1.6, 0.8], [2.3, 0.9], [-2.3, 0.9]]:      # 旁邊站得擠，就轉一點、縮小一點
			var o := out.rotated(Vector3.UP, go[0])
			var w: float = minf(1.25 * scale, 1.05) * go[1]
			var mid := Vector3(at.x, pos.y - 0.3 * tall, at.z) + o * (minf(Space.face(skin["s"], pos.y - tall * 0.4, pos.y + tall * 0.7, Space.bearing(o), 0.65 * w), deep) + 0.30)
			var hit := 0.0
			for k in [-1.0, -0.5, 0.0, 0.5, 1.0]:
				for h in [-0.1, 0.2, 0.5, 0.8]:
					hit += _crowd(mid + o.cross(Vector3.UP) * k * w + Vector3(0, h * tall, 0), near)
			if hit < least - 0.02:
				least = hit
				face = o
				wide = Vector3(w, tall, 0.36)
				n.global_position = mid
			if hit <= 0.0:
				break
		n.rotation.y = atan2(face.x, face.z)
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
	var path := Space.route(from, to, size * 0.9, arc, _solids(), size * (1.0 if id == "fx_comet" else 1.3), size * 0.8, size * 0.8)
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
			n.scale = Vector3(big, big, minf(big, (p.distance_to(path["start"]) + 0.03) / tail)), 0.0, 1.0, dur / speed).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)      # 尾巴只拖到出手的地方，不穿回施法者身體裡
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


## 奧術波動：斜斜飛出去的新月。劈中之後頓一下，切過身體，從背後飛出去散掉；await 到切過去，回傳劈中的點
func crescent(from: Vector3, to: Vector3, pal: String, width := 1.6, dur := 0.32, power := 1.0) -> Vector3:
	var a := Vector3(from.x, maxf(from.y, 0.6), from.z)
	width = minf(width, 1.05)
	var s = _who(to)
	var path := Space.route(a, to, 0.75 * width, 0.0, _solids(), 0.72 * width, 1.1 * width)
	dur *= 1.0 + maxf(path["rise"], 0.0) * 0.08
	var d := thing("fx_crescent", pal, path["start"], width * 0.3)
	var n: Node3D = d["root"]
	var go: Vector3 = (Space.along(path, 1.0) - Space.along(path, 0.97)).normalized()
	var near := _around(path["hit"], s, 2.0 + width)
	var roll := 0.0
	var least := INF
	var first := 1.0 if randf() < 0.5 else -1.0
	for deg in [67, 78, 90]:                         # 新月斜著飛；挑兩個角不會掃到隔壁的那一邊，都會碰到就豎直一點
		for side in [first, -first]:
			var wing := go.cross(Vector3.UP).normalized().rotated(go, -deg_to_rad(deg) * side)      # 模型的 +Z 朝後，轉向相反
			var cost: float = (deg - 67) * 0.004
			for k in MOON:
				for t in [-0.6, 0.0, 0.7, 1.4]:
					cost += _crowd(path["hit"] + go * (t + k[1] * width) + wing * k[0] * width, near)
			if cost < least - 0.001:
				least = cost
				roll = deg_to_rad(deg) * side
	var tw := tween()
	tw.tween_method(func(t: float):
		if is_instance_valid(n):
			n.global_position = Space.along(path, t)
			_aim(n, Space.along(path, minf(t + 0.03, 1.0)) - Space.along(path, minf(t + 0.03, 1.0) - 0.03))
			n.rotate_object_local(Vector3(0, 0, 1), roll)
			n.scale = Vector3.ONE * lerpf(width * 0.3, width, minf(t * 1.6, 1.0)), 0.0, 1.0, dur / speed).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished
	if not is_instance_valid(n):
		return path["hit"]
	var body = _unit(s)
	if body != null:
		var dir := -n.global_transform.basis.z.normalized()
		var flat := n.global_transform.basis.y.normalized()
		var out := _far_side(s, path["hit"], dir)
		await _cut_through(d, body, n.global_position, path["hit"], out, dir, flat, pal, power, 0.62 * width, 0.0, 0.35 + 0.35 * power)
		if not is_instance_valid(n):
			return path["hit"]
		if power >= 1.0:                             # 重的一擊連地面一起劈開
			var under := Vector3(path["hit"].x, 0, path["hit"].z).lerp(Vector3(out.x, 0, out.z), 0.6)
			under.y = Space.floor_at(_solids(), under)
			crack(under, dir, pal, 1.35 * power, 1.4)
			shockwave(under, pal, 1.7 * power, 0.5)
			burst(under + Vector3(0, 0.1, 0), "earth", 12, 3.6, 0.2, 0.6, Vector3(0, -8, 0), 60.0)
	tw = tween().set_parallel(true)
	tw.tween_property(n, "scale", Vector3(1.15, 1.15, 0.5) * width, 0.2 / speed).set_ease(Tween.EASE_OUT)
	tw.tween_property(n, "global_position", n.global_position - n.global_transform.basis.z.normalized() * 0.45, 0.2 / speed).set_ease(Tween.EASE_OUT)
	_form(d, 1.0, 0.0, 0.2, tw)
	tw.chain()
	tw.tween_callback(n.queue_free)
	return path["hit"]


## 斜斜砍進身體的一刀，身上留下發光的裂縫。at：身體表面上被砍到的點；mid：目標的身體中心（靠得很近時才不會認成隔壁的人）；side：從哪一邊砍下來（1 或 -1）
func slash(at: Vector3, mid: Vector3, pal: String, width := 1.1, dur := 0.2, side := 1.0, power := 0.6) -> void:
	var out := Vector3(at.x - mid.x, 0, at.z - mid.z).normalized()
	var s = _who(mid)
	var across := out.cross(Vector3.UP) * side
	var diag := (Vector3.DOWN - across * 0.75).normalized()
	var depth := out                                 # 刀面斜著切進去：內側的刃在身體裡，外側的刃看得見
	var least := INF
	var near := _around(at, s, width + 1.5)
	var lean := PI * 0.5 - _tilt(s, _sight(mid)) - 0.1      # 身體往前長的（像熊的鼻子），刀面要斜一點，不然切口會變成繞著鼻子的一圈
	for turn in [lean, -lean, lean * 0.5, lean * -0.5, 0.75, -0.75, 1.1, -1.1]:
		var v := out.rotated(diag, turn)
		var cost := absf(absf(turn) - lean) * 0.05
		for k in MOON:
			for t in [-0.6, 0.0, 0.55]:
				cost += _crowd(at + v * (0.45 + k[0]) * width + diag * (t + k[1] * width), near)
		if cost < least:
			least = cost
			depth = v
	var flat := depth.cross(-diag).normalized()
	var d := thing("fx_crescent", pal, at, width * 0.5)
	var n: Node3D = d["root"]
	n.global_transform.basis = Basis(depth, flat, -diag) * width * 0.5
	var from := at + depth * 0.45 * width - diag * 0.75
	var to := at + depth * 0.45 * width + diag * 0.55
	n.global_position = from
	var body = _unit(s)
	var c: int = body.cut(at, flat, diag, pal, 0.0, 0.03 + 0.02 * power) if body != null else -1
	if body != null:
		n.set_meta("through", body.uid)
	var big := Basis(depth, flat, -diag) * width
	var small := big * 0.5
	var tw := tween()
	tw.tween_method(func(t: float):
		if is_instance_valid(n):
			n.global_position = from.lerp(to, t)
			n.global_transform.basis = Basis(small.x.lerp(big.x, minf(t * 2.5, 1.0)), small.y.lerp(big.y, minf(t * 2.5, 1.0)), small.z.lerp(big.z, minf(t * 2.5, 1.0)))
			if is_instance_valid(body) and c >= 0:
				body.cut_to(c, n.global_position + diag * 0.6 * width, 0.05 * power * smoothstep(0.3, 1.0, t)), 0.0, 1.0, dur / speed).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_form(d, 1.0, 0.0, 0.2, tw)
	tw.tween_callback(n.queue_free)
	await wait(dur * 0.6)
	_gush(at, flat, diag, pal, 0.7 * power)
	if is_instance_valid(body) and c >= 0:
		body.freeze(diag, 0.06 / speed, 0.06)
	await wait(dur * 0.4)
	if is_instance_valid(body) and c >= 0:
		body.cut_close(c, 0.22, 0.6, speed)


# ---------------------------------------------------------------- 切進身體：頓一下、裂開、光和碎屑從切口噴出來

## 編號對應的單位節點；沒有（主選單、故事場景）就是 null
func _unit(s):
	if s == null or not s["who"] is int or not unit_of.is_valid():
		return null
	var n = unit_of.call(s["who"])
	return n if n != null and is_instance_valid(n) and not n.dying else null


## 目標旁邊有哪些別人（高台也算）；挑刀走哪個角度用
func _around(p: Vector3, s, far: float) -> Array:
	return _solids().filter(func(o): return (s == null or o["who"] is String != s["who"] is String or o["who"] != s["who"]) and Vector2(o["at"].x - p.x, o["at"].z - p.z).length() < far)


## 這一點陷進他們身體多深
func _crowd(p: Vector3, near: Array) -> float:
	var sum := 0.0
	for o in near:
		sum += Space.depth(o, p)
	return sum


## 半徑 r 的東西擺在這裡，會擠到他們多少
func _room(p: Vector3, r: float, near: Array) -> float:
	var sum := _crowd(p, near)
	for v: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(0, 0.9, 0), Vector3(0, -0.7, 0)]:
		sum += _crowd(p + v * r, near)
	return sum


## 刀面的法線和視線該夾幾度：太正會被身體擋住切口，太斜又看不到刀。身體越往鏡頭的方向長，刀要越斜，切口才會落在看得到的那一面
func _tilt(s, seen: Vector3) -> float:
	if s == null:
		return 0.8
	var toward := Vector3(-seen.x, 0, -seen.z).normalized()
	var deep := Space.reach(s, s["at"].y, s["top"], Space.bearing(toward))
	var wide := 0.5 * (Space.reach(s, s["at"].y, s["top"], Space.bearing(toward.cross(Vector3.UP))) + Space.reach(s, s["at"].y, s["top"], Space.bearing(Vector3.UP.cross(toward))))
	return clampf(PI * 0.5 - atan(0.55 * wide / maxf(deep, 0.1)), 0.75, 1.12)


## 鏡頭看向 p 的方向
func _sight(p: Vector3) -> Vector3:
	var cam := root.get_viewport().get_camera_3d()
	return (p - cam.global_position).normalized() if cam != null else Vector3(0, -0.5, -0.86)


## 從 hit 沿著 dir 穿過身體，從背後出來的那一點
func _far_side(s: Dictionary, hit: Vector3, dir: Vector3) -> Vector3:
	return Space.enter(s, hit + dir * 2.4, hit + dir * 0.05)


## 飛行中的刀刃（或槍、光束）d 切過 body：先在表面頓住，再推過去。tip 是刀尖離節點多遠
func _cut_through(d: Dictionary, body, start: Vector3, hit: Vector3, out: Vector3, dir: Vector3, flat: Vector3, pal: String, power: float, tip: float, hole := 0.0, beyond := 0.55) -> void:
	var n: Node3D = d["root"]
	n.set_meta("through", body.uid)
	var c: int = body.cut(hit, flat, dir, pal, hole, (0.035 + 0.02 * power) if hole <= 0.0 else 0.03 + 0.02 * power)
	body.cut_to(c, hit + dir * 0.05)
	var rest := 0.035 + 0.045 * power
	body.freeze(flat if hole <= 0.0 else dir, rest / speed, 0.05 + 0.05 * power)
	_gush(hit, flat, -dir if hole > 0.0 else dir, pal, 0.55 * power)
	var tw := tween()
	tw.tween_property(n, "global_position", start + dir * 0.06, rest / speed)      # 停頓時還是微微往前推，力道才沒有斷掉
	await tw.finished
	if not is_instance_valid(n):
		return
	var far := maxf(hit.distance_to(out), 0.3)
	tw = tween()
	tw.tween_method(func(t: float):
		if is_instance_valid(n):
			n.global_position = start + dir * lerpf(0.06, far + beyond, t)
			if is_instance_valid(body):
				body.cut_to(c, n.global_position + dir * tip, 0.075 * power * minf(t * 1.6, 1.0)), 0.0, 1.0, (0.05 + 0.05 * far) / speed)
	await tw.finished
	_gush(out, flat, dir, pal, 0.8 * power)
	if is_instance_valid(body):
		body.cut_close(c, 0.16 + 0.12 * power, 0.6, speed)


## 貫穿：一支長槍飛過去、刺穿身體，槍尖從背後透出來，插著抖一下才散掉；await 到刺穿，回傳刺進去的點
func impale(from: Vector3, to: Vector3, pal: String, size := 0.4, dur := 0.26, power := 0.9) -> Vector3:
	var s = _who(to)
	var path := Space.route(from, to, size * 0.6, 0.1, _solids(), size * 1.8, size * 0.4)
	var d := thing("fx_dart", pal, path["start"], size * 0.3)
	var n: Node3D = d["root"]
	var shape := Vector3(0.55, 0.55, 1.9) * size
	var tr := ambient(n, pal, 14, 0.35, Vector3(0, 0, 1.2), size * 0.5, Vector3.ZERO, size * 0.3)
	tr.local_coords = false
	var tw := tween()
	tw.tween_method(func(t: float):
		if is_instance_valid(n):
			n.global_position = Space.along(path, t)
			_aim(n, Space.along(path, minf(t + 0.03, 1.0)) - Space.along(path, minf(t + 0.03, 1.0) - 0.03))
			n.scale = shape * Vector3.ONE.lerp(Vector3(0.6, 0.6, 0.3), 1.0 - minf(t * 3.0, 1.0)), 0.0, 1.0, dur / speed).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tw.finished
	if not is_instance_valid(n):
		return path["hit"]
	tr.emitting = false
	var body = _unit(s)
	if body != null:
		var dir := -n.global_transform.basis.z.normalized()
		await _cut_through(d, body, n.global_position, path["hit"], _far_side(s, path["hit"], dir), dir, n.global_transform.basis.x.normalized(), pal, power, 1.15 * shape.z, 0.05, 0.4)
	if not is_instance_valid(n):
		return path["hit"]
	tw = tween()
	for i in 6:                                      # 槍桿抖動，越抖越小
		tw.tween_property(n, "rotation:x", n.rotation.x + 0.07 * (1.0 if i % 2 == 0 else -1.0) * (1.0 - i / 6.0), 0.035 / speed)
	tw.tween_interval(0.06 / speed)
	_form(d, 1.0, 0.0, 0.28, tw)
	tw.tween_callback(n.queue_free)
	return path["hit"]


## 射穿身體的光束：從背後再射出去一截，身上留下燒穿的孔
func pierce(from: Vector3, to: Vector3, pal: String, width := 0.1, dur := 0.4, jag := 0.28, power := 0.9) -> void:
	var s = _who(to)
	var path := Space.route(from, to, width + jag, 0.0, _solids())
	var strands := [beam(from, to, pal, width, dur, jag), beam(from, to, pal, width * 0.4, dur * 0.9, jag * 1.6)]
	var body = _unit(s)
	if body == null:
		return
	for b in strands:
		if b != null:
			b.set_meta("through", body.uid)
	var hit: Vector3 = path["stop"]
	var dir: Vector3 = (hit - Space.along(path, 0.9)).normalized()
	dir.y = maxf(dir.y, -0.25 * Vector2(dir.x, dir.z).length())      # 光束可能是從上面彎下來的：穿出去的時候放平，才不會鑽進地裡
	dir = dir.normalized()
	var out := _far_side(s, hit, dir)
	var c: int = body.cut(hit, dir, dir, pal, 0.05 + 0.04 * power, 0.05)
	body.cut_to(c, out + dir * 0.3)
	body.freeze(dir, (0.04 + 0.05 * power) / speed, 0.06 + 0.05 * power)
	_gush(hit, dir.cross(Vector3.UP).normalized(), -dir, pal, 0.5 * power)
	await wait(0.04)
	beam(out, out + Vector3(dir.x, minf(dir.y, 0.0), dir.z).normalized() * 1.5, pal, width * 0.75, dur * 0.8, jag * 0.6)
	_gush(out, dir.cross(Vector3.UP).normalized(), dir, pal, 0.8 * power)
	if is_instance_valid(body):
		body.cut_close(c, 0.16 + 0.12 * power, 0.6, speed)


## 切口噴出來的光與碎屑：往切面兩側、順著刀走的方向
func _gush(p: Vector3, flat: Vector3, dir: Vector3, pal: String, power := 1.0) -> void:
	for side in [1.0, -1.0]:
		burst(p, pal, int(9 * power) + 2, 6.0 * (0.5 + 0.5 * power), 0.22, 0.42, Vector3(0, -4, 0), 24.0, (flat * side + dir * 0.6).normalized(), 0.12, STREAK)
	burst(p, pal, int(10 * power) + 2, 3.6 * (0.5 + 0.5 * power), 0.22, 0.6, Vector3(0, -6, 0), 60.0, (dir + Vector3.UP * 0.5).normalized())
	burst(p, "ink", int(6 * power) + 1, 3.2, 0.13, 0.6, Vector3(0, -8, 0), 75.0, (dir + Vector3.UP * 0.6).normalized(), 0.1, BLOB)
	flash_light(p + Vector3(0, 0.2, 0), pal, 4.0 * power, 4.0, 0.3)
	shake(0.09 * power)
	if on_impact.is_valid():
		on_impact.call(p, power)


## 劈在地上的裂痕：沿著 dir 裂開，縫裡的光慢慢冷掉
func crack(pos: Vector3, dir: Vector3, pal: String, length := 1.6, dur := 1.6) -> void:
	var d := _decal(pos, pal, length, 3, 0.05)
	var n: Node3D = d["node"]
	n.rotation.y = atan2(-dir.z, dir.x)
	n.scale.z = n.scale.x * 0.62
	var m: ShaderMaterial = d["mat"]
	var tw := tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("draw", v), 0.25, 1.0, 0.12 / speed).set_ease(Tween.EASE_OUT)
	tw.tween_interval(dur * 0.2 / speed)
	tw.tween_method(func(v: float): m.set_shader_parameter("erase", v), 0.0, 1.0, dur * 0.8 / speed)
	tw.tween_callback(n.queue_free)


## 刀光：刀從 blade.call(0) 揮到 blade.call(1)，掃過的地方留下拖影。blade(t) 回傳 [刀柄, 刀尖]。回傳材質，用 head 推進
func swoosh(blade: Callable, pal: String, life := 0.5) -> ShaderMaterial:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 28
	for i in steps + 1:
		var e: Array = blade.call(float(i) / steps)
		for k in 2:
			st.set_uv(Vector2(float(i) / steps, float(k)))
			st.add_vertex((e[0] as Vector3).lerp(e[1], 0.25 + 0.75 * k))
	for i in steps:
		for q in [0, 1, 2, 2, 1, 3]:
			st.add_index(i * 2 + q)
	var m := ShaderMaterial.new()
	m.shader = SWOOSH
	Ink.tones(m, pal)
	m.set_shader_parameter("core", Ink.PALETTES[pal][3])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	free_later(mi, life)
	return m


## 衝擊格：畫面有一瞬間只剩墨與紙，刻線從命中點放射出去。只給最重的一擊用
func imprint(pos: Vector3, pal: String, dur := 0.07) -> void:
	var cam := root.get_viewport().get_camera_3d()
	if cam == null or cam.is_position_behind(pos):
		return
	var layer := CanvasLayer.new()
	layer.layer = 0                                  # 壓在介面下面
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = IMPRINT
	m.set_shader_parameter("glow", Ink.PALETTES[pal][2])
	m.set_shader_parameter("at", cam.unproject_position(pos) / root.get_viewport().get_visible_rect().size)
	r.material = m
	layer.add_child(r)
	root.add_child(layer)
	var tw := tween()
	tw.tween_interval(dur / speed)
	tw.tween_method(func(v: float): m.set_shader_parameter("amount", v), 1.0, 0.0, 0.05 / speed)
	tw.tween_callback(layer.queue_free)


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


## 審判之劍從天而降，從頭頂貫穿目標、插進地裡：碰到頭頂時頓住，畫面閃過一格銅版，然後一路劈開到地面。
## await 到劍尖落地，回傳身體上被劈中的點
func sword_fall(pos: Vector3, pal := "holy", scale := 1.2) -> Vector3:
	var s = _who(pos)
	var body = _unit(s)
	var ground := Space.floor_at(_solids(), pos)
	var at := Vector3(pos.x, ground, pos.z)
	var flat := Vector3(0, 0, 1).rotated(Vector3.UP, randf_range(-0.6, 0.6))
	var top := ground + 0.2
	if s != null:
		var w: Vector3 = Space.wrap(s, "ring")["mid"]
		at = Vector3(w.x, ground, w.z)
		top = maxf(Space.crest(s, at.x, at.z, 0.12), ground + 0.5)
		var least := INF
		var near := _around(at, s, scale + 1.5)
		var seen := _sight(at)
		var tilt := _tilt(s, seen)
		for a in [tilt, -tilt, tilt - 0.15, 0.15 - tilt, tilt + 0.15, -0.15 - tilt]:      # 劍面轉一個角度：看得到劍，裂縫也落在身體正面；護手別碰到旁邊的人
			var v := Vector3(seen.x, 0, seen.z).normalized().rotated(Vector3.UP, a)
			var wide := v.cross(Vector3.UP)
			var cost := 0.0
			for h in [0.6, 1.4, 2.4, 3.0]:
				for x in [-0.70, 0.70]:
					cost += _crowd(at + wide * x * scale * (1.0 if h > 2.0 else 0.3) + Vector3(0, h * scale, 0), near)
			if cost < least - 0.01:
				least = cost
				flat = v
	var d := thing("fx_sword", pal, Vector3(at.x, top + 1.5, at.z), scale, 0.0)
	var n: Node3D = d["root"]
	n.rotation = Vector3(0, atan2(flat.x, flat.z), 0)
	n.rotate_object_local(Vector3(0, 0, 1), deg_to_rad(3))
	var tw := tween().set_parallel(true)
	_form(d, 0.0, 1.0, 0.18, tw)
	tw.tween_property(n, "global_position:y", top + 1.9, 0.24 / speed).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)      # 舉高、蓄力
	await tw.finished
	if not is_instance_valid(n):
		return at
	tw = tween()
	tw.tween_property(n, "global_position:y", top - 0.12, 0.07 / speed).set_ease(Tween.EASE_IN)
	await tw.finished
	var c := -1
	if is_instance_valid(body) and is_instance_valid(n):
		n.set_meta("through", body.uid)
		c = body.cut(at, flat, Vector3.DOWN, pal, 0.0, 0.055)
		body.cut_to(c, Vector3(at.x, top - 0.35, at.z))
		body.freeze(flat, 0.12 / speed, 0.10)
		imprint(Vector3(at.x, top, at.z), pal)
		_gush(Vector3(at.x, top, at.z), flat, Vector3.UP * 0.4, pal, 0.8)
		tw = tween()
		tw.tween_property(n, "global_position:y", top - 0.30, 0.12 / speed)
		await tw.finished
	if not is_instance_valid(n):
		return at
	tw = tween()
	tw.tween_method(func(y: float):
		if is_instance_valid(n):
			n.global_position.y = y
			if is_instance_valid(body) and c >= 0:
				body.cut_to(c, Vector3(at.x, y - 0.1, at.z), 0.10 * smoothstep(top, ground, y)), n.global_position.y, ground - 0.14, 0.06 / speed)
	tw.tween_interval(0.42 / speed)
	_form(d, 1.0, 0.0, 0.4, tw)
	tw.tween_callback(n.queue_free)
	await wait(0.06)
	var wide := flat.cross(Vector3.UP)
	crack(at, wide, pal, 1.15 * scale)
	shockwave(at, pal, 1.9 * scale)
	burst(at + Vector3(0, 0.15, 0), "earth", 14, 4.0, 0.22, 0.7, Vector3(0, -8, 0), 60.0)
	if s == null:
		return at + Vector3(0, 0.8, 0)
	var chest := Vector3(at.x, lerpf(ground, top, 0.55), at.z)
	for side in [1.0, -1.0]:                             # 光從劈開的縫裡往兩側湧出來
		burst(Space.leave(s, chest, chest + (wide * side) * 1.6), pal, 12, 5.5, 0.26, 0.55, Vector3(0, -2, 0), 34.0, (wide * side + Vector3.UP * 0.5).normalized(), 0.3, STREAK)
	_gush(chest, flat, Vector3.UP, pal, 1.1)
	if is_instance_valid(body) and c >= 0:
		body.cut_close(c, 0.45, 0.75, speed)
	return chest


## 一把光之劍舉起來、斜斜劈過目標、砍進地裡；await 到劈過去，回傳被劈中的點。from：從誰那裡來
func sword_chop(from: Vector3, to: Vector3, pal := "holy", scale := 0.95, power := 0.6) -> Vector3:
	var s = _who(to)
	var body = _unit(s)
	var ground := Space.floor_at(_solids(), to)
	var fwd := Vector3(to.x - from.x, 0, to.z - from.z)
	fwd = fwd.normalized() if fwd.length() > 0.1 else Vector3(0, 0, -1)
	var c := to if s == null else Vector3(Space.wrap(s, "ring")["mid"].x, ground + (s["top"] - ground) * 0.5, Space.wrap(s, "ring")["mid"].z)
	var long := 3.1 * scale
	var seen := _sight(c)
	var near := _around(c, s, long + 1.5)
	var open := cos(_tilt(s, seen))
	var best := []
	var least := INF
	for yaw in [1.05, -1.05, 0.75, -0.75, 1.35, -1.35, 0.4, -0.4]:      # 從斜前方劈過去：揮劍的面斜對著鏡頭，刀光和身上的切口都看得到；又不會掃到旁邊的人
		var d := fwd.rotated(Vector3.UP, yaw)
		var back := 0.5 if s == null else Space.reach(s, ground, s["top"], Space.bearing(d))
		for roll in [0.0, 0.35, -0.35]:
			var up := Vector3.UP.rotated(d, roll)
			var down := (c.y - ground) / cos(roll)
			var rise := minf(0.8 + down, long * 0.86)
			var hilt := c + up * (rise - down) - d * maxf(sqrt(maxf(long * long - rise * rise, 0.1)) - back - 0.25, back + 0.5)      # 劍柄在身體外面，護手才不會先擦到
			var end := PI * 0.5 + asin(clampf(rise / long, 0.0, 1.0))
			var cost := absf(absf(d.cross(up).dot(seen)) - open) * 1.6 + absf(roll) * 0.2
			for i in 7:
				var b := up * cos(lerpf(-0.6, end, i / 6.0)) + d * sin(lerpf(-0.6, end, i / 6.0))
				for k in [0.0, 0.35, 0.7, 1.0]:
					cost += _crowd(hilt + b * long * k, near)
				var guard := b.cross(d.cross(up)) * 0.7 * scale            # 護手比劍身寬
				cost += _crowd(hilt + b * long * 0.26 + guard, near) + _crowd(hilt + b * long * 0.26 - guard, near)
			if cost < least:
				least = cost
				best = [hilt, up, end, d]
	var hilt: Vector3 = best[0]
	var up: Vector3 = best[1]
	fwd = best[3]
	var flat := fwd.cross(up).normalized()
	var at := func(a: float) -> Vector3: return up * cos(a) + fwd * sin(a)           # 刀身的方向
	var end: float = best[2]
	var d := thing("fx_sword", pal, hilt, scale, 0.0)
	var n: Node3D = d["root"]
	var pose := func(a: float):
		if is_instance_valid(n):
			var b: Vector3 = at.call(a)
			n.global_transform = Transform3D(Basis((-b).cross(flat), -b, flat) * scale, hilt + b * long)      # 模型的刀尖在原點、刀柄朝 +Y
	pose.call(-0.25)
	var tw := tween().set_parallel(true)
	_form(d, 0.0, 1.0, 0.14, tw)
	tw.tween_method(pose, -0.25, -0.62, 0.17 / speed).set_ease(Tween.EASE_OUT)      # 往後舉，蓄力
	await tw.finished
	var touch := end
	var far := hilt.distance_to(c)
	for i in 60:                                              # 刀刃揮到哪個角度會碰到身體
		var a := lerpf(-0.6, end, i / 59.0)
		var b: Vector3 = at.call(a)
		var inside := false
		for k in 10:
			inside = inside or (s != null and Space.depth(s, hilt + b * long * (0.4 + 0.6 * k / 9.0)) > 0.05)
		if inside:
			touch = a
			break
	var trail := swoosh(func(t: float) -> Array: return [hilt, hilt + (at.call(lerpf(-0.62, end, t)) as Vector3) * long * 1.02], pal, 0.75)
	var sweep := func(a: float):
		pose.call(a)
		trail.set_shader_parameter("head", inverse_lerp(-0.62, end, a) + 0.01)
	tw = tween()
	tw.tween_method(sweep, -0.62, touch, 0.075 / speed).set_ease(Tween.EASE_IN)
	await tw.finished
	var id := -1
	var hit := c
	if is_instance_valid(body) and is_instance_valid(n):
		var b0: Vector3 = at.call(touch)
		hit = hilt + b0 * far
		n.set_meta("through", body.uid)
		id = body.cut(c, flat, (at.call(touch + PI * 0.5) as Vector3), pal, 0.0, 0.03 + 0.02 * power)
		body.cut_to(id, hit)
		var rest := 0.03 + 0.05 * power
		body.freeze(flat, rest / speed, 0.05 + 0.04 * power)
		_gush(hit, flat, at.call(touch + PI * 0.5), pal, 0.6 * power)
		tw = tween()
		tw.tween_method(sweep, touch, touch + 0.05, rest / speed)
		await tw.finished
	tw = tween()
	tw.tween_method(func(a: float):
		sweep.call(a)
		if is_instance_valid(body) and id >= 0:
			body.cut_to(id, hilt + (at.call(a) as Vector3) * far, 0.09 * power * smoothstep(touch, end, a)), touch + 0.05, end, 0.075 / speed)
	await tw.finished
	tw = tween().set_parallel(true)
	tw.tween_method(func(v: float): trail.set_shader_parameter("erase", v), 0.0, 1.0, 0.24 / speed)
	tw.tween_method(func(v: float): trail.set_shader_parameter("tail", v), 0.6, 0.25, 0.24 / speed)
	_form(d, 1.0, 0.0, 0.30, tw).set_delay(0.16 / speed)
	tw.chain().tween_callback(n.queue_free)
	var tip := hilt + (at.call(end) as Vector3) * long
	crack(Vector3(tip.x, ground, tip.z), fwd, pal, 0.55 + 0.5 * power, 1.2)
	burst(Vector3(tip.x, ground + 0.1, tip.z), "earth", 8, 3.0, 0.18, 0.55, Vector3(0, -7, 0), 55.0)
	_gush(c, flat, (Vector3.DOWN + fwd).normalized(), pal, 0.8 * power)
	if is_instance_valid(body) and id >= 0:
		body.cut_close(id, 0.20 + 0.1 * power, 0.6, speed)
	return hit if s == null else Space.enter(s, from, c)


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
		var near := _around(g, s, 2.8) + [s]              # 目標自己的尾巴也要避開
		var k0: float = (0.62 if g.y <= 0.0 else 0.5) * scale
		for i in 4:                                   # 前後左右斜角各一隻，隔壁的人站得近，手小一點、往前後讓一點
			var least := INF
			var spot := []
			for go in [[38, 1.0], [26, 1.0], [38, 0.8], [52, 0.9], [14, 1.0], [26, 0.75], [64, 0.8], [10, 0.7]]:
				var b: float = -s["yaw"] + deg_to_rad([go[0], -go[0], 180 - go[0], go[0] - 180][i])
				var out := Vector3(sin(b), 0, -cos(b))
				var far := maxf(Space.reach(s, g.y, g.y + 1.0 * scale, b), Space.face(s, g.y, g.y + 2.2 * k0, b, 0.45 * k0)) + 0.30
				if g.y > 0.0:                                 # 站在高台上：手從台面伸出來，不能長在台子外面
					far = minf(far, 1.22)
				var k: float = k0 * go[1]
				var hit := _room(g + out * far + Vector3(0, 0.4 * k, 0), 0.4 * k, near) + _room(g + out * far + Vector3(0, 1.0 * k, 0), 0.45 * k, near) + _room(g + out * far + Vector3(0, 1.6 * k, 0), 0.45 * k, near)
				if hit < least - 0.02:
					least = hit
					spot = [g + out * far, atan2(out.x, out.z) + PI, k]
				if hit <= 0.0:
					break
			spots.append(spot)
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
	var near := _around(pos, who, 3.2).filter(func(o): return o["who"] is int)
	for i in count:
		var s := randf_range(0.45, 0.85) if who == null else randf_range(0.42, 0.62)
		var target := pos + Vector3(randf_range(-spread, spread), s * 0.35, randf_range(-spread, spread))
		var rest := target
		var hop := {}
		if who != null:
			var a0: float = -who["yaw"] + deg_to_rad([0, 180, 32, -148, -32][i % 5] + randf_range(-10, 10))     # 前後兩邊滾：左右站著別人
			var least := INF
			for turn in [0, -18, 18, -36, 36, -54, 54]:        # 會壓到旁邊的人，就換個方向滾
				var a := a0 + deg_to_rad(turn)
				var out := Vector3(sin(a), 0, -cos(a))
				var on := pos + out * Space.width(who, pos.y + 0.6, a) * 0.3
				var top := Vector3(on.x, maxf(Space.crest(who, on.x, on.z, s * 0.45), pos.y) + s * 0.42, on.z)
				var low := pos + out * (Space.reach(who, pos.y, top.y, a) + s * 0.62)
				low.y = Space.floor_at(_solids(), low) + s * 0.36
				var arc := Space.hop(top, low, s * 0.42, who, 0.35)
				var hit := 0.0
				for t in [0.0, 0.25, 0.5, 0.75, 1.0]:
					var p := Space.along(arc, t)
					for o in near:
						hit += clampf(Space.crest(o, p.x, p.z, s * 0.6) - p.y + s * 0.4, 0.0, 0.5)
				if hit < least - 0.02:
					least = hit
					target = top
					rest = low
					hop = arc
				if hit <= 0.0:
					break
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
func beam(from: Vector3, to: Vector3, pal: String, width := 0.12, dur := 0.5, jag := 0.18) -> Node3D:
	var path := Space.route(from, to, width + jag, 0.0, _solids())     # 有人擋著就從上面彎過去，打到表面為止
	from = path["start"]
	to = path["stop"]
	var length := from.distance_to(to) + float(path["rise"])
	if length < 0.05:
		return null
	var n := Node3D.new()
	n.set_meta("fx", "beam")
	root.add_child(n)
	var steps := maxi(int(length / 0.8), 2) if path["rise"] < 0.05 else maxi(int(length / 0.35), 6)
	var pts := [from]
	var all := _solids()
	for i in range(1, steps):
		var base := Space.along(path, float(i) / steps)
		var next := Space.along(path, float(i + 1) / steps)
		var off := Vector3(randf_range(-jag, jag), randf_range(-jag, jag), randf_range(-jag, jag))
		for k in 4:                                              # 歪出去會碰到人，就歪少一點
			if _crowd(base + off, all) + _crowd((base + off + pts[-1]) * 0.5, all) + _crowd((base + off + next) * 0.5, all) <= 0.0:
				break
			off *= 0.4
		pts.append(base + off)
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
	return n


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
		var way := Vector3(to.x - from.x, 0, to.z - from.z).normalized()      # 從朝著目的地的那一面出來，才不會穿過自己的身體
		var off := way * randf_range(0.1, 0.4) + way.cross(Vector3.UP) * randf_range(-0.3, 0.3) + Vector3(0, randf_range(0, 0.6), 0)
		var f := from + off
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
	pos = _keep_on_screen(pos, l.font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size) * l.pixel_size * 0.5 + Vector2(0.1, 0.0), rise)
	l.global_position = pos
	l.scale = Vector3.ONE * 0.4
	var tw := tween().set_parallel(true)
	tw.tween_property(l, "scale", Vector3.ONE, 0.15 / speed).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "global_position", pos + Vector3(0, rise, 0), dur / speed).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(l, "modulate:a", 0.0, 0.3 / speed)
	tw.parallel().tween_property(l, "outline_modulate:a", 0.0, 0.3 / speed)
	tw.chain().tween_callback(l.queue_free)


## 自己的英雄站在畫面左緣、對面的英雄站在上緣，字會被切掉：把它推回畫面裡（half 是字的一半大小，rise 是字會往上飄多高）
func _keep_on_screen(pos: Vector3, half: Vector2, rise: float) -> Vector3:
	var cam := root.get_viewport().get_camera_3d()
	if cam == null or cam.is_position_behind(pos):
		return pos
	var x := cam.unproject_position(pos).x
	var right := cam.global_basis.x
	var per := cam.unproject_position(pos + right).x - x        # 這個深度下，一公尺等於幾個像素
	if per < 1.0:
		return pos
	var w := root.get_viewport().get_visible_rect().size.x
	var lack := maxf(half.x * per + 8.0 - x, 0.0) - maxf(x + half.x * per + 8.0 - w, 0.0)
	pos += right * lack / per
	var top := cam.unproject_position(pos + Vector3(0, rise, 0)).y          # 飄到最高的時候
	var tall := cam.unproject_position(pos).y - top
	if rise > 0.0 and tall > 1.0:
		pos.y -= maxf(half.y * per + 8.0 - top, 0.0) * rise / tall
	return pos

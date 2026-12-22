extends RefCounted
## 3D 特效庫（全部以程式產生）：粒子爆發、投射物、光柱、法陣、衝擊波、浮動數字…
## speed 為動畫速度倍率；所有等待都會除以 speed。

const MF := preload("res://scripts/battle/monster_factory.gd")
const UiTheme := preload("res://scripts/ui/ui_theme.gd")

const CIRCLE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 color : source_color = vec4(1.0, 0.8, 0.3, 1.0);
uniform float alpha = 1.0;
uniform float spin = 0.0;
uniform float glow = 1.6;
float line(float d, float w) { return smoothstep(w, 0.0, abs(d)); }
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) + spin;
	float v = line(r - 0.94, 0.025) + line(r - 0.86, 0.012) + line(r - 0.70, 0.018) + line(r - 0.30, 0.012) * 0.8;
	float seg = fract(a * 24.0 / 6.2831853);
	v += step(0.87, r) * step(r, 0.93) * smoothstep(0.12, 0.0, abs(seg - 0.5) - 0.3) * 0.9;
	float R = 0.70;
	for (int k = 0; k < 6; k++) {
		float ang = float(k) * 2.0943951 + (k >= 3 ? 1.0471976 : 0.0) - spin * 0.6;
		vec2 n = vec2(cos(ang), sin(ang));
		v += line(dot(p, n) - R * 0.5, 0.012) * step(r, R) * 0.9;
	}
	v += smoothstep(0.35, 0.0, r) * 0.25;
	v *= step(r, 1.0);
	ALBEDO = color.rgb * v * glow;
	ALPHA = clamp(v, 0.0, 1.0) * alpha;
}
"""

const FRESNEL_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 color : source_color = vec4(0.4, 0.7, 1.0, 1.0);
uniform float alpha = 1.0;
uniform float power = 2.2;
void fragment() {
	float f = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), power);
	float hex = 0.5 + 0.5 * sin(UV.x * 80.0) * sin(UV.y * 50.0);
	ALBEDO = color.rgb * (f * 2.2 + 0.08 + hex * 0.08);
	ALPHA = clamp(f * 1.4 + 0.05, 0.0, 1.0) * alpha;
}
"""

static var _circle_shader: Shader
static var _fresnel_shader: Shader

var root: Node3D
var speed := 1.0
var shake_request := 0.0


func _init(world_root: Node3D) -> void:
	root = world_root


func wait(t: float) -> void:
	if t <= 0.0:
		return
	await root.get_tree().create_timer(t / speed, false).timeout


func tween() -> Tween:
	return root.create_tween()


func free_later(n: Node, t: float) -> void:
	root.get_tree().create_timer(t / speed + 0.1, false).timeout.connect(n.queue_free)


func shake(amount: float) -> void:
	shake_request = maxf(shake_request, amount)


static func circle_shader() -> Shader:
	if _circle_shader == null:
		_circle_shader = Shader.new()
		_circle_shader.code = CIRCLE_SHADER
	return _circle_shader


static func fresnel_shader() -> Shader:
	if _fresnel_shader == null:
		_fresnel_shader = Shader.new()
		_fresnel_shader.code = FRESNEL_SHADER
	return _fresnel_shader


static func add_mat(color: Color, energy := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	m.albedo_color = Color(color.r * energy, color.g * energy, color.b * energy, color.a)
	m.disable_receive_shadows = true
	return m


# ---------------------------------------------------------------- 粒子

func burst(pos: Vector3, color: Color, amount := 40, vel := 4.0, size := 0.22, life := 0.9,
		gravity := Vector3(0, -5, 0), spread := 180.0, dir := Vector3.UP, radius := 0.15, damping := 1.0) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = maxi(amount, 1)
	p.lifetime = life
	p.local_coords = false
	p.speed_scale = speed
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius
	pm.direction = dir
	pm.spread = spread
	pm.initial_velocity_min = vel * 0.45
	pm.initial_velocity_max = vel
	pm.gravity = gravity
	pm.damping_min = damping
	pm.damping_max = damping * 2.0
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	var ramp := Gradient.new()
	ramp.set_color(0, Color(color.r, color.g, color.b, color.a))
	ramp.add_point(0.6, Color(color.r, color.g, color.b, color.a * 0.6))
	ramp.set_color(ramp.get_point_count() - 1, Color(color.r, color.g, color.b, 0.0))
	var rt := GradientTexture1D.new()
	rt.gradient = ramp
	pm.color_ramp = rt
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0.1))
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
	qm.albedo_texture = MF.dot_texture()
	q.material = qm
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-8, -4, -8), Vector3(16, 14, 16))
	root.add_child(p)
	p.global_position = pos
	p.emitting = true
	free_later(p, life + 0.4)
	return p


func flash_light(pos: Vector3, color: Color, energy := 5.0, rng := 5.0, dur := 0.45) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng
	l.shadow_enabled = false
	root.add_child(l)
	l.global_position = pos
	var tw := tween()
	tw.tween_property(l, "light_energy", 0.0, dur / speed).set_ease(Tween.EASE_OUT)
	tw.tween_callback(l.queue_free)


func shockwave(pos: Vector3, color: Color, radius := 2.0, dur := 0.5, height := 0.05) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = MF.torus(0.85, 1.0)
	var m := add_mat(color, 1.3)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.global_position = pos + Vector3(0, height, 0)
	mi.scale = Vector3(0.1, 0.3, 0.1)
	var tw := tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(radius, 0.3, radius), dur / speed).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(m, "albedo_color:a", 0.0, dur / speed)
	tw.chain().tween_callback(mi.queue_free)


func explosion(pos: Vector3, color: Color, scale := 1.0) -> void:
	burst(pos, color, int(50 * scale), 5.5 * scale, 0.3 * scale, 0.75, Vector3(0, -4, 0))
	burst(pos, color.lerp(Color.WHITE, 0.5), int(14 * scale), 1.6 * scale, 0.9 * scale, 0.45, Vector3(0, 1.5, 0))
	flash_light(pos + Vector3(0, 0.5, 0), color, 7.0 * scale, 5.0 * scale, 0.5)
	shockwave(Vector3(pos.x, 0.02, pos.z), color, 2.2 * scale)
	shake(0.12 * scale)


# ---------------------------------------------------------------- 投射物

## 從 from 飛到 to；await 直到抵達
func projectile(from: Vector3, to: Vector3, color: Color, size := 0.22, dur := 0.45, arc := 0.8, trail := true, core_color := Color.WHITE) -> void:
	var n := Node3D.new()
	root.add_child(n)
	n.global_position = from
	var core := MeshInstance3D.new()
	core.mesh = MF.sphere(size * 0.55, 10)
	core.material_override = add_mat(core_color.lerp(color, 0.3), 3.0)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(core)
	var halo := MeshInstance3D.new()
	halo.mesh = MF.sphere(size, 12)
	halo.material_override = add_mat(Color(color.r, color.g, color.b, 0.55), 1.8)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(halo)
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = 2.5
	l.omni_range = 3.0
	n.add_child(l)
	var tr: GPUParticles3D = null
	if trail:
		tr = MF.particles(n, Color(color.r, color.g, color.b, 0.8), 48, 0.35, Vector3(0, 0.2, 0), 1.0, size * 1.6, Vector3.ZERO, size * 0.4)
		tr.speed_scale = speed
	var tw := tween()
	var mid_arc := arc
	tw.tween_method(func(t: float):
		if is_instance_valid(n):
			n.global_position = from.lerp(to, t) + Vector3(0, sin(t * PI) * mid_arc, 0), 0.0, 1.0, dur / speed).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await tw.finished
	if is_instance_valid(n):
		core.visible = false
		halo.visible = false
		l.visible = false
		if tr != null:
			tr.emitting = false
		free_later(n, 0.5)


## 多發投射物（奧術飛彈等），每發間隔 gap；await 直到最後一發抵達
func volley(from: Vector3, targets: Array, color: Color, gap := 0.12, size := 0.15, dur := 0.4) -> void:
	for i in targets.size():
		var to: Vector3 = targets[i]
		var offset := Vector3(randf_range(-0.6, 0.6), randf_range(0.2, 0.8), randf_range(-0.3, 0.3))
		var last := i == targets.size() - 1
		if last:
			await projectile(from + offset, to, color, size, dur, randf_range(0.6, 1.6))
		else:
			projectile(from + offset, to, color, size, dur, randf_range(0.6, 1.6))
			await wait(gap)


# ---------------------------------------------------------------- 範圍與地面特效

func magic_circle(pos: Vector3, color: Color, radius := 1.2, dur := 1.0, y := 0.04) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(2, 2)
	mi.mesh = q
	var sm := ShaderMaterial.new()
	sm.shader = circle_shader()
	sm.set_shader_parameter("color", color)
	sm.set_shader_parameter("alpha", 0.0)
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.global_position = Vector3(pos.x, y, pos.z)
	mi.scale = Vector3(radius * 0.6, 1, radius * 0.6)
	var tw := tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(radius, 1, radius), dur * 0.3 / speed).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_method(func(v: float): sm.set_shader_parameter("alpha", v), 0.0, 1.0, dur * 0.25 / speed)
	tw.tween_method(func(v: float): sm.set_shader_parameter("spin", v), 0.0, 2.5, dur / speed)
	tw.chain().tween_method(func(v: float): sm.set_shader_parameter("alpha", v), 1.0, 0.0, dur * 0.35 / speed)
	tw.chain().tween_callback(mi.queue_free)
	return mi


func pillar(pos: Vector3, color: Color, radius := 0.7, dur := 1.0, height := 14.0) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = MF.cyl(radius, radius * 0.8, height, 20)
	var m := add_mat(Color(color.r, color.g, color.b, 0.0), 0.9)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.global_position = pos + Vector3(0, height * 0.5, 0)
	mi.scale = Vector3(0.2, 1, 0.2)
	var tw := tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(1, 1, 1), dur * 0.25 / speed).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.45, dur * 0.2 / speed)
	tw.chain().tween_interval(dur * 0.4 / speed)
	tw.chain().tween_property(mi, "scale", Vector3(0.05, 1, 0.05), dur * 0.35 / speed).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(m, "albedo_color:a", 0.0, dur * 0.35 / speed)
	tw.chain().tween_callback(mi.queue_free)
	burst(pos + Vector3(0, 0.3, 0), color.lerp(Color.WHITE, 0.4), 40, 3.0, 0.2, 1.2, Vector3(0, 2.5, 0), 40.0, Vector3.UP, radius)
	flash_light(pos + Vector3(0, 2, 0), color, 6.0, 6.0, dur)


func bubble(pos: Vector3, color: Color, radius := 1.0, dur := 0.9) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = MF.sphere(1.0, 24)
	var sm := ShaderMaterial.new()
	sm.shader = fresnel_shader()
	sm.set_shader_parameter("color", color)
	sm.set_shader_parameter("alpha", 1.0)
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.global_position = pos
	mi.scale = Vector3.ONE * radius * 0.3
	var tw := tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * radius, dur * 0.35 / speed).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.chain().tween_interval(dur * 0.3 / speed)
	tw.chain().tween_method(func(v: float): sm.set_shader_parameter("alpha", v), 1.0, 0.0, dur * 0.35 / speed)
	tw.chain().tween_callback(mi.queue_free)


func tornado(pos: Vector3, color: Color, dur := 1.1, height := 3.0) -> void:
	var n := Node3D.new()
	root.add_child(n)
	n.global_position = pos
	var mats := []
	for i in 6:
		var mi := MeshInstance3D.new()
		var r := 0.25 + i * 0.14
		mi.mesh = MF.torus(r * 0.85, r)
		var m := add_mat(Color(color.r, color.g, color.b, 0.0), 1.5)
		mats.append(m)
		mi.material_override = m
		mi.position = Vector3(0, 0.2 + i * height / 6.0, 0)
		mi.scale = Vector3(1, 0.4, 1)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
	var p := MF.particles(n, Color(color.r, color.g, color.b, 0.7), 60, 0.8, Vector3(0, 3.0, 0), 0.3, 0.2, Vector3.ZERO, 0.8)
	p.speed_scale = speed
	var tw := tween().set_parallel(true)
	for m in mats:
		tw.tween_property(m, "albedo_color:a", 0.6, 0.2 / speed)
	tw.tween_property(n, "rotation:y", TAU * 3.0, dur / speed)
	tw.chain().tween_interval(0.01)
	for m in mats:
		tw.parallel().tween_property(m, "albedo_color:a", 0.0, 0.3 / speed)
	tw.chain().tween_callback(func(): p.emitting = false)
	free_later(n, dur + 0.9)
	await wait(dur * 0.6)


func rock_fall(pos: Vector3, count := 4, spread := 0.7, color := Color(0.55, 0.42, 0.3)) -> void:
	var m := MF.mat(color, 0.0, 0.95)
	for i in count:
		var rock := MeshInstance3D.new()
		var s := randf_range(0.25, 0.5)
		rock.mesh = MF.box(s, s * randf_range(0.7, 1.1), s * randf_range(0.8, 1.2))
		rock.material_override = m
		root.add_child(rock)
		var target := pos + Vector3(randf_range(-spread, spread), s * 0.4, randf_range(-spread, spread))
		rock.global_position = target + Vector3(randf_range(-1, 1), 7.0 + i * 0.7, randf_range(-1, 1))
		rock.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		var tw := tween()
		tw.tween_interval(i * 0.07 / speed)
		tw.tween_property(rock, "global_position", target, 0.38 / speed).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tw.tween_callback(func():
			burst(target, Color(0.7, 0.6, 0.45, 0.8), 18, 2.5, 0.35, 0.7, Vector3(0, -2, 0), 70.0)
			shake(0.08))
		tw.tween_interval(0.5 / speed)
		tw.tween_property(rock, "scale", Vector3.ZERO, 0.3 / speed)
		tw.tween_callback(rock.queue_free)
	await wait(0.38 + count * 0.07)


func wave(from: Vector3, to: Vector3, color: Color, width := 3.0, dur := 0.7) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = MF.box(width, 1.0, 0.35)
	var m := add_mat(Color(color.r, color.g, color.b, 0.55), 1.6)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.global_position = from + Vector3(0, 0.5, 0)
	var flat := Vector3(to.x - from.x, 0, to.z - from.z)
	if flat.length() > 0.01:
		mi.look_at(mi.global_position + flat, Vector3.UP)
	mi.scale = Vector3(0.6, 0.2, 1)
	var p := MF.particles(mi, Color(0.7, 0.9, 1.0, 0.8), 60, 0.6, Vector3(0, 2.0, 0), 0.6, 0.18, Vector3(0, -4, 0), width * 0.4)
	p.speed_scale = speed
	var tw := tween().set_parallel(true)
	tw.tween_property(mi, "global_position", to + Vector3(0, 0.5, 0), dur / speed).set_trans(Tween.TRANS_SINE)
	tw.tween_property(mi, "scale", Vector3(1, 1.4, 1), dur * 0.5 / speed)
	tw.chain().tween_property(m, "albedo_color:a", 0.0, 0.25 / speed)
	tw.chain().tween_callback(func(): p.emitting = false)
	free_later(mi, dur + 0.9)
	await wait(dur)


func cloud(pos: Vector3, color: Color, radius := 1.4, dur := 1.2) -> void:
	var p := GPUParticles3D.new()
	p.amount = 40
	p.lifetime = dur
	p.one_shot = true
	p.explosiveness = 0.6
	p.speed_scale = speed
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius
	pm.direction = Vector3.UP
	pm.spread = 60.0
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 0.8
	pm.gravity = Vector3(0, 0.3, 0)
	pm.scale_min = 1.0
	pm.scale_max = 2.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(color.r, color.g, color.b, 0.0))
	ramp.add_point(0.25, Color(color.r, color.g, color.b, 0.45))
	ramp.set_color(ramp.get_point_count() - 1, Color(color.r * 0.5, color.g * 0.5, color.b * 0.5, 0.0))
	var rt := GradientTexture1D.new()
	rt.gradient = ramp
	pm.color_ramp = rt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.vertex_color_use_as_albedo = true
	qm.albedo_texture = MF.dot_texture()
	q.material = qm
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-6, -2, -6), Vector3(12, 8, 12))
	root.add_child(p)
	p.global_position = pos + Vector3(0, 0.6, 0)
	p.emitting = true
	free_later(p, dur + 0.5)


func beam(from: Vector3, to: Vector3, color: Color, width := 0.12, dur := 0.5) -> void:
	var d := to - from
	var length := d.length()
	if length < 0.01:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = MF.cyl(width, width, 1.0, 10)
	var m := add_mat(Color(color.r, color.g, color.b, 0.9), 2.5)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.global_position = from + d * 0.5
	var up := Vector3.UP if absf(d.normalized().dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	mi.look_at(to, up)
	mi.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	mi.scale = Vector3(1, length, 1)
	var tw := tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(0.05, length, 0.05), dur / speed).set_ease(Tween.EASE_IN)
	tw.tween_property(m, "albedo_color:a", 0.0, dur / speed)
	tw.chain().tween_callback(mi.queue_free)


## 從 from 吸取靈魂到 to
func soul_stream(from: Vector3, to: Vector3, color: Color, count := 6, dur := 0.7) -> void:
	for i in count:
		var last := i == count - 1
		var f := from + Vector3(randf_range(-0.3, 0.3), randf_range(0, 0.6), randf_range(-0.3, 0.3))
		if last:
			await projectile(f, to, color, 0.12, dur, randf_range(0.5, 1.5), true, Color(0.9, 0.85, 1.0))
		else:
			projectile(f, to, color, 0.12, dur, randf_range(0.5, 1.5), true, Color(0.9, 0.85, 1.0))
			await wait(0.06)


func spiral(pos: Vector3, color: Color, height := 2.2, dur := 1.0, radius := 0.6) -> void:
	var n := Node3D.new()
	root.add_child(n)
	n.global_position = pos
	for i in 3:
		var arm := Node3D.new()
		n.add_child(arm)
		arm.rotation.y = TAU * i / 3.0
		var spark := MeshInstance3D.new()
		spark.mesh = MF.sphere(0.07, 8)
		spark.material_override = add_mat(color, 3.0)
		spark.position = Vector3(radius, 0, 0)
		arm.add_child(spark)
		var tr := MF.particles(spark, Color(color.r, color.g, color.b, 0.8), 24, 0.4, Vector3.ZERO, 1.0, 0.14, Vector3.ZERO, 0.02)
		tr.speed_scale = speed
	var tw := tween().set_parallel(true)
	tw.tween_property(n, "rotation:y", TAU * 2.0, dur / speed)
	tw.tween_property(n, "position:y", pos.y + height, dur / speed).set_ease(Tween.EASE_OUT)
	tw.tween_property(n, "scale", Vector3(0.3, 1, 0.3), dur / speed).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(func():
		for arm in n.get_children():
			for c in arm.get_children():
				c.visible = false)
	free_later(n, dur + 0.6)


# ---------------------------------------------------------------- 文字

func floating_text(pos: Vector3, text: String, color: Color, size := 72, rise := 1.3, dur := 1.1) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = UiTheme.font(900)
	l.font_size = size
	l.outline_size = 14
	l.modulate = color
	l.outline_modulate = Color(0.05, 0.02, 0.05, 1.0)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = false
	l.pixel_size = 0.0075
	l.render_priority = 10
	l.outline_render_priority = 9
	root.add_child(l)
	l.global_position = pos
	l.scale = Vector3.ONE * 0.4
	var tw := tween().set_parallel(true)
	tw.tween_property(l, "scale", Vector3.ONE, 0.15 / speed).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "global_position", pos + Vector3(0, rise, 0), dur / speed).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(l, "modulate:a", 0.0, 0.3 / speed)
	tw.parallel().tween_property(l, "outline_modulate:a", 0.0, 0.3 / speed)
	tw.chain().tween_callback(l.queue_free)

extends Node3D
## 角色召喚的舞台：夜裡的學院大廳。中央石台上攤著一本大課本，十五幅肖像浮在空中；抽到的英雄從書頁裡站起來。
## 抽卡的舞台（pack_stage.gd）也是從這裡長出來的，史詩與傳說卡走同一套召喚。
## 演出隨時可以跳過：每一段都能直接擺成結束時的樣子（_pose）。

const Arena := preload("res://scripts/battle/arena.gd")
const Hall := preload("res://scripts/battle/hall.gd")
const VFX := preload("res://scripts/battle/vfx.gd")
const ModelLib := preload("res://scripts/battle/model_lib.gd")
const CreatureAnim := preload("res://scripts/battle/creature_anim.gd")
const HeroPool := preload("res://scripts/core/hero_pool.gd")
const Ink := preload("res://scripts/battle/ink.gd")
const UiTheme := preload("res://scripts/ui/ui_theme.gd")
const GALLERY := preload("res://shaders/gallery.gdshader")
const RUNE := preload("res://shaders/rune.gdshader")
const PageBook := preload("res://scripts/summon/page_book.gd")

const NIGHT := Color("0f0f24")
const PAL := {"rare": "arcane", "epic": "epic", "legendary": "holy"}       # 稀有度 → 魔力的顏色
const TOP := 0.42                                                           # 石台頂面的高度
const PAGE := TOP + 0.34                                                    # 站在書上的高度
const HOME := [Vector3(0, 3.0, 11.2), Vector3(0, 2.55, -1.0), 40.0]
const CHARGE := [Vector3(0, 2.9, 6.3), Vector3(0, 1.45, 0), 42.0]
const OVER := [Vector3(0, 4.7, 3.55), Vector3(0, PAGE, 0.18), 42.0]             # 俯視跨頁的插圖
const CLOCK := [Color("3a2f3c"), Color("5d4b45"), Color("a8875a")]             # 平常的星盤：暗暗的舊黃銅
const FEET := [Vector3(1.35, 0.95, 3.3), Vector3(0.1, 1.15, 0), 36.0]
const FULL := [Vector3(0.75, 1.95, 6.4), Vector3(0.05, 2.02, 0), 32.0]
const GROUP := [Vector3(0, 2.1, 9.0), Vector3(0, 2.0, 0), 36.0]

signal arrived                       # 英雄站定（或跳過）：可以顯示名牌了
signal flash(color: Color, strength: float)

var vfx
var cam: Camera3D
var t := 0.0
var speed := 1.0
var playing := false
var frames := {}                     # 英雄 → {root, mat, base, label}
var actors: Array = []               # 台上的英雄 [{root, mats, anim, id}]
var halos: Array = []                # 立在英雄背後的法陣
var glow: Node3D = null              # 英雄身邊持續飄起的光點
var _serial := 0
var _now := {}                       # 正在演的那一抽
var _cam := HOME.duplicate()
var _cam_tw: Tween = null
var _shift := 0.0                    # 主體往左讓出多少，留位置給名牌
var _shift_goal := 0.0
var _book: Dictionary
var pages                            # 會翻的書頁（page_book.gd）
var _idle := 1.6
var _moon: DirectionalLight3D
var _lamp: OmniLight3D
var _dark := 0.0
var _dark_goal := 0.0
var _tone := Color(1.0, 0.86, 0.66)
var _tone_goal := Color(1.0, 0.86, 0.66)
var _clock: Array = CLOCK.duplicate()
var _clock_goal: Array = CLOCK
var _ring: Array = []                # 石台周圍一直在轉的法陣


func _ready() -> void:
	RenderingServer.global_shader_parameter_set("paper_color", NIGHT.srgb_to_linear())      # 全域顏色不會自動換算，要給線性值
	RenderingServer.global_shader_parameter_set("ambient_color", Color(0.29, 0.28, 0.42))
	var we := WorldEnvironment.new()
	var e: Environment = Arena.make_environment()
	e.background_color = NIGHT
	e.glow_intensity = 0.7
	e.glow_hdr_threshold = 0.72
	we.environment = e
	add_child(we)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.96, 0.90, 0.92)
	moon.light_energy = 0.70
	moon.shadow_enabled = true
	moon.shadow_blur = 0.6
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	moon.directional_shadow_max_distance = 30.0
	moon.rotation_degrees = Vector3(-44, -36, 0)
	add_child(moon)
	_moon = moon
	var lamp := OmniLight3D.new()                        # 書頁往上照的光
	lamp.light_color = Color(1.0, 0.86, 0.66)
	lamp.light_energy = 0.9
	lamp.omni_range = 6.0
	lamp.position = Vector3(0.8, 2.6, 2.6)
	add_child(lamp)
	_lamp = lamp
	vfx = VFX.new(self)
	_build_hall()
	_build_book()
	_build_gallery()
	VFX.ambient(self, "holy", 60, 7.0, Vector3(0.05, 0.16, 0.03), 0.05, Vector3.ZERO, 7.5, VFX.STAR, 0.9).position = Vector3(0, 3.5, -1.5)
	VFX.ambient(self, "arcane", 18, 2.6, Vector3(0, 0.9, 0), 0.09, Vector3.ZERO, 1.6, VFX.STAR).position = Vector3(0, PAGE, 0)
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true
	_process(0.0)


func _exit_tree() -> void:
	for k in ["paper_color", "ambient_color", "paper_fade"]:
		RenderingServer.global_shader_parameter_set(k, ProjectSettings.get_setting("shader_globals/" + k)["value"])


# ---------------------------------------------------------------- 場景

func _build_hall() -> void:
	Hall.stone_floor(self, 6.4)
	Hall.prop(self, "dais", Vector3.ZERO, PI / 8, Vector3(2.15, TOP, 2.15))
	for i in 4:
		var z := 1.5 - i * 4.6
		for sx in [-1.0, 1.0]:
			Hall.prop(self, "pillar", Vector3(sx * 9.6, 0, z), sx * PI / 2, Vector3.ONE * 1.7)
			if i > 0:
				Hall.banner(self, Vector3(sx * 9.3, 8.2, z + 2.3), sx * PI / 2, Vector2(2.3, 6.2))
		Hall.prop(self, "nave_arch", Vector3(0, 0.0, z), 0.0, Vector3(1.77, 1.7, 1.7))
	for p in [[-4.9, 1.4], [4.9, 1.4], [-6.4, -3.4], [6.4, -3.4]]:
		Hall.prop(self, "lamp", Vector3(p[0], 0, p[1]), 0.0, Vector3.ONE * 0.85)
	var clock := _circle(9.5, "holy")                       # 夜空裡的大星盤
	clock["node"].rotation.x = PI / 2
	clock["node"].position = Vector3(0, 7.2, -15.0)
	_ring.append(clock)
	_build_stars()
	for i in 3:                                            # 石台外的三圈法陣，慢慢地各轉各的
		var d := _circle([3.6, 4.6, 6.2][i], ["arcane", "holy", "arcane"][i])
		d["node"].position = Vector3(0, 0.03 + i * 0.004, 0)
		d["rate"] = [0.16, -0.10, 0.06][i]
		_ring.append(d)


func _build_stars() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var q := QuadMesh.new()
	q.size = Vector2(0.16, 0.16)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = preload("res://assets/textures/ui_star.png")
	q.material = m
	mm.mesh = q
	mm.instance_count = 260
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for i in mm.instance_count:
		var p := Vector3(rng.randf_range(-30, 30), 1.0 + 19.0 * sqrt(rng.randf()), -24.0 + rng.randf_range(-2, 2))
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * (0.5 + pow(rng.randf(), 4.0) * 2.6)), p))
		mm.set_instance_color(i, Color("fff0c8").lerp(Color("a8c8ff"), rng.randf()) * rng.randf_range(0.45, 1.0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _circle(radius: float, pal: String) -> Dictionary:
	var mi := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(2, 2) * radius
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = RUNE
	Ink.tones(m, pal)
	m.set_shader_parameter("style", 0)
	m.set_shader_parameter("draw", 1.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return {"node": mi, "mat": m, "rate": 0.1, "spin": randf() * 6.0}


func _build_book() -> void:
	_book = ModelLib.make("grimoire", "arcane", 1.6)
	add_child(_book["root"])
	_book["root"].position = Vector3(0, TOP, 0.25)
	_book["root"].scale = Vector3(4.7, 3.4, 4.7)
	_book["root"].rotation.y = PI
	(_book["mesh"] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF      # 薄薄的書頁會把影子投在自己身上
	pages = PageBook.new()
	pages.position = Vector3(0, TOP, 0.25)
	add_child(pages)


## 肖像掛在半空中的兩道弧線上
func _build_gallery() -> void:
	var ids: Array = HeroPool.heroes(CardDB)
	var top := ids.size() / 2
	for i in ids.size():
		var up := i < top
		var n := top if up else ids.size() - top
		var k := (i if up else i - top) - (n - 1) * 0.5
		var a := k * (0.222 if up else 0.222)
		var r := 11.2 if up else 10.2
		var pos := Vector3(sin(a) * r, 5.85 if up else 3.70, 4.6 - cos(a) * r)
		var root := Node3D.new()
		add_child(root)
		root.position = pos
		root.rotation.y = PI - a * 0.85
		Hall.prop(root, "portrait_frame", Vector3.ZERO, 0.0, Vector3.ONE * 1.06, 1.3)
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(176.0 / 112.0, 1.0) * 1.06
		mi.mesh = q
		mi.position = Vector3(0, 0, -0.03)
		mi.rotation.y = PI
		var m := ShaderMaterial.new()
		m.shader = GALLERY
		m.set_shader_parameter("tex", Portraits.get_portrait(ids[i]))
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		var l := Label3D.new()
		l.text = CardDB.hero_name(ids[i])
		l.font = UiTheme.font(800, true)
		l.font_size = 52
		l.pixel_size = 0.0042
		l.outline_size = 14
		l.outline_modulate = Color(NIGHT, 0.9)
		l.position = Vector3(0, -0.86, -0.08)
		l.rotation.y = PI
		root.add_child(l)
		frames[ids[i]] = {"root": root, "mat": m, "base": pos, "label": l, "ph": randf() * TAU}


## 依擁有的英雄更新肖像
func show_owned(owned: Array) -> void:
	for id in frames:
		_set_met(id, 1.0 if id in owned else 0.0)
	pages.library = frames.keys().map(func(id): return {"tex": Portraits.get_portrait(id), "tone": 0.6 if id in owned else 0.0})
	pages.fill()


func _set_met(id: String, v: float) -> void:
	var f: Dictionary = frames[id]
	(f["mat"] as ShaderMaterial).set_shader_parameter("met", v)
	(f["label"] as Label3D).modulate = Color("8c84a8").lerp(Color("f4e2b4"), v)


# ---------------------------------------------------------------- 每格

func _process(delta: float) -> void:
	t += delta
	_apply_mood(delta)
	for r in _ring + halos:
		r["spin"] += delta * r["rate"] * (1.0 + pages.rate * 0.28)
		(r["mat"] as ShaderMaterial).set_shader_parameter("spin", r["spin"])
	for id in frames:
		var f: Dictionary = frames[id]
		f["root"].position = f["base"] + Vector3(0, sin(t * 0.6 + f["ph"]) * 0.07, 0)
		f["root"].rotation.z = sin(t * 0.45 + f["ph"] * 1.7) * 0.014
	_idle_pages(delta)
	_shift = lerpf(_shift, _shift_goal, minf(delta * 4.0, 1.0))
	var sway := Vector3(sin(t * 0.23) * 0.10, sin(t * 0.31) * 0.05, 0)
	var q: float = vfx.shake_request
	vfx.shake_request = move_toward(q, 0.0, delta * 0.55)
	cam.position = _cam[0] + sway + Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * q * 0.35
	cam.fov = _cam[2]
	cam.look_at(_cam[1], Vector3.UP)
	cam.h_offset = _shift


## 沒人站在書上時，書頁偶爾自己翻一頁
func _idle_pages(delta: float) -> void:
	if playing or not actors.is_empty() or pages.rate_goal > 0.0 or pages.busy():
		return
	_idle -= delta
	if _idle <= 0.0:
		_idle = randf_range(2.2, 4.2)
		pages.turn_page(1.7, -9.0)


## 大廳的氣氛：dark 越大，遠處越沉進夜裡，只剩書和星盤亮著 pal 的顏色
func mood(dark: float, pal := "") -> void:
	_dark_goal = dark
	_tone_goal = Color(1.0, 0.86, 0.66) if pal == "" else Ink.PALETTES[pal][2]
	_clock_goal = CLOCK if pal == "" else [Ink.PALETTES[pal][0], Ink.PALETTES[pal][1], Ink.PALETTES[pal][2]]


func _apply_mood(delta: float) -> void:
	var k := minf(delta * 3.2, 1.0)
	_dark = lerpf(_dark, _dark_goal, k)
	_tone = _tone.lerp(_tone_goal, k)
	RenderingServer.global_shader_parameter_set("paper_fade", Vector2(15, 30).lerp(Vector2(4.5, 15), _dark))
	_moon.light_energy = lerpf(0.70, 0.40, _dark)
	_lamp.light_color = _tone
	_lamp.light_energy = lerpf(0.9, 1.35, _dark)
	var m: ShaderMaterial = _ring[0]["mat"]
	_ring[0]["rate"] = lerpf(0.03, 0.30, _dark)
	for i in 3:
		_clock[i] = (_clock[i] as Color).lerp(_clock_goal[i], k)
		m.set_shader_parameter(["deep", "mid", "bright"][i], _clock[i])


func _move(to: Array, dur: float, ease_ := Tween.EASE_IN_OUT, trans := Tween.TRANS_SINE) -> void:
	if _cam_tw != null:
		_cam_tw.kill()
	if dur <= 0.0:
		_cam = to.duplicate()
		return
	var a := _cam.duplicate()
	_cam_tw = create_tween()
	_cam_tw.tween_method(func(k: float): _cam = [a[0].lerp(to[0], k), a[1].lerp(to[1], k), lerpf(a[2], to[2], k)], 0.0, 1.0, dur / speed).set_ease(ease_).set_trans(trans)


func _wait(sec: float, me: int) -> bool:
	await get_tree().create_timer(sec / speed).timeout
	return is_inside_tree() and me == _serial


# ---------------------------------------------------------------- 英雄

func _spawn(id: String, pos: Vector3, yaw := 0.0, scl := 1.0) -> Dictionary:
	var pal: String = Ink.palette_of(str(CardDB.heroes[id]["faction"]), "")
	var d := ModelLib.make(id, pal, 2.0)
	var n: Node3D = d["root"]
	add_child(n)
	n.position = pos
	n.scale = Vector3.ONE * scl
	n.rotation.y = PI + yaw
	var an := CreatureAnim.new()
	n.add_child(an)
	an.setup(d)
	var a := {"root": n, "mats": d["mats"], "anim": an, "id": id, "height": float(d["height"]) * scl}
	actors.append(a)
	return a


func _form(a: Dictionary, from: float, to: float, dur: float) -> Tween:
	var mats: Array = a["mats"]
	ModelLib.set_param(mats, "form", from)
	var tw: Tween = a["root"].create_tween()
	tw.tween_method(func(v: float): ModelLib.set_param(mats, "form", v), from, to, dur / speed)
	return tw


## 台上的人散成墨點，回到書頁裡
func _dismiss() -> void:
	for a in actors:
		if is_instance_valid(a["root"]):
			_form(a, 1.0, 0.0, 0.45).tween_callback(a["root"].queue_free)
			if a["anim"] == null:                         # 畫框：順便沉回書裡
				a["root"].create_tween().tween_property(a["root"], "scale", Vector3.ONE * 0.01, 0.45 / speed).set_ease(Tween.EASE_IN)
	actors.clear()
	for h in halos:
		var m: ShaderMaterial = h["mat"]
		var tw: Tween = h["node"].create_tween()
		tw.tween_method(func(v: float): m.set_shader_parameter("erase", v), 0.0, 1.0, 0.4 / speed)
		tw.tween_callback(h["node"].queue_free)
	halos.clear()
	if glow != null:
		for p in glow.get_children():
			p.emitting = false
		vfx.free_later(glow, 2.0)
		glow = null


func _clear_now() -> void:
	for a in actors:
		if is_instance_valid(a["root"]):
			a["root"].queue_free()
	actors.clear()
	for h in halos:
		h["node"].queue_free()
	halos.clear()
	if glow != null:
		glow.queue_free()
		glow = null


## 立在英雄背後的法陣。傳說有大小兩圈
func _raise_halos(rarity: String, dur: float) -> void:
	var pal: String = PAL[rarity]
	var sizes: Array = {"rare": [1.55], "epic": [1.75, 1.05], "legendary": [2.25, 1.55, 0.95]}[rarity]
	for i in sizes.size():
		var h := _circle(sizes[i], pal)
		h["node"].rotation.x = PI / 2
		h["node"].position = Vector3(0, PAGE + 1.45, -0.75 - i * 0.12)
		h["rate"] = [0.35, -0.55, 0.8][i]
		var m: ShaderMaterial = h["mat"]
		if dur > 0.0:
			m.set_shader_parameter("draw", 0.0)
			h["node"].create_tween().tween_method(func(v: float): m.set_shader_parameter("draw", v), 0.0, 1.0, dur / speed).set_delay(i * 0.18 / speed)
		halos.append(h)


func _raise_glow(rarity: String) -> void:
	glow = Node3D.new()
	add_child(glow)
	glow.position = Vector3(0, PAGE, 0)
	var many: int = {"rare": 16, "epic": 26, "legendary": 44}[rarity]
	VFX.ambient(glow, PAL[rarity], many, 2.4, Vector3(0, 1.3, 0), 0.13, Vector3.ZERO, 1.3, VFX.STAR)
	if rarity == "legendary":
		VFX.ambient(glow, "holy", 16, 4.0, Vector3(0.1, -0.7, 0), 0.17, Vector3.ZERO, 2.2, VFX.FEATHER).position.y = 3.6


# ---------------------------------------------------------------- 召喚

## 演出一次召喚。long：這一輪的第一抽，蓄力久一點
func summon(r: Dictionary, long := true) -> void:
	_serial += 1
	var me := _serial
	playing = true
	_now = r
	_dismiss()
	_shift_goal = 0.0
	var rar := str(r["rarity"])
	var pal: String = PAL[rar]
	# 一、蓄力：大廳暗下來，書頁狂翻，還沒遇見的肖像把光送進書裡
	_move(CHARGE, 1.3 if long else 0.55)
	mood(1.0, "arcane")
	pages.speed = speed
	pages.clear_spread(0.0)
	pages.rate_goal = 8.0
	pages.glow(Ink.PALETTES["arcane"][2], 0.75)
	Sfx.play("summon_rise" if long else "arcane", 0.0 if long else -3.0, 1.0, 0.0)
	var book := Vector3(0, PAGE + 0.1, 0)
	_streams(9 if long else 4, book, me)
	if not await _wait(1.45 if long else 0.70, me):
		return
	# 二、停在那一頁：跨頁的插圖用光描出來。史詩和傳說會一級一級變色
	pages.hush()
	_move(OVER, 0.75)
	if not await _wait(0.42, me):
		return
	while pages.busy():
		await get_tree().process_frame
		if me != _serial or not is_inside_tree():
			return
	pages.show_spread(Portraits.get_portrait(str(r["id"])), Ink.PALETTES["arcane"][2], 0.75)
	Sfx.play("arcane", -4.0, 1.25)
	if not await _wait(0.80 if long or rar != "rare" else 0.62, me):
		return
	for step in ({"rare": [], "epic": ["epic"], "legendary": ["epic", "holy"]}[rar] as Array):
		_step_up(step)
		if not await _wait(0.50, me):
			return
	# 三、光從書頁裡衝出來
	_move([Vector3(0, 1.7, 7.4), Vector3(0, 1.9, 0), 44.0], 0.32, Tween.EASE_IN)
	pages.glow(Ink.PALETTES[pal][2], 1.6)
	if not await _wait(0.30, me):
		return
	_impact(rar, book)
	pages.empty_spread(1.3)
	pages.glow(Ink.PALETTES[pal][2], 0.30)
	mood(0.75, pal)
	# 四、從書頁裡站起來：先是發光的輪廓，再長出顏色
	var a := _spawn(str(r["id"]), Vector3(0, PAGE, 0), 0.0)
	ModelLib.set_param(a["mats"], "form_color", Ink.PALETTES[pal][2])
	ModelLib.set_param(a["mats"], "form", 0.0)
	if not await _wait(0.62, me):
		return
	_move(FEET, 0.0)
	_form(a, 0.05, 1.0, 1.5)
	_raise_halos(rar, 0.9)
	_raise_glow(rar)
	_move([Vector3(0.95, 2.55, 3.5), Vector3(0.05, 2.62, 0), 34.0], 1.45)
	vfx.spiral(Vector3(0, PAGE, 0), pal, 2.4, 1.3, 1.0)
	if not await _wait(1.35, me):
		return
	# 五、退後，照出全身和派系的招牌
	mood(0.5, pal)
	_shift_goal = 1.35
	_move(FULL, 0.7, Tween.EASE_OUT, Tween.TRANS_CUBIC)
	if a["anim"] != null:
		a["anim"].play("cast", 1.2)
	_flourish(str(CardDB.card(str(r["id"]))["faction"]), rar)
	Sfx.play("reveal_legendary" if rar == "legendary" else "reveal_rare", 0.0, 1.0, 0.0)
	if r["new"]:
		_unveil(str(r["id"]))
	if not await _wait(0.45, me):
		return
	_done()


## 稀有度往上跳一級：插圖、書溝的光、星盤一起換顏色
func _step_up(pal: String) -> void:
	var c := Vector3(0, PAGE + 0.15, 0.2)
	var gold := pal == "holy"
	pages.tint_spread(Ink.PALETTES[pal][2], 0.2)
	pages.glow(Ink.PALETTES[pal][2], 1.0 if gold else 0.85)
	mood(1.0, pal)
	vfx.shockwave(c, pal, 3.4 if gold else 2.6, 0.6)
	vfx.burst(c, pal, 60 if gold else 36, 4.6, 0.20, 1.0, Vector3(0, 1.2, 0), 70.0, Vector3.UP, 1.3, VFX.STAR)
	vfx.shake(0.16 if gold else 0.10)
	flash.emit(Ink.PALETTES[pal][2], 0.34 if gold else 0.26)
	Sfx.play("reveal_rare", -2.0, 1.3 if gold else 1.0)


func _streams(n: int, to: Vector3, me: int) -> void:
	var ids := frames.keys()
	ids.shuffle()
	for i in n:
		if me != _serial or not is_inside_tree():
			return
		var f: Dictionary = frames[ids[i % ids.size()]]
		vfx.projectile(f["root"].position + Vector3(0, 0, 0.2), to, ["arcane", "holy", "epic"][i % 3], 0.13, 0.75, randf_range(0.6, 1.6))
		await get_tree().create_timer(0.11 / speed).timeout


func _impact(rar: String, at: Vector3) -> void:
	var pal: String = PAL[rar]
	var big: float = {"rare": 1.0, "epic": 1.35, "legendary": 1.8}[rar]
	flash.emit(Ink.PALETTES[pal][3], 0.55 + 0.2 * big)
	Sfx.play("summon_land", 0.0, {"rare": 1.12, "epic": 1.0, "legendary": 0.88}[rar], 0.0)
	vfx.pillar(at, pal, 0.62 * big, 0.95, 13.0)
	vfx.explosion(at + Vector3(0, 0.3, 0), pal, 0.95 * big)
	vfx.burst(at, pal, int(46 * big), 7.0 * big, 0.26, 1.3, Vector3(0, -4, 0), 80.0, Vector3.UP, 0.6, VFX.STAR)
	for i in 7:                                            # 被震起來的書頁
		var ang := TAU * i / 7.0 + randf() * 0.5
		_loose_page(at, Vector3(cos(ang) * 2.4, randf_range(1.8, 3.6), sin(ang) * 2.0))
	vfx.shockwave(Vector3(0, 0.05, 0), pal, 5.5 * big, 0.8)
	vfx.shake(0.35 * big)
	if rar == "legendary":
		for s in [-1.0, 1.0]:
			vfx.pillar(Vector3(s * 3.6, 0.05, -1.4), pal, 0.35, 1.6, 12.0)
			vfx.pillar(Vector3(s * 5.6, 0.05, -2.6), pal, 0.28, 1.8, 12.0)


func _loose_page(from: Vector3, out: Vector3) -> void:
	var d: Dictionary = vfx.thing("pl_page", "paper", from, 0.55)
	var n: Node3D = d["root"]
	n.rotation = Vector3(randf() * 6.0, randf() * 6.0, randf() * 6.0)
	var spin := n.rotation + Vector3(randf_range(-4, 4), randf_range(-3, 3), randf_range(-4, 4))
	var mats: Array = d["mats"]
	var tw := n.create_tween().set_parallel(true)
	tw.tween_method(func(k: float): n.position = from + Vector3(out.x * sqrt(k), out.y * sin(k * 2.4), out.z * sqrt(k)), 0.0, 1.0, 2.2 / speed)
	tw.tween_property(n, "rotation", spin, 2.2 / speed)
	tw.tween_method(func(v: float): ModelLib.set_param(mats, "form", v), 1.0, 0.0, 0.6 / speed).set_delay(1.6 / speed)
	tw.chain().tween_callback(n.queue_free)


## 各派系的招牌動靜。都放在英雄背後或兩側，不擋臉
func _flourish(faction: String, rar: String) -> void:
	var c := Vector3(0, PAGE, 0)
	match faction:
		"elemental":
			for i in 4:
				var a := PI * (0.12 + 0.76 * i / 3.0)
				vfx.explosion(c + Vector3(cos(a) * 1.9, 0.5 + sin(a) * 0.9, -0.9), ["fire", "water", "wind", "wood"][i], 0.65)
			vfx.vine(c + Vector3(-1.3, 0, -0.5), "wood", 2.4, 1.6)
			vfx.tornado(c + Vector3(1.4, 0, -0.9), "wind", 1.6, 3.0)
		"warlock":
			for s in [-1.0, 1.0]:
				vfx.shadow_hand(Vector3(s * 1.75, 0, -0.9), "warlock", 1.5)
			vfx.cloud(c + Vector3(0, 0.6, -1.0), "warlock", 1.6, 1.6, true)
		"holy":
			vfx.wings(c + Vector3(0, 0.7, -0.4), "holy", 0.0, 1.1, 2.0)
			for s in [-1.0, 1.0]:
				vfx.sword_fall(Vector3(s * 1.9, 0.1, -0.9), "holy", 1.2)
		"arcane":
			for i in 6:
				var a := PI * i / 5.0
				vfx.projectile(c + Vector3(0, 1.4, -0.8), c + Vector3(cos(a) * 4.2, 1.2 + sin(a) * 3.0, -2.4), "arcane", 0.2, 0.6, 0.2, "fx_dart")
			vfx.explosion(c + Vector3(0, 1.3, -1.2), "arcane", 1.1)
		"plague":
			vfx.cloud(c + Vector3(-1.5, 0.5, -0.8), "plague", 1.4, 2.0, true)
			vfx.cloud(c + Vector3(1.5, 0.5, -0.8), "plague", 1.4, 2.0)
			vfx.burst(c + Vector3(0, 0.3, -0.6), "plague", 40, 3.6, 0.24, 1.4, Vector3(0, 1.0, 0))
		"trickster":
			vfx.card_shower(c + Vector3(0, 0.2, -0.5), "trickster", 12, 2.8)
			vfx.burst(c + Vector3(0, 1.0, -0.6), "trickster", 40, 5.0, 0.2, 1.1, Vector3(0, -3, 0), 180.0, Vector3.UP, 0.3, VFX.STAR)
		"dream":
			vfx.bubble(c + Vector3(0, 1.2, 0), "dream", 1.9, 2.2)
			vfx.apparition("pl_moon", "dream", c + Vector3(-1.7, 1.6, -0.9), 1.3, 2.2)
			vfx.apparition("pl_rose", "dream", c + Vector3(1.6, 0.3, -0.7), 1.3, 2.2)
		"fallen":
			for i in 5:
				var a := PI * (0.1 + 0.8 * i / 4.0)
				vfx.projectile(Vector3(cos(a) * 3.4, 0.1, -sin(a) * 1.8), c + Vector3(cos(a) * 1.1, 2.2, -0.8), "fallen", 0.22, 0.9, 0.8)
			for s in [-1.0, 1.0]:
				vfx.apparition("soul_footman", "fallen", Vector3(s * 1.8, 0.2, -1.1), 0.95, 2.4, PI)
	if rar == "legendary" and faction != "holy":
		vfx.wings(c + Vector3(0, 0.7, -0.55), "holy", 0.0, 1.15, 1.9)


## 肖像上色
func _unveil(id: String) -> void:
	if not frames.has(id):
		return
	var f: Dictionary = frames[id]
	vfx.burst(f["root"].position + Vector3(0, 0, 0.3), "holy", 30, 2.6, 0.18, 1.2, Vector3(0, -1, 0), 180.0, Vector3.UP, 0.6, VFX.STAR)
	create_tween().tween_method(func(v: float): _set_met(id, v), 0.0, 1.0, 1.4 / speed)


## 跳過：直接擺成結束的樣子
func skip() -> void:
	if not playing:
		return
	_serial += 1
	_clear_now()
	pages.still()
	pages.clear_spread(0.0)
	pages.glow(Ink.PALETTES[PAL[str(_now["rarity"])]][2], 0.30)
	mood(0.5, PAL[str(_now["rarity"])])
	_spawn(str(_now["id"]), Vector3(0, PAGE, 0))
	_raise_halos(str(_now["rarity"]), 0.0)
	_raise_glow(str(_now["rarity"]))
	if _now["new"] and frames.has(str(_now["id"])):
		_set_met(str(_now["id"]), 1.0)
	_shift_goal = 1.35
	_shift = 1.35
	_move(FULL, 0.0)
	Sfx.play("reveal_legendary" if _now["rarity"] == "legendary" else "reveal_rare", 0.0, 1.0, 0.0)
	_done()


func _done() -> void:
	playing = false
	arrived.emit()


## 連抽結束：這一輪的英雄一起站上台。回傳每個人頭頂的位置
func group(list: Array) -> void:
	_serial += 1
	_clear_now()
	playing = false
	_shift_goal = 0.0
	_shift = 0.0
	pages.still()
	pages.clear_spread(0.0)
	var best := "rare"
	for i in list.size():
		var k := i - (list.size() - 1) * 0.5
		var pos := Vector3(k * 1.52, TOP + 0.02, 0.9 - absf(k) * 0.32)
		if absf(k) < 1.3:
			pos.y = PAGE
		elif absf(k) > 1.7:                                 # 站到石台的下一階
			pos.y = TOP * 0.5 + 0.02
		var a := _spawn(str(list[i]["id"]), pos, k * 0.10)
		ModelLib.set_param(a["mats"], "form_color", Ink.PALETTES[PAL[list[i]["rarity"]]][2])
		_form(a, 0.0, 1.0, 0.8).set_speed_scale(1.0)
		vfx.pillar(pos, PAL[list[i]["rarity"]], 0.42, 0.9, 9.0)
		if HeroPool.ORDER.find(str(list[i]["rarity"])) > HeroPool.ORDER.find(best):
			best = str(list[i]["rarity"])
		if list[i]["new"]:
			_set_met(str(list[i]["id"]), 1.0)
	_raise_halos(best, 0.8)
	for h in halos:
		h["node"].position.y += 0.5
		h["node"].position.z -= 0.6
		h["node"].scale = Vector3.ONE * 1.25
	_raise_glow(best)
	mood(0.45, PAL[best])
	pages.glow(Ink.PALETTES[PAL[best]][2], 0.35)
	_move([GROUP[0] + Vector3(0, 0.6, 1.8), GROUP[1], GROUP[2]], 0.0)
	_move(GROUP, 1.6, Tween.EASE_OUT, Tween.TRANS_CUBIC)
	Sfx.play("summon_land", -3.0, 1.0, 0.0)
	flash.emit(Ink.PALETTES[PAL[best]][3], 0.6)


## 回到大廳全景
func home() -> void:
	_serial += 1
	playing = false
	_dismiss()
	_shift_goal = 0.0
	calm()
	_move(HOME, 1.0)


## 大廳恢復平靜，書頁停下來
func calm() -> void:
	mood(0.0)
	pages.speed = 1.0
	pages.rate_goal = 0.0
	pages.clear_spread(0.5)
	pages.glow(Color(1.0, 0.86, 0.66), 0.0)
	_idle = 1.4


func book_on_screen() -> Vector2:
	return cam.unproject_position(Vector3(0, PAGE + 0.1, 0.4))


## 台上第 i 位英雄腳下，在畫面上的位置
func foot_on_screen(i: int) -> Vector2:
	if i >= actors.size() or not is_instance_valid(actors[i]["root"]):
		return Vector2.ZERO
	return cam.unproject_position(actors[i]["root"].position)

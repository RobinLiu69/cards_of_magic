extends "res://scripts/summon/summon_stage.gd"
## 抽卡的舞台：同一座夜裡的大廳，九本封好的課本浮在半空；選中的那本飛到台上，封蠟炸開，卡牌從書裡飛出來。
## 史詩與傳說卡用底層的 summon()：召喚物、裝置從大課本裡站起來，法術則升起一幅鎏金框的插圖。

signal burst_out                     # 書打開的一瞬間：可以讓卡牌飛出來了

const PACK_HOME := [Vector3(0, 3.6, 10.2), Vector3(0, 1.52, 0), 40.0]
const PACK_NEAR := [Vector3(0, 2.35, 6.4), Vector3(0, 2.45, 0), 40.0]
const CARDS := [Vector3(0, 3.2, 11.5), Vector3(0, 3.0, 0), 40.0]
const TOME := Vector3(0, PAGE + 1.50, 2.0)            # 浮在大課本前面，後面的書頁才翻得過去
const HINGE := 0.52                  # 書脊離中線多遠（模型座標）

var tomes := {}                      # 派系（空字串＝全派系）→ 一本課本
var chosen := ""
var opened := false                  # 這一包拆開了：課本不在台上
var _mode := ""                      # "pack" 拆卡包中，"card" 召喚史詩／傳說
var _rattle := 0.0
var _riffle := 0
var hovered = null                   # 滑鼠指著的課本
var look := Vector2.ZERO             # 滑鼠離畫面中央多遠（-1~1）：台上的課本會微微轉向它
var _look := Vector2.ZERO
var _away := 0.0                     # 其他課本退到上方，讓位置給卡牌
var _away_goal := 0.0


func _ready() -> void:
	super()
	_cam = PACK_HOME.duplicate()


func _build_gallery() -> void:
	var ids: Array = [""] + CardDB.faction_ids
	for i in ids.size():
		var k := i - (ids.size() - 1) * 0.5
		var a := k * 0.185
		var slot := Vector3(sin(a) * 8.6, 4.40 - absf(k) * 0.05 + (0.34 if i % 2 == 1 else 0.0), 3.4 - cos(a) * 8.6)
		tomes[ids[i]] = _build_tome(ids[i], slot, -a * 0.9)


static func dye_of(f: String) -> Color:
	var c: Color = Color("2a4a92") if f == "" else CardDB.faction_color(f)
	return Color.from_hsv(c.h, minf(c.s * 1.05, 0.9), clampf(c.v * 1.15, 0.45, 0.80))


func _build_tome(f: String, slot: Vector3, yaw: float) -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	var hinge := Node3D.new()                              # 封面繞著書脊打開
	root.add_child(hinge)
	hinge.position = Vector3(HINGE, 0, -0.130)
	var b := {"root": root, "hinge": hinge, "slot": slot, "yaw": yaw, "k": 0.0, "h": 0.0, "ph": randf() * TAU, "mats": [], "band": []}
	var pal := "arcane" if f == "" else Ink.palette_of(f, "")
	if f == "elemental":
		pal = "fire"
	for part in [["tome_cover", hinge, Vector3(-HINGE, 0, 0), true], ["tome_gilt", hinge, Vector3(-HINGE, 0, 0), false],
			["tome_cover", root, Vector3(0, 0, 0.130), true], ["tome_spine", root, Vector3(HINGE, 0, 0), true], ["tome_pages", root, Vector3.ZERO, false], ["tome_band", root, Vector3.ZERO, false]]:
		var d := ModelLib.make(part[0], pal, 1.6)
		part[1].add_child(d["root"])
		d["root"].position = part[2]
		(d["mesh"] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if part[3]:
			ModelLib.set_param(d["mats"], "tint", dye_of(f))
		ModelLib.set_param(d["mats"], "form_color", Ink.PALETTES[pal][2])
		b["band" if part[0] == "tome_band" else "mats"].append_array(d["mats"])
	var l := Label3D.new()
	l.text = "全派系" if f == "" else CardDB.faction_name(f)
	l.font = UiTheme.font(800, true)
	l.font_size = 52
	l.pixel_size = 0.0050
	l.outline_size = 14
	l.modulate = Color("f4e2b4")
	l.outline_modulate = Color(NIGHT, 0.9)
	l.position = Vector3(0, -1.02, -0.16)
	l.rotation.y = PI
	root.add_child(l)
	b["label"] = l
	return b


## 選一本課本飛到台上
func choose(f: String, now := false) -> void:
	chosen = f
	var ids: Array = CardDB.card_ids.filter(func(c): return CardDB.is_deckable(c) and (f == "" or CardDB.cards[c]["faction"] == f))
	ids.shuffle()
	pages.library = ids.slice(0, 12).map(func(c): return {"tex": Portraits.get_portrait(c), "tone": 0.6 if Profile.owned(c) > 0 else 0.0})
	if now:
		for k in tomes:
			tomes[k]["k"] = 1.0 if k == f else 0.0
		pages.fill()
	else:
		riffle(0.45)


## 大課本嘩啦啦翻一小段：換到這個派系的章節、把卡牌收進去
func riffle(sec: float, rate := 6.0) -> void:
	_riffle += 1
	var me := _riffle
	pages.rate_goal = rate
	await get_tree().create_timer(sec).timeout
	if me == _riffle and _mode == "" and is_inside_tree():
		pages.rate_goal = 0.0


func home() -> void:
	super()
	_mode = ""
	_away_goal = 0.0
	_move(PACK_HOME, 0.9)
	if opened:                                             # 換一本新的：從架上再飛過來
		opened = false
		var b: Dictionary = tomes[chosen]
		b["k"] = 0.0
		b["hinge"].rotation.y = 0.0
		ModelLib.set_param(b["band"], "form", 1.0)
		var mats: Array = b["mats"]
		b["root"].create_tween().tween_method(func(v: float): ModelLib.set_param(mats, "form", v), 0.0, 1.0, 0.5)
		_process(0.0)                                      # 馬上擺回架上，不要在原地閃一下


func _process(delta: float) -> void:
	super(delta)
	_away = lerpf(_away, _away_goal, minf(delta * 3.0, 1.0))
	_look = _look.lerp(look if not playing and not opened else Vector2.ZERO, minf(delta * 5.0, 1.0))
	for f in tomes:
		var b: Dictionary = tomes[f]
		b["k"] = move_toward(b["k"], 1.0 if f == chosen else 0.0, delta * 1.5)
		var e := smoothstep(0.0, 1.0, float(b["k"]))
		var root: Node3D = b["root"]
		var p: Vector3 = (b["slot"] as Vector3).lerp(TOME, e)
		p.y += sin(PI * e) * 0.7 + sin(t * 0.9 + b["ph"]) * 0.06 + _away * 5.0 * (1.0 - e)
		if f == chosen and _rattle > 0.0:
			p += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _rattle
			root.rotation.z = randf_range(-1, 1) * _rattle * 1.4
		else:
			root.rotation.z = sin(t * 0.6 + b["ph"]) * 0.03
		b["h"] = move_toward(b["h"], 1.0 if f == hovered and not playing and not opened else 0.0, delta * 6.0)
		var h := smoothstep(0.0, 1.0, float(b["h"]))
		root.position = p + Vector3(0, 0.10, 0.75) * h * (1.0 - e)
		root.scale = Vector3.ONE * lerpf(0.66, 1.32, e) * (1.0 + h * lerpf(0.16, 0.035, e))
		root.rotation.y = PI + b["yaw"] * (1.0 - e) + sin(t * 0.7 + b["ph"]) * 0.16 * (1.0 - _rattle * 12.0) * (1.0 - 0.6 * e) + e * TAU + _look.x * 0.34 * e
		root.rotation.x = (0.10 - _look.y * 0.16) * e
		(b["label"] as Label3D).modulate = Color(Color("f4e2b4").lerp(Color.WHITE, h), 1.0 - e)
		(b["label"] as Label3D).outline_modulate.a = 0.9 * (1.0 - e)


## 畫面上這個位置點到哪一本；沒有就回傳 null
func tome_at(at: Vector2) -> Variant:
	var best = null
	var near := 78.0
	for f in tomes:
		var d: float = cam.unproject_position(tomes[f]["root"].position).distance_to(at) * (0.45 if f == chosen else 1.0)
		if d < near:
			near = d
			best = f
	return best


func tome_on_screen() -> Vector2:
	return cam.unproject_position(TOME)


# ---------------------------------------------------------------- 拆卡包

## best：這一包裡最高的稀有度，決定徵兆的顏色
func open_pack(best: String) -> void:
	_serial += 1
	var me := _serial
	playing = true
	_mode = "pack"
	_now = {"rarity": best}
	_dismiss()
	var b: Dictionary = tomes[chosen]
	if b["k"] < 1.0:
		await get_tree().create_timer((1.0 - b["k"]) / 1.5).timeout
		if me != _serial or not is_inside_tree():
			return
	# 一、蓄力：法陣在書後面畫開，其他課本把光送過來，書越抖越厲害
	_move(PACK_NEAR, 1.9)
	mood(1.0, "arcane")
	pages.speed = speed
	pages.rate_goal = 7.0
	pages.glow(Ink.PALETTES["arcane"][2], 0.7)
	Sfx.play("summon_rise", 0.0, 1.0, 0.0)
	_back_circle(1.75, "arcane", 0.9)
	vfx.magic_circle(Vector3(0, PAGE + 0.02, 0), "arcane", 1.75, 2.2)
	create_tween().tween_method(func(v: float):
		if me == _serial:
			_rattle = v, 0.0, 0.055, 1.9 / speed).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_streams(10, TOME, me)
	if not await _wait(1.05, me):
		return
	# 二、徵兆：封蠟一下一下地亮。史詩是紫的，傳說最後會變成金的
	var seal := TOME + Vector3(0.36, -0.50, 0.55)
	for step in ({"rare": ["arcane"], "epic": ["arcane", "epic"], "legendary": ["arcane", "epic", "holy"]}[best] as Array):
		vfx.explosion(seal, step, 0.42)
		vfx.burst(seal, step, 26, 4.2, 0.17, 0.7, Vector3.ZERO, 180.0, Vector3.UP, 0.1, VFX.STAR)
		flash.emit(Ink.PALETTES[step][2], 0.22)
		mood(1.0, step)
		pages.glow(Ink.PALETTES[step][2], 0.85)
		if step != "arcane":
			_back_circle(1.75 + (0.55 if step == "epic" else 1.15), step, 0.5)
			Sfx.play("reveal_rare", -3.0, 1.0 if step == "epic" else 1.3)
		if not await _wait(0.40, me):
			return
	# 三、封蠟炸開，封面掀起，光從書頁裡衝出來
	_burst_open(best, false)
	if not await _wait(0.55, me):
		return
	_after_burst()


func _back_circle(radius: float, pal: String, dur: float) -> void:
	var h := _circle(radius, pal)
	h["node"].rotation.x = PI / 2
	h["node"].position = TOME + Vector3(0, 0, -0.9 - halos.size() * 0.12)
	h["rate"] = [0.6, -0.8, 1.0][halos.size() % 3]
	var m: ShaderMaterial = h["mat"]
	m.set_shader_parameter("draw", 0.0)
	h["node"].create_tween().tween_method(func(v: float): m.set_shader_parameter("draw", v), 0.0, 1.0, dur / speed)
	halos.append(h)


func _burst_open(best: String, fast: bool) -> void:
	var pal: String = PAL[best]
	var big: float = {"rare": 1.0, "epic": 1.3, "legendary": 1.7}[best]
	var b: Dictionary = tomes[chosen]
	_rattle = 0.0
	pages.rate_goal = 0.0
	mood(0.7, pal)
	pages.glow(Ink.PALETTES[pal][2], 0.5)
	ModelLib.set_param(b["band"], "form", 0.0)
	b["hinge"].create_tween().tween_property(b["hinge"], "rotation:y", deg_to_rad(158), (0.10 if fast else 0.34) / speed).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	flash.emit(Ink.PALETTES[pal][3], 0.5 + 0.2 * big)
	Sfx.play("pack_open")
	Sfx.play("summon_land", -4.0 + 2.0 * big, 1.2 - 0.18 * (big - 1.0) / 0.7, 0.0)
	var heart := TOME + Vector3(0, 0, 0.35)
	vfx.burst(TOME + Vector3(0.36, -0.50, 0.55), "blood", 26, 5.5, 0.16, 0.9, Vector3(0, -7, 0))       # 封蠟的碎片
	vfx.explosion(heart, pal, 1.0 * big)
	vfx.burst(heart, pal, int(60 * big), 7.5 * big, 0.24, 1.2, Vector3(0, -2, 0), 180.0, Vector3.UP, 0.4, VFX.STAR)
	vfx.pillar(Vector3(0, PAGE, 0), pal, 0.55 * big, 0.9, 13.0)
	vfx.shockwave(Vector3(0, 0.05, 0), pal, 5.0 * big, 0.8)
	for i in 8:
		var ang := TAU * i / 8.0 + randf() * 0.5
		_loose_page(TOME, Vector3(cos(ang) * 2.8, randf_range(0.6, 2.4), sin(ang) * 1.6))
	vfx.shake(0.30 * big)
	burst_out.emit()


## 課本散成光點，其他課本升到上面去，鏡頭退開
func _after_burst() -> void:
	opened = true
	var b: Dictionary = tomes[chosen]
	var mats: Array = b["mats"]
	b["root"].create_tween().tween_method(func(v: float): ModelLib.set_param(mats, "form", v), 1.0, 0.0, 0.55 / speed)
	_dismiss()
	_away_goal = 1.0
	mood(0.45)
	_move(CARDS, 0.9, Tween.EASE_OUT, Tween.TRANS_CUBIC)
	playing = false


func skip() -> void:
	if not playing:
		return
	if _mode == "card":
		super()
		return
	_serial += 1
	tomes[chosen]["k"] = 1.0
	_burst_open(str(_now["rarity"]), true)
	_after_burst()


# ---------------------------------------------------------------- 史詩與傳說

func reveal(r: Dictionary) -> void:
	_mode = "card"
	summon(r, str(r["rarity"]) == "legendary")


## 演完，回到五張卡
func to_cards() -> void:
	_serial += 1
	playing = false
	_dismiss()
	_shift_goal = 0.0
	calm()
	mood(0.45)
	_move(CARDS, 0.7)


func _streams(n: int, to: Vector3, me: int) -> void:
	var ids: Array = tomes.keys().filter(func(f): return f != chosen)
	ids.shuffle()
	for i in n:
		if me != _serial or not is_inside_tree():
			return
		var f: String = ids[i % ids.size()]
		vfx.projectile(tomes[f]["root"].position + Vector3(0, 0, 0.3), to, "arcane" if f == "" else Ink.palette_of(f, ["fire", "water", "wind", "wood"][i % 4] if f == "elemental" else ""), 0.13, 0.7, randf_range(0.3, 1.0))
		await get_tree().create_timer(0.11 / speed).timeout


## 召喚物與裝置用自己的模型；法術和任務是一幅從書裡升起來的插圖
func _spawn(id: String, pos: Vector3, yaw := 0.0, _scl := 1.0) -> Dictionary:
	var c: Dictionary = CardDB.card(id)
	if ModelLib.has(id):
		var d := ModelLib.make(id, Ink.palette_of(str(c["faction"]), str(c.get("element", ""))), 2.0)
		var n: Node3D = d["root"]
		add_child(n)
		n.position = pos
		n.scale = Vector3.ONE * clampf(2.25 / float(d["height"]), 0.9, 2.1)
		n.rotation.y = PI + yaw + 0.35
		var an := CreatureAnim.new()
		n.add_child(an)
		an.setup(d)
		var a := {"root": n, "mats": d["mats"], "anim": an, "id": id, "height": float(d["height"]) * n.scale.y}
		actors.append(a)
		return a
	var root := Node3D.new()
	add_child(root)
	root.position = pos + Vector3(0, 0.2, 0)
	root.rotation.y = PI + 0.12
	root.scale = Vector3.ONE * 1.62
	var fr := ModelLib.make("portrait_frame", "arcane", 2.0)
	root.add_child(fr["root"])
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(176.0 / 112.0, 1.0)
	mi.mesh = q
	mi.position = Vector3(0, 0, -0.03)
	mi.rotation.y = PI
	var m := ShaderMaterial.new()
	m.shader = GALLERY
	m.set_shader_parameter("tex", Portraits.get_portrait(id))
	m.set_shader_parameter("met", 0.0)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	var tw := root.create_tween().set_parallel(true)
	tw.tween_property(root, "position:y", pos.y + 1.42, 1.1 / speed).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float): m.set_shader_parameter("met", v), 0.0, 1.0, 1.2 / speed).set_delay(0.6 / speed)
	var p := {"root": root, "mats": fr["mats"], "anim": null, "id": id, "height": 2.4}
	actors.append(p)
	return p

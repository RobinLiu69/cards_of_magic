extends "res://scripts/summon/summon_stage.gd"
## 抽卡的舞台：同一座夜裡的大廳，一本封好的課本浮在台上；八個派系的魔力匯進去，封蠟炸開，卡牌從書裡飛出來。
## 史詩與傳說卡用底層的 summon()：召喚物、裝置從大課本裡站起來，法術則升起一幅鎏金框的插圖。

signal burst_out                     # 書打開的一瞬間：可以讓卡牌飛出來了

const PACK_HOME := [Vector3(0, 3.1, 9.2), Vector3(0, 1.75, 0), 38.0]
const PACK_NEAR := [Vector3(0, 2.35, 6.4), Vector3(0, 2.45, 0), 40.0]
const CARDS := [Vector3(0, 3.2, 11.5), Vector3(0, 3.0, 0), 40.0]
const TOME := Vector3(0, PAGE + 1.50, 2.0)            # 浮在大課本前面，後面的書頁才翻得過去
const SKY := Vector3(0, 7.4, -7.0)     # 新的課本從星盤前面飛下來
const SIZE := 1.32
const HINGE := 0.52                  # 書脊離中線多遠（模型座標）
const DYE := Color("2a4a92")         # 封皮：學院藍

var tome := {}                       # 封好的課本
var opened := false                  # 這一包拆開了：課本不在台上
var _mode := ""                      # "pack" 拆卡包中，"card" 召喚史詩／傳說
var _rattle := 0.0
var _riffle := 0
var hovered := false                 # 滑鼠指著課本
var look := Vector2.ZERO             # 滑鼠離畫面中央多遠（-1~1）：課本會微微轉向它
var _look := Vector2.ZERO


func _ready() -> void:
	super()
	_cam = PACK_HOME.duplicate()


func _build_gallery() -> void:
	tome = _build_tome()


func _build_tome() -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	var hinge := Node3D.new()                              # 封面繞著書脊打開
	root.add_child(hinge)
	hinge.position = Vector3(HINGE, 0, -0.130)
	var b := {"root": root, "hinge": hinge, "k": 0.0, "h": 0.0, "mats": [], "band": []}
	for part in [["tome_cover", hinge, Vector3(-HINGE, 0, 0), true], ["tome_gilt", hinge, Vector3(-HINGE, 0, 0), false],
			["tome_cover", root, Vector3(0, 0, 0.130), true], ["tome_spine", root, Vector3(HINGE, 0, 0), true], ["tome_pages", root, Vector3.ZERO, false], ["tome_band", root, Vector3.ZERO, false]]:
		var d := ModelLib.make(part[0], "arcane", 1.6)
		part[1].add_child(d["root"])
		d["root"].position = part[2]
		(d["mesh"] as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if part[3]:
			ModelLib.set_param(d["mats"], "tint", DYE)
		ModelLib.set_param(d["mats"], "form_color", Ink.PALETTES["arcane"][2])
		b["band" if part[0] == "tome_band" else "mats"].append_array(d["mats"])
	return b


## 大課本裡的插圖：每次進來換十二張，八個派系都有
func fill_book() -> void:
	var by := {}
	for c in CardDB.card_ids.filter(func(c): return CardDB.is_deckable(c)):
		by.get_or_add(CardDB.cards[c]["faction"], []).append(c)
	var ids := []
	for f in by:
		by[f].shuffle()
		ids.append_array(by[f].slice(0, 2))
	ids.shuffle()
	pages.library = ids.slice(0, 12).map(func(c): return {"tex": Portraits.get_portrait(c), "tone": 0.6 if Profile.owned(c) > 0 else 0.0})
	pages.fill()


## 大課本嘩啦啦翻一小段：把卡牌收進去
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
	_move(PACK_HOME, 0.9)
	if opened:                                             # 換一本新的：從星盤那邊再飛下來
		opened = false
		var b := tome
		b["k"] = 0.0
		b["hinge"].rotation.y = 0.0
		ModelLib.set_param(b["band"], "form", 1.0)
		var mats: Array = b["mats"]
		b["root"].create_tween().tween_method(func(v: float): ModelLib.set_param(mats, "form", v), 0.0, 1.0, 0.5)
		_process(0.0)                                      # 馬上擺回天上，不要在原地閃一下


func _process(delta: float) -> void:
	super(delta)
	_look = _look.lerp(look if not playing and not opened else Vector2.ZERO, minf(delta * 5.0, 1.0))
	if not opened:
		tome["k"] = move_toward(tome["k"], 1.0, delta * 1.3)
	tome["h"] = move_toward(tome["h"], 1.0 if hovered and not playing and not opened else 0.0, delta * 6.0)
	var e := 1.0 - pow(1.0 - float(tome["k"]), 3.0)
	var h := smoothstep(0.0, 1.0, float(tome["h"]))
	var root: Node3D = tome["root"]
	var p := SKY.lerp(TOME, e)
	p.y += sin(t * 0.9) * 0.06
	root.rotation.z = sin(t * 0.6) * 0.03
	if _rattle > 0.0:
		p += Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _rattle
		root.rotation.z = randf_range(-1, 1) * _rattle * 1.4
	root.position = p
	root.scale = Vector3.ONE * lerpf(0.5, SIZE, e) * (1.0 + h * 0.035)
	root.rotation.y = PI + sin(t * 0.7) * 0.06 * (1.0 - _rattle * 12.0) + e * TAU + _look.x * 0.34 * e
	root.rotation.x = (0.10 - _look.y * 0.16) * e


## 畫面上這個位置有沒有點到課本
func on_tome(at: Vector2) -> bool:
	return not opened and cam.unproject_position((tome["root"] as Node3D).position).distance_to(at) < 170.0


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
	if tome["k"] < 1.0:
		await get_tree().create_timer((1.0 - tome["k"]) / 1.3).timeout
		if me != _serial or not is_inside_tree():
			return
	# 一、蓄力：法陣在書後面畫開，八個派系的魔力流進來，書越抖越厲害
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
	_streams(16, TOME, me)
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
	var b := tome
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


## 課本散成光點，鏡頭退開
func _after_burst() -> void:
	opened = true
	var b := tome
	var mats: Array = b["mats"]
	b["root"].create_tween().tween_method(func(v: float): ModelLib.set_param(mats, "form", v), 1.0, 0.0, 0.55 / speed)
	_dismiss()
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
	tome["k"] = 1.0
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


## 八個派系的魔力，從四面八方一道一道流進書裡
func _streams(n: int, to: Vector3, me: int) -> void:
	var pals: Array = CardDB.faction_ids.map(func(f): return Ink.palette_of(f, ["fire", "water", "wind", "wood"].pick_random() if f == "elemental" else ""))
	var turn := randf() * TAU
	for i in n:
		if me != _serial or not is_inside_tree():
			return
		var a := turn + TAU * i / pals.size() + (0.4 if i >= pals.size() else 0.0)
		var from := to + Vector3(cos(a) * 4.6, sin(a) * 2.6 + 0.7, -2.4)
		vfx.projectile(from, to, pals[i % pals.size()], 0.14, 0.7, randf_range(0.3, 1.0))
		await get_tree().create_timer(0.07 / speed).timeout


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

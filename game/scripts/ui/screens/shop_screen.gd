extends "res://scripts/ui/screens/stage_screen.gd"
## 抽卡：花金幣拆一本封好的課本，五張卡飛出來，逐張翻開。可以拆全派系的，也可以指定一個派系。
## 後面的 3D 舞台在 pack_stage.gd；翻到史詩、傳說時，那張卡會單獨登場。
## 買的當下就已經存檔，之後都只是演出：隨時可以點一下跳過。

const Stage := preload("res://scripts/summon/pack_stage.gd")
const AURA := preload("res://shaders/card_aura.gdshader")
const SCALE := 1.12
const GAP := 26.0
const ROW_Y := 0.475                 # 五張卡的中線在畫面高度的幾成
const PAD := Vector2(190, 190)       # 光暈比卡牌多出來的範圍

var faction := ""                    # 空字串＝全派系
var home: Control
var tabs: HBoxContainer
var kinds_label: Label
var buy_btn: Button
var table: Control                   # 五張卡
var bar: Control                     # 卡片底下的按鈕
var flip_btn: Button
var again_btn: Button
var done_btn: Button
var results: Array = []
var card_nodes: Array = []           # [{node, data, open, aura, tag}]
var opening := false                 # 從按下購買到五張卡排好
var showing := -1                    # 正在單獨登場的那一張
var queue: Array = []                # 「全部翻開」時，等著登場的史詩與傳說

static var last_faction := "?"       # 這次遊戲裡上一次選的課本


func open(_args := {}) -> void:
	if last_faction == "?":                              # 第一次進來：先翻到出戰牌組的派系
		var d: Dictionary = Profile.selected_deck()
		last_faction = DeckRules.faction_of(CardDB, d) if not d.is_empty() else ""
	faction = last_faction
	set_stage(Stage.new())
	stage.choose(faction, true)
	stage.burst_out.connect(_deal)
	stage.arrived.connect(func():
		if showing >= 0:
			_card_plate())
	table = Control.new()
	table.set_anchors_preset(Control.PRESET_FULL_RECT)
	table.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(table)
	_build_home()
	_build_bar()
	build_head("抽卡")
	catch_clicks(true)                                   # 大廳裡直接點課本也能選
	catcher.gui_input.connect(_point)
	_refresh()


## 滑鼠指到哪一本課本
func _point(ev: InputEvent) -> void:
	if not ev is InputEventMouseMotion:
		return
	var at_home := card_nodes.is_empty() and not opening
	var f = stage.tome_at(ev.global_position) if at_home else null
	if f != null and f != stage.hovered:
		Sfx.play("ui_hover")
	stage.hovered = f
	stage.look = (ev.global_position / size - Vector2(0.5, 0.45)) * 2.0
	catcher.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if f != null else Control.CURSOR_ARROW


func _build_home() -> void:
	home = Control.new()
	home.set_anchors_preset(Control.PRESET_FULL_RECT)
	home.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(home)
	var v := bottom_box(home, 240, 12)
	kinds_label = pale("", 21, GILT, 700)
	kinds_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(kinds_label)
	var ids := _ids()
	tabs = toggle_row(ids.map(func(f): return "全派系" if f == "" else CardDB.faction_name(f)), ids.find(faction), func(i): pick(ids[i]), 18, 136)
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(tabs)
	var row := center_row()
	v.add_child(row)
	buy_btn = UiTheme.brass(UiTheme.button("", 24, 340, 66), true)
	buy_btn.set_meta("silent", true)
	buy_btn.pressed.connect(_buy)
	row.add_child(buy_btn)
	var odds: Dictionary = CardDB.config["pack"]["odds"]
	var parts := []
	for r in ["common", "rare", "epic", "legendary"]:
		parts.append("%s %d%%" % [CardDB.RARITY_NAMES[r], roundi(float(odds[r]) * 100)])
	var note := pale("每包 %d 張，最後一張至少是稀有。機率：%s。超過上限的卡會變成粉塵。" % [int(CardDB.config["pack"]["size"]), "、".join(parts)], 17, SOFT, 500)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(note)


func _build_bar() -> void:
	bar = Control.new()
	bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.visible = false
	add_child(bar)
	var row := center_row()
	bottom_box(bar, 120).add_child(row)
	flip_btn = UiTheme.brass(UiTheme.button("全部翻開", 23, 220, 62))
	flip_btn.pressed.connect(flip_all)
	again_btn = UiTheme.brass(UiTheme.button("", 23, 320, 62), true)
	again_btn.set_meta("silent", true)
	again_btn.pressed.connect(_buy)
	done_btn = UiTheme.button("收進收藏", 21, 190, 62)
	done_btn.pressed.connect(_to_home)
	for b in [flip_btn, again_btn, done_btn]:
		row.add_child(b)


static func _ids() -> Array:
	return [""] + CardDB.faction_ids


func pick(f: String) -> void:
	faction = f
	last_faction = f
	stage.choose(f)
	var ids := _ids()
	for i in tabs.get_child_count():
		(tabs.get_child(i) as Button).button_pressed = ids[i] == f
	_refresh()


func _refresh() -> void:
	refresh_money()
	var poor: bool = int(Profile.data["gold"]) < Profile.pack_price()
	buy_btn.text = "開一包（%d 金幣）" % Profile.pack_price()
	buy_btn.disabled = opening or poor
	again_btn.text = "再開一包（%d 金幣）" % Profile.pack_price()
	again_btn.disabled = opening or poor
	var all: Array = CardDB.card_ids.filter(func(c): return CardDB.is_deckable(c) and (faction == "" or CardDB.cards[c]["faction"] == faction))
	kinds_label.text = "%s　已收集 %d／%d 種" % ["八個派系的卡都會開出來" if faction == "" else "只會開出%s的卡" % CardDB.faction_name(faction), all.filter(func(c): return Profile.owned(c) > 0).size(), all.size()]
	var all_open: bool = card_nodes.all(func(c): return c["open"])
	flip_btn.visible = not all_open
	again_btn.visible = all_open
	done_btn.visible = all_open


# ---------------------------------------------------------------- 拆書

func _buy() -> void:
	if opening or stage.playing or showing >= 0 or (not card_nodes.is_empty() and not card_nodes.all(func(c): return c["open"])):
		return
	var got: Array = Profile.open_pack(faction)
	if got.is_empty():
		main.toast("金幣不足，去對戰賺一點吧")
		Sfx.play("error")
		return
	Sfx.play("coin")
	play_pack(got)


## 演出這一包（結果已經存好了）
func play_pack(got: Array) -> void:
	results = got
	opening = true
	_clear_cards()
	if stage.opened:
		stage.home()
	bar.visible = false
	_fade(home, false)
	head.visible = false
	refresh_money()
	var best := 1
	for r in results:
		best = maxi(best, _rank(str(r["rarity"])))
	stage.speed = 1.0
	stage.open_pack(["common", "rare", "epic", "legendary"][best])


static func _rank(rarity: String) -> int:
	return ["common", "rare", "epic", "legendary"].find(rarity)


func _fade(c: Control, on: bool) -> void:
	c.visible = true
	var tw := c.create_tween()
	tw.tween_property(c, "modulate:a", 1.0 if on else 0.0, 0.25)
	if not on:
		tw.tween_callback(func(): c.visible = false)


## 收卡：一張接一張飛進台上的大課本，書頁跟著翻過去
func _clear_cards() -> void:
	for i in card_nodes.size():
		var n: Control = card_nodes[i]["node"]
		n.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var from := n.position + n.size * 0.5
		var side := signf(i - (card_nodes.size() - 1) * 0.5)
		var tw := n.create_tween()
		tw.tween_interval(i * 0.06)
		tw.tween_callback(Sfx.play.bind("card_draw", -5.0, 1.15 - i * 0.05))
		tw.tween_method(func(k: float):
			var to: Vector2 = stage.book_on_screen()
			var mid := Vector2(lerpf(from.x, to.x, 0.35), from.y - 90.0)
			n.position = from.lerp(mid, k).lerp(mid.lerp(to, k), k) - n.size * 0.5
			n.scale = Vector2.ONE * lerpf(1.0, 0.07, k * k)
			n.rotation = side * k * k * 1.6
			n.modulate.a = 1.0 - smoothstep(0.86, 1.0, k), 0.0, 1.0, 0.44).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tw.tween_callback(n.queue_free)
	if not card_nodes.is_empty():
		stage.riffle(0.75, 7.0)
	card_nodes.clear()
	queue.clear()


func _to_home() -> void:
	_clear_cards()
	bar.visible = false
	stage.home()
	_fade(home, true)
	_refresh()


## 點在空白處：演出中就跳過；登場結束就收卡；大廳裡點到課本就選它
func advance(at := Vector2.ZERO) -> void:
	if stage.playing:
		stage.skip()
	elif showing >= 0:
		if plate != null:
			Sfx.play("ui_click", -4.0)
			_end_show()
	elif card_nodes.is_empty() and not opening:
		var f = stage.tome_at(at)
		if f == null:
			return
		if f == faction:
			_buy()
		else:
			Sfx.play("ui_click")
			pick(f)


# ---------------------------------------------------------------- 五張卡

func _spot(i: int) -> Vector2:
	var s := CardView.BASE * SCALE
	var total := s.x * results.size() + GAP * (results.size() - 1)
	return Vector2(size.x * 0.5 - total * 0.5 + i * (s.x + GAP), size.y * ROW_Y - s.y * 0.5 + absf(i - (results.size() - 1) * 0.5) * 9.0)


func _tilt(i: int) -> float:
	return deg_to_rad((i - (results.size() - 1) * 0.5) * 2.2)


func _aura(rarity: String, px: Vector2, power: float, seed_: float) -> ColorRect:
	var a := ColorRect.new()
	a.size = px + PAD
	a.position = -PAD * 0.5
	a.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = AURA
	m.set_shader_parameter("color", {"rare": Color("2f86ff"), "epic": Color("9a3dff"), "legendary": Color("ff9a1c")}[rarity])
	m.set_shader_parameter("core", {"rare": Color("9fd8ff"), "epic": Color("e2b8ff"), "legendary": Color("fff0b8")}[rarity])
	m.set_shader_parameter("rays", {"rare": 0.0, "epic": 0.75, "legendary": 1.0}[rarity])
	m.set_shader_parameter("sweep", {"rare": 0.0, "epic": 0.6, "legendary": 1.0}[rarity])
	m.set_shader_parameter("power", power)
	m.set_shader_parameter("area", a.size)
	m.set_shader_parameter("card", px)
	m.set_shader_parameter("seed", seed_)
	a.material = m
	return a


func _power(entry: Dictionary, v: float, dur := 0.25) -> void:
	if entry["aura"] != null:
		var m: ShaderMaterial = entry["aura"].material
		entry["aura"].create_tween().tween_method(func(x: float): m.set_shader_parameter("power", x), float(m.get_shader_parameter("power")), v, dur)


## 卡牌從打開的書裡飛出來：先往上散開，再打著轉落到自己的位置
func _deal() -> void:
	var from: Vector2 = stage.tome_on_screen()
	for i in results.size():
		_make_card(i)
		var entry: Dictionary = card_nodes[i]
		var n: Control = entry["node"]
		var half := n.size * 0.5
		var to := _spot(i) + half
		var mid := Vector2(lerpf(from.x, to.x, 0.45), 90.0 + 30.0 * absf(i - 2))
		var turn := (3 if i % 2 == 0 else -3) * PI
		var tilt := _tilt(i)
		n.position = from - half
		n.scale = Vector2.ONE * 0.05
		n.modulate.a = 0.0
		var tw := n.create_tween()
		tw.tween_interval(i * 0.10)
		tw.tween_callback(func():
			n.modulate.a = 1.0
			Sfx.play("card_draw", -3.0, 0.9 + i * 0.07))
		tw.tween_method(func(k: float):
			var p := from.lerp(mid, k).lerp(mid.lerp(to, k), k)
			var s := lerpf(0.12, 1.0, smoothstep(0.0, 0.85, k))
			n.position = p - half
			n.scale = Vector2(s * lerpf(cos(k * turn * 2.0), 1.0, smoothstep(0.72, 1.0, k)), s)
			n.rotation = lerpf(turn * 0.35, tilt, smoothstep(0.0, 1.0, k)), 0.0, 1.0, 0.78).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_callback(func():
			n.scale = Vector2.ONE
			_spark(to, str(entry["data"]["rarity"]), 0.5)
			_power(entry, 0.55, 0.4))
	await get_tree().create_timer(0.80 + 0.10 * results.size()).timeout
	if not is_inside_tree() or not opening:
		return
	opening = false
	head.visible = true
	bar.visible = true
	bar.modulate.a = 0.0
	bar.create_tween().tween_property(bar, "modulate:a", 1.0, 0.25)
	_refresh()


func _make_card(i: int) -> void:
	var r: Dictionary = results[i]
	var cv = CardView.new()
	cv.setup(str(r["id"]), SCALE)
	cv.set_face_down(true)
	cv.pivot_offset = cv.custom_minimum_size * 0.5
	table.add_child(cv)
	var entry := {"node": cv, "data": r, "open": false, "aura": null}
	if str(r["rarity"]) != "common":                      # 還沒翻開就看得到光的顏色
		entry["aura"] = _aura(str(r["rarity"]), cv.size, 0.0, i * 0.37)
		cv.add_child(entry["aura"])
	card_nodes.append(entry)
	cv.pressed.connect(func(_v): flip(i))
	cv.hovered.connect(func(vw, on):
		if not entry["open"] and not opening:
			vw.create_tween().tween_property(vw, "scale", Vector2.ONE * (1.07 if on else 1.0), 0.12)
			_power(entry, 1.0 if on else 0.55, 0.15))


func flip_all() -> void:
	if opening or showing >= 0:
		return
	queue.clear()
	var n := 0
	for i in card_nodes.size():
		if card_nodes[i]["open"]:
			continue
		if _rank(str(card_nodes[i]["data"]["rarity"])) >= 2:
			queue.append(i)
		else:
			_turn(i, n * 0.15)
			n += 1
	queue.sort_custom(func(a, b): return _rank(card_nodes[a]["data"]["rarity"]) < _rank(card_nodes[b]["data"]["rarity"]))      # 最好的留到最後
	flip_btn.disabled = true
	if not queue.is_empty():
		await get_tree().create_timer(0.35 + n * 0.15).timeout
		if is_inside_tree() and showing < 0 and not queue.is_empty():
			_show_card(queue.pop_front())
	flip_btn.disabled = false


func flip(i: int) -> void:
	if opening or showing >= 0 or not queue.is_empty() or i >= card_nodes.size() or card_nodes[i]["open"]:
		return
	if _rank(str(card_nodes[i]["data"]["rarity"])) >= 2:
		_show_card(i)
	else:
		_turn(i)


## 一般與稀有：原地翻面
func _turn(i: int, delay := 0.0) -> void:
	var entry: Dictionary = card_nodes[i]
	entry["open"] = true
	var cv: Control = entry["node"]
	var rarity := str(entry["data"]["rarity"])
	var tw := cv.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	var home_ := _spot(i)
	var tilt := cv.rotation
	var half := {"done": false}
	var lift := 34.0 if rarity == "common" else 58.0
	tw.tween_method(func(k: float):                      # 拿起來、轉過去、放回桌上
		if k >= 0.5 and not half["done"]:
			half["done"] = true
			_face_up(i)
			_spark(cv.position + cv.size * 0.5, rarity, 1.0)
			if rarity == "rare":
				Sfx.play("reveal_rare", -4.0, 1.15)
			else:
				Sfx.play("card_play")
		var up := sin(PI * k)
		cv.position = home_ - Vector2(0, lift * up)
		cv.scale = Vector2(maxf(absf(cos(PI * k)), 0.02), 1.0) * (1.0 + 0.12 * up)
		cv.rotation = lerpf(tilt, 0.0, minf(k * 2.0, 1.0))
		var dim := 1.0 - 0.45 * up * (1.0 if k < 0.5 else -0.5)      # 背面轉暗，正面迎著光
		cv.modulate = Color(dim, dim, dim), 0.0, 1.0, 0.40 if rarity == "common" else 0.52).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func(): cv.modulate = Color.WHITE)


func _face_up(i: int) -> void:
	var entry: Dictionary = card_nodes[i]
	var cv: Control = entry["node"]
	entry["open"] = true
	cv.set_face_down(false)
	cv.rotation = 0.0
	if entry["aura"] != null:
		entry["aura"].material.set_shader_parameter("sweep", 0.0)      # 翻開之後反光會擋到字
	_power(entry, {"common": 0.0, "rare": 0.65, "epic": 0.75, "legendary": 0.9}[entry["data"]["rarity"]])
	slip(cv, CardDB.RARITY_NAMES[str(entry["data"]["rarity"])], str(entry["data"]["rarity"]), 18, Vector2(cv.size.x * 0.5, cv.size.y + 14), _note(entry["data"]))
	refresh_money()
	if card_nodes.all(func(c): return c["open"]):
		_refresh()


static func _note(r: Dictionary) -> String:
	return "新卡" if r["new"] else ("+%d 粉塵" % int(r["dust"]) if int(r["dust"]) > 0 else "擁有 %d 張" % Profile.owned(str(r["id"])))


## 星屑
func _spark(pos: Vector2, rarity: String, k: float) -> void:
	var col := rarity_color(rarity)
	var p := CPUParticles2D.new()
	p.texture = preload("res://assets/textures/ui_star.png")
	p.position = pos
	p.amount = int({"common": 12, "rare": 30, "epic": 54, "legendary": 80}[rarity] * k)
	p.one_shot = true
	p.explosiveness = 0.95
	p.lifetime = 0.9
	p.spread = 180.0
	p.gravity = Vector2(0, 180)
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = CardView.BASE * SCALE * 0.4
	p.initial_velocity_min = 90.0
	p.initial_velocity_max = 380.0 * (0.6 + 0.4 * k)
	p.damping_min = 120.0
	p.damping_max = 220.0
	p.angle_max = 360.0
	var px := 1.0 / maxf(p.texture.get_width(), 1.0)
	p.scale_amount_min = 8.0 * px
	p.scale_amount_max = 26.0 * px
	var g := Gradient.new()
	g.set_color(0, Color.WHITE.lerp(col, 0.4))
	g.set_color(1, Color(col, 0.0))
	g.add_point(0.6, col)
	p.color_ramp = g
	table.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)


# ---------------------------------------------------------------- 史詩與傳說：單獨登場

func _show_card(i: int) -> void:
	showing = i
	var entry: Dictionary = card_nodes[i]
	var cv: Control = entry["node"]
	bar.visible = false
	head.visible = false
	Sfx.play("card_draw", 0.0, 0.8)
	_power(entry, 1.4, 0.2)
	for k in card_nodes.size():                          # 其他的卡沉下去；這一張飛進書裡
		if k != i:
			_fade(card_nodes[k]["node"], false)
	table.move_child(cv, -1)
	var from := cv.position + Vector2(0, -34)
	var tw := cv.create_tween()
	tw.tween_property(cv, "position", cv.position + Vector2(0, -34), 0.18).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(cv, "scale", Vector2.ONE * 1.14, 0.18)
	tw.tween_method(func(k: float):                      # 鏡頭同時在動，書在哪就往哪飛
		cv.position = from.lerp(stage.book_on_screen() - cv.size * 0.5, k) - Vector2(0, 120.0 * sin(PI * k))
		cv.scale = Vector2.ONE * lerpf(1.14, 0.05, k)
		cv.rotation = TAU * k, 0.0, 1.0, 0.46).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_callback(func(): cv.visible = false)
	stage.speed = 1.55 if str(entry["data"]["rarity"]) == "epic" else 1.15
	stage.reveal(entry["data"])
	if not queue.is_empty():
		show_skip(true, _skip_queue)


## 主角在左邊，右邊是放大的卡牌
func _card_plate() -> void:
	var r: Dictionary = card_nodes[showing]["data"]
	var rar := str(r["rarity"])
	new_plate()
	var strip := shade(Vector2(0.5, 0), Vector2(0, 0), 0.82)
	strip.anchor_left = 0.42
	strip.anchor_right = 1.0
	strip.anchor_bottom = 1.0
	plate.add_child(strip)
	var big := 1.82
	var px := CardView.BASE * big
	var cv = CardView.new()
	cv.setup(str(r["id"]), big)
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.pivot_offset = px * 0.5
	cv.position = Vector2(size.x * 0.735 - px.x * 0.5, size.y * 0.5 - px.y * 0.5 + 6)
	var au := _aura(rar, px, 1.0, 0.2)
	(au.material as ShaderMaterial).set_shader_parameter("sweep", 0.35)
	cv.add_child(au)
	plate.add_child(cv)
	cv.scale = Vector2(0.02, 1.12)
	cv.create_tween().tween_property(cv, "scale", Vector2.ONE, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var st := star_row(rar, 40)
	st.alignment = BoxContainer.ALIGNMENT_CENTER
	st.position = Vector2(size.x * 0.735 - 260, cv.position.y - 70)
	st.size = Vector2(520, 44)
	plate.add_child(st)
	enter(st, 1, 0.0)
	enter(slip(plate, CardDB.RARITY_NAMES[rar], rar, 24, Vector2(size.x * 0.735, cv.position.y + px.y + 22), _note(r)), 2, 0.0)
	hint_line(plate, "點一下繼續", 0.735)


func _end_show() -> void:
	clear_plate()
	_back_to_row()
	_face_up(showing)
	showing = -1
	if not queue.is_empty():
		_show_card(queue.pop_front())
		return
	show_skip(false)
	stage.to_cards()
	head.visible = true
	bar.visible = true
	_refresh()


## 沉下去的卡都回到原位
func _back_to_row() -> void:
	for k in card_nodes.size():
		var n: Control = card_nodes[k]["node"]
		n.position = _spot(k)
		n.scale = Vector2.ONE
		n.modulate = Color.WHITE
		n.rotation = 0.0 if card_nodes[k]["open"] or k == showing else _tilt(k)
		if queue.is_empty():
			n.visible = true
			n.modulate.a = 0.0
			n.create_tween().tween_property(n, "modulate:a", 1.0, 0.25)


func _skip_queue() -> void:
	for i in queue:
		_face_up(i)
	queue.clear()
	_end_show()

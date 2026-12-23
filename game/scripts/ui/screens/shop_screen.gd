extends "res://scripts/ui/screens/screen_base.gd"
## 抽卡：花金幣開卡包，逐張翻開。

const GLOW := {"common": 0.0, "rare": 0.6, "epic": 0.85, "legendary": 1.0}

var stage: Control
var buy_btn: Button
var flip_btn: Button
var pack: Control
var results: Array = []
var card_nodes: Array = []
var opening := false


func open(_args := {}) -> void:
	frame("抽卡", 0.66, true)
	stage = Control.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(stage)
	var odds: Dictionary = CardDB.config["pack"]["odds"]
	var parts := []
	for r in ["common", "rare", "epic", "legendary"]:
		parts.append("%s %d%%" % [CardDB.RARITY_NAMES[r], roundi(float(odds[r]) * 100)])
	var tip := dim_label("每包 %d 張，最後一張至少是稀有。機率：%s。超過上限的卡會變成粉塵。" % [int(CardDB.config["pack"]["size"]), "、".join(parts)], 17)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(tip)
	var row := UiTheme.hbox(16)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(row)
	buy_btn = UiTheme.brass(UiTheme.button("", 24, 340, 64))
	buy_btn.set_meta("silent", true)
	buy_btn.pressed.connect(_buy)
	row.add_child(buy_btn)
	flip_btn = UiTheme.button("全部翻開", 22, 200, 64)
	flip_btn.visible = false
	flip_btn.pressed.connect(func():
		for i in card_nodes.size():
			_flip(i, i * 0.16))
	row.add_child(flip_btn)
	stage.resized.connect(_layout)
	_show_pack()
	_refresh()


func _refresh() -> void:
	refresh_money()
	buy_btn.text = "開一包（%d 金幣）" % Profile.pack_price()
	buy_btn.disabled = opening or int(Profile.data["gold"]) < Profile.pack_price()


func _show_pack() -> void:
	if pack != null and is_instance_valid(pack):
		return
	pack = Control.new()
	pack.custom_minimum_size = Vector2(250, 350)
	pack.size = pack.custom_minimum_size
	pack.pivot_offset = pack.size * 0.5
	pack.mouse_filter = Control.MOUSE_FILTER_STOP
	stage.add_child(pack)
	var book := TextureRect.new()                        # 卡包是一本用緞帶與蠟封封好的《基礎魔導概論》
	book.texture = preload("res://assets/textures/card_back.webp")
	book.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	book.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	book.size = pack.size
	book.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in 4:                                          # 書口的紙頁
		var page := Panel.new()
		page.size = pack.size - Vector2(10, 14)
		page.position = Vector2(15 - k * 2.5, 12 - k * 1.5)
		page.add_theme_stylebox_override("panel", UiTheme.box(Color("efe5cb"), Color("6b5a40"), 1, 6, 10 if k == 0 else 0))
		page.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pack.add_child(page)
	pack.add_child(book)
	for r in [Rect2(0, 262, 250, 26), Rect2(188, 0, 26, 350)]:
		var ribbon := Panel.new()
		ribbon.position = r.position
		ribbon.size = r.size
		var rs := UiTheme.box(Color("9c2622"), Color("5a1016"), 1, 0)
		ribbon.add_theme_stylebox_override("panel", rs)
		ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pack.add_child(ribbon)
	var wax := TextureRect.new()
	wax.texture = preload("res://assets/textures/seal_hp.png")
	wax.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wax.position = Vector2(201 - 41, 275 - 41)
	wax.size = Vector2(82, 82)
	wax.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pack.add_child(wax)
	var star := TextureRect.new()
	star.texture = preload("res://assets/textures/ui_star.png")
	star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	star.position = Vector2(201 - 17, 275 - 18)
	star.size = Vector2(34, 34)
	star.modulate = Color("ff9a86")
	star.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pack.add_child(star)
	var t := UiTheme.label("魔法卡包", 26, UiTheme.GOLD_BRIGHT, 800, true)
	t.position = Vector2(0, 26)
	t.size = Vector2(250, 40)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pack.add_child(t)
	pack.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and not buy_btn.disabled:
			_buy())
	_layout()


func _layout() -> void:
	if pack != null and is_instance_valid(pack):
		pack.position = stage.size * 0.5 - pack.size * 0.5
	var w: float = CardView.BASE.x * 1.12
	var h: float = CardView.BASE.y * 1.12
	var gap := 26.0
	var total := w * card_nodes.size() + gap * maxi(card_nodes.size() - 1, 0)
	for i in card_nodes.size():
		var n: Control = card_nodes[i]["node"]
		n.position = Vector2(stage.size.x * 0.5 - total * 0.5 + i * (w + gap), stage.size.y * 0.5 - h * 0.5)


func _buy() -> void:
	if opening:
		return
	results = Profile.open_pack()
	if results.is_empty():
		main.toast("金幣不足，去對戰賺一點吧")
		Sfx.play("error")
		return
	opening = true
	_refresh()
	for c in card_nodes:
		c["node"].queue_free()
	card_nodes.clear()
	flip_btn.visible = false
	_show_pack()
	Sfx.play("coin")
	var tw := pack.create_tween()
	for k in 6:
		tw.tween_property(pack, "rotation", deg_to_rad(4.0 if k % 2 == 0 else -4.0), 0.06)
	tw.tween_property(pack, "rotation", 0.0, 0.05)
	await tw.finished
	Sfx.play("pack_open")
	_burst(stage.size * 0.5, Color("3f9be0"), 70)
	var tw2 := pack.create_tween().set_parallel(true)
	tw2.tween_property(pack, "scale", Vector2(1.5, 1.5), 0.28)
	tw2.tween_property(pack, "modulate:a", 0.0, 0.28)
	await tw2.finished
	pack.queue_free()
	pack = null
	for i in results.size():
		_make_card(i)
	_layout()
	for i in card_nodes.size():
		var n: Control = card_nodes[i]["node"]
		var target := n.position
		n.position = stage.size * 0.5 - n.size * 0.5
		n.modulate.a = 0.0
		var t := n.create_tween().set_parallel(true)
		t.tween_property(n, "position", target, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(i * 0.07)
		t.tween_property(n, "modulate:a", 1.0, 0.2).set_delay(i * 0.07)
	Sfx.play("card_draw")
	flip_btn.visible = true
	opening = false
	_refresh()


func _make_card(i: int) -> void:
	var r: Dictionary = results[i]
	var cv = CardView.new()
	cv.setup(str(r["id"]), 1.12)
	cv.set_face_down(true)
	cv.pivot_offset = cv.custom_minimum_size * 0.5
	stage.add_child(cv)
	var entry := {"node": cv, "data": r, "open": false}
	card_nodes.append(entry)
	cv.pressed.connect(func(_v): _flip(i, 0.0))
	cv.hovered.connect(func(vw, on):
		if not entry["open"]:
			vw.scale = Vector2.ONE * (1.05 if on else 1.0))


func _flip(i: int, delay: float) -> void:
	if i >= card_nodes.size() or card_nodes[i]["open"]:
		return
	var entry: Dictionary = card_nodes[i]
	entry["open"] = true
	var cv: Control = entry["node"]
	var r: Dictionary = entry["data"]
	var rarity := str(r["rarity"])
	var col: Color = CardDB.RARITY_COLORS[rarity]
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
	if not is_instance_valid(cv):
		return
	var tw := cv.create_tween()
	tw.tween_property(cv, "scale", Vector2(0.02, 1.08), 0.13)
	await tw.finished
	if not is_instance_valid(cv):
		return
	cv.set_face_down(false)
	match rarity:
		"legendary":
			Sfx.play("reveal_legendary")
		"epic", "rare":
			Sfx.play("reveal_rare", 0.0 if rarity == "epic" else -4.0, 1.0 if rarity == "epic" else 1.15)
		_:
			Sfx.play("card_play")
	var tw2 := cv.create_tween()
	tw2.tween_property(cv, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if GLOW[rarity] > 0.0:
		_burst(cv.position + cv.size * 0.5, col, int(24 + 60 * GLOW[rarity]))
		var g := Panel.new()
		g.size = cv.size + Vector2(20, 20)
		g.position = Vector2(-10, -10)
		var s := UiTheme.box(Color(col, 0.35), col, 4, 20)
		s.shadow_color = Color(col.r, col.g, col.b, 0.55 * GLOW[rarity])
		s.shadow_size = int(26 * GLOW[rarity])
		g.add_theme_stylebox_override("panel", s)
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		g.show_behind_parent = true
		cv.add_child(g)
	var text: String = "新卡！" if r["new"] else ("+%d 粉塵" % int(r["dust"]) if int(r["dust"]) > 0 else "擁有 %d 張" % Profile.owned(str(r["id"])))
	var tag := UiTheme.label("%s　%s" % [CardDB.RARITY_NAMES[rarity], text], 19, col, 800)
	UiTheme.halo(tag, 7)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.position = Vector2(-20, cv.size.y + 12)
	tag.size = Vector2(cv.size.x + 40, 30)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_child(tag)
	var all_open := true
	for c in card_nodes:
		if not c["open"]:
			all_open = false
	if all_open:
		flip_btn.visible = false
	refresh_money()


func _burst(pos: Vector2, col: Color, amount: int) -> void:
	var p := CPUParticles2D.new()
	p.position = pos
	p.amount = amount
	p.one_shot = true
	p.explosiveness = 0.95
	p.lifetime = 0.9
	p.spread = 180.0
	p.gravity = Vector2(0, 220)
	p.initial_velocity_min = 140.0
	p.initial_velocity_max = 420.0
	p.scale_amount_min = 3.0
	p.scale_amount_max = 7.0
	var g := Gradient.new()
	g.set_color(0, col)
	g.set_color(1, Color(col, 0.0))
	g.add_point(0.7, col.darkened(0.25))
	p.color_ramp = g
	stage.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)

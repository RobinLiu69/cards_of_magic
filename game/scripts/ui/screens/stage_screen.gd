extends "res://scripts/ui/screens/screen_base.gd"
## 以 3D 舞台當背景的畫面（角色召喚、抽卡）共用：夜色上的淺色字、標題列、閃光、點一下跳過。

const HeroPool := preload("res://scripts/core/hero_pool.gd")
const STARS := {"common": 2, "rare": 3, "epic": 4, "legendary": 5}
const SOFT := Color("cfc7e6")
const GILT := Color("ffe3a0")

var stage
var veil: ColorRect                  # 閃光
var catcher: Control                 # 演出時接住點擊
var head: Control
var head_note: Label
var plate: Control = null            # 名牌或結算
var skip_btn: Button


## 依序疊好：舞台、閃光、接點擊的透明層。畫面自己的東西加在後面
func set_stage(s: Node3D) -> void:
	stage = s
	add_child(stage)
	stage.flash.connect(_on_flash)
	veil = ColorRect.new()
	veil.color = Color(1, 1, 1, 0)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)
	catcher = Control.new()
	catcher.set_anchors_preset(Control.PRESET_FULL_RECT)
	catcher.mouse_filter = Control.MOUSE_FILTER_IGNORE
	catcher.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			advance(ev.global_position))
	add_child(catcher)


## 點在畫面空白處
func advance(_at := Vector2.ZERO) -> void:
	pass


func catch_clicks(on: bool) -> void:
	catcher.mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE


func _on_flash(color: Color, strength: float) -> void:
	veil.color = Color(color, minf(strength, 0.9))
	veil.create_tween().tween_property(veil, "color:a", 0.0, 0.45).set_ease(Tween.EASE_OUT)


func clear_plate() -> void:
	if plate != null:
		plate.queue_free()
		plate = null


func new_plate() -> Control:
	clear_plate()
	plate = Control.new()
	plate.set_anchors_preset(Control.PRESET_FULL_RECT)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(plate)
	if skip_btn != null:
		move_child(skip_btn, -1)
	return plate


func show_skip(on: bool, then := Callable()) -> void:
	if skip_btn != null:
		skip_btn.queue_free()
		skip_btn = null
	if on:
		skip_btn = UiTheme.button("全部跳過", 19, 140, 46)
		skip_btn.anchor_left = 1.0
		skip_btn.anchor_right = 1.0
		skip_btn.offset_left = -176
		skip_btn.offset_right = -36
		skip_btn.offset_top = 22
		skip_btn.offset_bottom = 68
		skip_btn.pressed.connect(then)
		add_child(skip_btn)


# ---------------------------------------------------------------- 零件

static func shade(from: Vector2, to: Vector2, strength: float) -> TextureRect:
	var r := TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(0.04, 0.04, 0.11, strength))
	g.set_color(1, Color(0.04, 0.04, 0.11, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = from
	gt.fill_to = to
	r.texture = gt
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## 夜色上的字：淺色、描深色邊
static func pale(text: String, size: int, color := UiTheme.CREAM, weight := 600, serif := false) -> Label:
	var l := UiTheme.label(text, size, color, weight, serif)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.13, 0.9))
	l.add_theme_constant_override("outline_size", maxi(5, int(size * 0.16)))
	return l


static func bright(c: Color) -> Color:
	return Color.from_hsv(c.h, minf(c.s, 0.55), 1.0)


static func rarity_color(r: String) -> Color:
	return {"common": Color("d8cfc0"), "rare": Color("8fd2ff"), "epic": Color("d3a4ff"), "legendary": Color("ffd873")}[r]


static func star_row(rarity: String, px: float) -> HBoxContainer:
	var h := UiTheme.hbox(int(px * 0.12))
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in STARS[rarity]:
		var s := TextureRect.new()
		s.texture = preload("res://assets/textures/ui_star.png")
		s.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		s.custom_minimum_size = Vector2(px, px)
		s.modulate = rarity_color(rarity)
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(s)
	return h


func build_head(title: String) -> void:
	var strip := shade(Vector2(0, 0), Vector2(0, 1), 0.78)
	strip.anchor_right = 1.0
	strip.offset_bottom = 120
	head = strip
	add_child(strip)
	var h := UiTheme.hbox(18)
	h.anchor_right = 1.0
	h.offset_left = 36
	h.offset_right = -36
	h.offset_top = 20
	h.offset_bottom = 74
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(h)
	back_button = UiTheme.button("← 返回", 20, 120, 48)
	back_button.pressed.connect(go_back)
	h.add_child(back_button)
	h.add_child(pale(title, 38, GILT, 900, true))
	head_note = pale("", 21, SOFT, 600)
	head_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_note.size_flags_vertical = Control.SIZE_FILL
	head_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(head_note)
	money_label = pale("", 22, GILT, 700)
	h.add_child(money_label)


## 一張小紙條，寫稀有度和是不是新卡。center 是紙條頂端的中點
func slip(parent: Control, text: String, rarity: String, font_size: int, center: Vector2, extra := "") -> Control:
	var p := UiTheme.panel("ui_slip")
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := center_row(10)
	p.add_child(h)
	h.add_child(UiTheme.label(text, font_size, CardDB.RARITY_COLORS[rarity].darkened(0.18), 800))
	if extra != "":
		h.add_child(UiTheme.label(extra, font_size, UiTheme.TEXT, 700))
	parent.add_child(p)
	p.size = p.get_combined_minimum_size()
	p.position = center - Vector2(p.size.x * 0.5, 0)
	return p


## 畫面底部的一疊東西（往上長），背後襯一片夜色
func bottom_box(parent: Control, height: float, sep := 10) -> VBoxContainer:
	var strip := shade(Vector2(0, 0.35), Vector2(0, 0), 0.90)
	strip.anchor_right = 1.0
	strip.anchor_top = 1.0
	strip.anchor_bottom = 1.0
	strip.offset_top = -height - 90
	parent.add_child(strip)
	var v := UiTheme.vbox(sep)
	v.anchor_right = 1.0
	v.anchor_top = 1.0
	v.anchor_bottom = 1.0
	v.offset_top = -height
	v.offset_bottom = -22
	v.alignment = BoxContainer.ALIGNMENT_END
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(v)
	return v


static func center_row(sep := 20) -> HBoxContainer:
	var h := UiTheme.hbox(sep)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


## 依序滑進來
func enter(c: Control, i: int, dx := 46.0) -> void:
	c.modulate.a = 0.0
	c.create_tween().tween_property(c, "modulate:a", 1.0, 0.28).set_delay(i * 0.07)
	if dx != 0.0:
		(func():
			if not is_instance_valid(c):
				return
			var x := c.position.x
			c.position.x = x + dx
			c.create_tween().tween_property(c, "position:x", x, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(i * 0.07)).call_deferred()


func rule_line(color: Color, width: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, 9)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for y in [[1.0, 3.0], [6.0, 1.0]]:
		var r := ColorRect.new()
		r.color = color
		r.position = Vector2(0, y[0])
		r.size = Vector2(0, y[1])
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(r)
		r.create_tween().tween_property(r, "size:x", width, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	return c


## 底下一明一暗的提示
func hint_line(parent: Control, text: String, at := 0.5) -> void:
	var more := pale(text, 19, SOFT, 500)
	more.anchor_left = at
	more.anchor_right = at
	more.anchor_top = 1.0
	more.anchor_bottom = 1.0
	more.offset_left = -300
	more.offset_right = 300
	more.offset_top = -52
	more.offset_bottom = -20
	more.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(more)
	var tw := more.create_tween().set_loops()
	tw.tween_property(more, "modulate:a", 0.35, 0.9).set_trans(Tween.TRANS_SINE)
	tw.tween_property(more, "modulate:a", 1.0, 0.9).set_trans(Tween.TRANS_SINE)

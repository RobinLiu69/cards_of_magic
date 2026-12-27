extends Control
## 選單畫面的共用底層：紙色背景、標題列、返回鈕、金幣顯示。

const UiTheme := preload("res://scripts/ui/ui_theme.gd")
const CardView := preload("res://scripts/ui/card_view.gd")
const PortraitView := preload("res://scripts/ui/portrait_view.gd")
const DeckTile := preload("res://scripts/ui/deck_tile.gd")
const DeckRules := preload("res://scripts/core/deck_rules.gd")

var main
var back_to := "menu"
var body: VBoxContainer
var money_label: Label
var back_button: Button


func open(_args := {}) -> void:
	pass


func go_back() -> void:
	main.show_screen(back_to)


## 清空並建立標準版面：暗幕、標題列、內容區（body）
func frame(title_text: String, dim := 0.62, show_money := false) -> void:
	for c in get_children():
		c.queue_free()
	var bg := ColorRect.new()                             # 背景的穿堂淡進紙裡
	bg.color = Color(UiTheme.PAPER, clampf(dim + 0.16, 0.0, 0.92))
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bg)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, 36)
	m.add_theme_constant_override("margin_top", 20)
	m.add_theme_constant_override("margin_bottom", 24)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(m)
	body = UiTheme.vbox(14)
	m.add_child(body)
	var head := UiTheme.hbox(18)
	body.add_child(head)
	var back := UiTheme.button("← 返回", 20, 120, 48)
	back.pressed.connect(go_back)
	back_button = back
	head.add_child(back)
	var tl := UiTheme.title(title_text, 38)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tl)
	money_label = UiTheme.halo(UiTheme.label("", 22, UiTheme.HEAD, 700))
	money_label.visible = show_money
	head.add_child(money_label)
	refresh_money()


func refresh_money() -> void:
	if money_label != null:
		money_label.text = "金幣 %d　　粉塵 %d" % [int(Profile.data["gold"]), int(Profile.data["dust"])]


func section(title_text: String, expand := true) -> VBoxContainer:
	var p := UiTheme.panel()
	if expand:
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var v := UiTheme.vbox(10)
	p.add_child(v)
	if title_text != "":
		v.add_child(UiTheme.label(title_text, 22, UiTheme.HEAD, 700, true))
	v.set_meta("panel", p)
	return v


## 還沒打完的連線對戰：回到對戰、放棄。on_forget 在放棄之後呼叫，用來重畫這一頁
func return_row(on_forget: Callable) -> Control:
	var v := UiTheme.vbox(8)
	v.add_child(dim_label("%s的房間。你不在的時候由電腦代打。" % str(Net.ticket["host"]), 16, 316))
	var h := UiTheme.hbox(10)
	v.add_child(h)
	var go := UiTheme.brass(UiTheme.button("回到對戰", 22, 200, 50))
	go.pressed.connect(main.return_to_match)
	h.add_child(go)
	var drop := UiTheme.button("放棄", 18, 90, 50)
	drop.pressed.connect(func(): main.confirm("放棄之後就回不去這場對戰了，確定嗎？", func():
		Net.forget_match()
		on_forget.call(), "放棄"))
	h.add_child(drop)
	return v


func scroll_box(parent: Control, sep := 8) -> VBoxContainer:
	var s := ScrollContainer.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(s)
	var v := UiTheme.vbox(sep)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(v)
	return v


func dim_label(text: String, size := 16, width := 0.0) -> Label:
	var l := UiTheme.label(text, size, UiTheme.TEXT_DIM, 500)
	if width > 0.0:
		l.text = UiTheme.wrap_cjk(text, UiTheme.font(500), size, width)
	return l


## 一排互斥按鈕；回傳 HBoxContainer，選中時呼叫 on_pick(index)
func toggle_row(options: Array, selected: int, on_pick: Callable, font_size := 19, min_w := 90) -> HBoxContainer:
	var h := UiTheme.hbox(8)
	var buttons := []
	for i in options.size():
		var b := UiTheme.button(str(options[i]), font_size, min_w, 44)
		b.toggle_mode = true
		b.button_pressed = i == selected
		for k in ["pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(k, UiTheme.skin("ui_brass"))
		for k in ["font_pressed_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(k, UiTheme.TEXT)
		b.toggled.connect(func(on: bool): b.add_theme_constant_override("outline_size", 0 if on else 4))
		if b.button_pressed:
			b.add_theme_constant_override("outline_size", 0)
		buttons.append(b)
		h.add_child(b)
	for i in buttons.size():
		var idx := i
		(buttons[i] as Button).pressed.connect(func():
			for k in buttons.size():
				buttons[k].button_pressed = k == idx
			on_pick.call(idx))
	return h


## 牌組選擇清單（點選即設為出戰牌組）
func deck_picker(parent: Control, on_change: Callable) -> void:
	var list := scroll_box(parent)
	var tiles := []
	for i in Profile.decks().size():
		var d: Dictionary = Profile.decks()[i]
		var tile = DeckTile.new()
		tile.setup(d, i, i == int(Profile.data["selected_deck"]))
		list.add_child(tile)
		tiles.append(tile)
		tile.pressed.connect(func(index):
			Profile.data["selected_deck"] = index
			Profile.save_profile()
			for tt in tiles:
				tt.set_selected(tt.index == index)
			Sfx.play("ui_click")
			on_change.call())
	if tiles.is_empty():
		list.add_child(dim_label("還沒有牌組，請先到「牌組」建立。"))


## 目前選用牌組的問題（空字串 = 可用）
func selected_deck_error() -> String:
	var d: Dictionary = Profile.selected_deck()
	if d.is_empty():
		return "還沒有牌組"
	var errs: Array = Profile.deck_errors(d)
	return "" if errs.is_empty() else str(errs[0])


var _preview: Control = null


## 滑鼠停在小卡上時，在旁邊顯示放大的卡牌
func attach_preview(cv: Control, zoom := 1.35) -> void:
	cv.hovered.connect(func(vw, on):
		vw.set_highlight(on)
		_clear_preview()
		if not on:
			return
		var big = CardView.new()
		big.setup(vw.card_id, zoom)
		big.mouse_filter = Control.MOUSE_FILTER_IGNORE
		big.top_level = true
		big.z_index = 50
		add_child(big)
		var r: Rect2 = vw.get_global_rect()
		var ss := get_viewport_rect().size
		var x := r.end.x + 14.0
		if x + big.size.x > ss.x - 8.0:
			x = r.position.x - big.size.x - 14.0
		big.global_position = Vector2(x, clampf(r.get_center().y - big.size.y * 0.5, 8.0, ss.y - big.size.y - 8.0))
		_preview = big)
	cv.tree_exiting.connect(_clear_preview)


func _clear_preview() -> void:
	if _preview != null and is_instance_valid(_preview):
		_preview.queue_free()
	_preview = null

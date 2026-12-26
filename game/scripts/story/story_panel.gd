extends Control
## 故事的文字框：閱讀畫面與劇情對戰共用。逐字顯示；點一下先補完整段，再點才到下一段。

signal advance
signal back
signal leave

const UiTheme := preload("res://scripts/ui/ui_theme.gd")
const SIZE := 27
const WIDTH := 1360.0
const HEIGHT := 232.0
const CPS := 34.0                  # 每秒顯示幾個字
const AUTO_WAIT := 1.4             # 自動播放：整段出現後的停頓，另外再依字數加長

var text_box: RichTextLabel
var title_label: Label
var page_label: Label
var hint: Label
var auto_button: Button
var back_button: Button
var auto := false
var _shown := 0.0
var _total := 0
var _hold := 0.0
var _in_battle := false


## in_battle：對戰中的過場，只能往下看
func setup(title_text: String, in_battle := false) -> void:
	_in_battle = in_battle
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var p := UiTheme.panel()
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.anchor_top = 1.0
	p.anchor_bottom = 1.0
	p.offset_left = -WIDTH * 0.5
	p.offset_right = WIDTH * 0.5
	p.offset_top = -HEIGHT - 18
	p.offset_bottom = -18
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(p)
	var v := UiTheme.vbox(4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	var h := UiTheme.hbox(14)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(h)
	title_label = UiTheme.label(title_text, 20, UiTheme.HEAD, 700, true)
	h.add_child(title_label)
	page_label = UiTheme.label("", 17, UiTheme.TEXT_DIM, 500)
	page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_label.size_flags_vertical = Control.SIZE_FILL
	page_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(page_label)
	if not in_battle:
		back_button = UiTheme.button("上一頁", 17, 96, 38)
		back_button.pressed.connect(func(): back.emit())
		h.add_child(back_button)
		auto_button = UiTheme.button("自動播放", 17, 112, 38)
		auto_button.pressed.connect(func(): set_auto(not auto))
		h.add_child(auto_button)
		var lv := UiTheme.button("離開", 17, 84, 38)
		lv.pressed.connect(func(): leave.emit())
		h.add_child(lv)
	text_box = RichTextLabel.new()
	text_box.bbcode_enabled = false
	text_box.scroll_active = false
	text_box.autowrap_mode = TextServer.AUTOWRAP_OFF
	text_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text_box.add_theme_font_size_override("normal_font_size", SIZE)
	text_box.add_theme_constant_override("line_separation", 5)
	v.add_child(text_box)
	hint = UiTheme.label("▼", 18, UiTheme.HEAD, 700)
	hint.anchor_left = 0.5
	hint.anchor_top = 1.0
	hint.offset_left = WIDTH * 0.5 - 58
	hint.offset_top = -56
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint)


func set_auto(on: bool) -> void:
	auto = on
	_hold = 0.0
	if on:
		UiTheme.brass(auto_button)
	else:
		UiTheme.unbrass(auto_button)


## 顯示一段文字；引號裡的話換成深藍色
func show_text(text: String, head := "", page := "") -> void:
	page_label.text = page
	text_box.clear()
	var body := UiTheme.wrap_cjk(head + text, UiTheme.font(500), SIZE, WIDTH - 84.0)
	var quoted := 0
	for ch in body:
		if ch == "「":
			quoted += 1
			if quoted == 1:
				text_box.push_color(UiTheme.HEAD)
		text_box.add_text(ch)
		if ch == "」" and quoted > 0:
			quoted -= 1
			if quoted == 0:
				text_box.pop()
	_total = text_box.get_total_character_count()
	_shown = 0.0
	_hold = 0.0
	text_box.visible_characters = 0
	hint.visible = false


func typing() -> bool:
	return _shown < _total


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if typing():
		_shown = minf(_shown + delta * CPS, _total)
		text_box.visible_characters = int(_shown) if typing() else -1
	else:
		hint.visible = true
		hint.modulate.a = 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.005)
		if auto:
			_hold += delta
			if _hold > AUTO_WAIT + _total * 0.045:
				_hold = 0.0
				advance.emit()


func next() -> void:
	if typing():
		_shown = _total
		text_box.visible_characters = -1
		return
	_hold = 0.0
	Sfx.play("card_draw", -8.0, 0.9)
	advance.emit()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		next()


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_pressed() or event.is_echo():
		return
	match (event as InputEventKey).keycode:
		KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_RIGHT:
			get_viewport().set_input_as_handled()
			next()
		KEY_LEFT:
			if not _in_battle:
				get_viewport().set_input_as_handled()
				back.emit()

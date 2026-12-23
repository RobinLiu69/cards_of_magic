extends RefCounted
## 介面主題：羊皮紙、墨水、深藍皮革與黃銅。貼圖由 scripts/ui_textures.py 產生。

const KAI := "res://assets/fonts/BookKai-Regular.ttf"
const KAI_BOLD := "res://assets/fonts/BookKai-Bold.ttf"
const SERIF := "res://assets/fonts/BookSerif.ttf"
const TEX := "res://assets/textures/%s.png"

const PAPER := Color("e8dcbd")
const TEXT := Color("2b2230")            # 墨
const TEXT_DIM := Color("6b5b45")        # 淡墨
const HEAD := Color("1f3566")            # 標題：帝國深藍
const CREAM := Color("f6ecd2")           # 皮革與深色底上的字
const GOLD := Color("a8782a")
const GOLD_BRIGHT := Color("d9a63a")
const MANA := Color("2f9be8")            # 可以使用、可以點選
const DANGER := Color("a3261d")
const GOOD := Color("3d6b22")

## 九宮格貼圖：[邊界, 內距(左右), 內距(上下), 影子外擴]
const SKIN := {
	"ui_page": [46, 38, 32, 14],
	"ui_slip": [20, 17, 12, 7],
	"ui_slip_on": [20, 17, 12, 7],
	"ui_field": [14, 14, 9, 2],
	"ui_btn": [24, 22, 12, 5],
	"ui_btn_hover": [24, 22, 12, 5],
	"ui_btn_down": [24, 22, 12, 5],
	"ui_btn_off": [24, 22, 12, 5],
	"ui_brass": [24, 22, 12, 5],
	"ui_brass_hover": [24, 22, 12, 5],
	"ui_brass_glow": [28, 26, 16, 9],
}

static var _fonts := {}
static var _skins := {}


static func _load_font(path: String) -> Font:
	if _fonts.has(path):
		return _fonts[path]
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(["Noto Serif CJK TC", "PMingLiU", "Songti TC", "Noto Sans CJK TC", "Microsoft JhengHei", "PingFang TC", "sans-serif"])
	var f: Font = sys
	if ResourceLoader.exists(path):
		f = load(path)
		var fallbacks: Array[Font] = []
		if path == SERIF and ResourceLoader.exists(KAI_BOLD):
			fallbacks.append(load(KAI_BOLD))
		fallbacks.append(sys)
		f.fallbacks = fallbacks
	_fonts[path] = f
	return f


## 內文用楷體，標題（serif）用明體。明體只有一種粗細，800 以上略微加粗
static func font(weight := 500, serif := false) -> Font:
	if not serif:
		return _load_font(KAI_BOLD if weight >= 600 else KAI)
	if weight < 800:
		return _load_font(SERIF)
	var key := "serif_bold"
	if not _fonts.has(key):
		var fv := FontVariation.new()
		fv.base_font = _load_font(SERIF)
		fv.variation_embolden = 0.45
		_fonts[key] = fv
	return _fonts[key]


## 紙張、皮革、黃銅的九宮格樣式
static func skin(name: String) -> StyleBoxTexture:
	if _skins.has(name):
		return _skins[name]
	var d: Array = SKIN[name]
	var s := StyleBoxTexture.new()
	s.texture = load(TEX % name)
	s.set_texture_margin_all(d[0])
	s.set_expand_margin_all(d[3])
	s.content_margin_left = d[1] - d[3]
	s.content_margin_right = d[1] - d[3]
	s.content_margin_top = d[2] - d[3]
	s.content_margin_bottom = d[2] - d[3]
	_skins[name] = s
	return s


static func box(bg: Color, border := GOLD, width := 2, radius := 4, shadow := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	if shadow > 0:
		s.shadow_color = Color(0.16, 0.11, 0.08, 0.4)
		s.shadow_size = shadow
	s.anti_aliasing = true
	return s


static func build() -> Theme:
	var t := Theme.new()
	t.default_font = font(500)
	t.default_font_size = 20
	t.set_color("font_color", "Label", TEXT)
	for cls in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", cls, skin("ui_btn"))
		t.set_stylebox("hover", cls, skin("ui_btn_hover"))
		t.set_stylebox("pressed", cls, skin("ui_btn_down"))
		t.set_stylebox("hover_pressed", cls, skin("ui_btn_down"))
		t.set_stylebox("disabled", cls, skin("ui_btn_off"))
		t.set_stylebox("focus", cls, StyleBoxEmpty.new())
		t.set_color("font_color", cls, CREAM)
		t.set_color("font_hover_color", cls, Color.WHITE)
		t.set_color("font_pressed_color", cls, Color("e8d3a0"))
		t.set_color("font_hover_pressed_color", cls, Color("e8d3a0"))
		t.set_color("font_disabled_color", cls, Color("dcd2ba"))
		t.set_color("font_focus_color", cls, CREAM)
		t.set_color("font_outline_color", cls, Color(0.07, 0.08, 0.16, 0.75))
		t.set_constant("outline_size", cls, 4)
	t.set_stylebox("panel", "Panel", skin("ui_page"))
	t.set_stylebox("panel", "PanelContainer", skin("ui_page"))
	t.set_stylebox("normal", "LineEdit", skin("ui_field"))
	t.set_stylebox("focus", "LineEdit", skin("ui_field"))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", Color(TEXT_DIM, 0.75))
	t.set_color("caret_color", "LineEdit", HEAD)
	t.set_color("selection_color", "LineEdit", Color(HEAD, 0.28))
	t.set_stylebox("normal", "SpinBox", skin("ui_field"))
	t.set_stylebox("panel", "PopupMenu", skin("ui_slip"))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", CREAM)
	t.set_stylebox("hover", "PopupMenu", box(HEAD, HEAD, 0, 2))
	t.set_constant("v_separation", "PopupMenu", 8)
	t.set_stylebox("panel", "TooltipPanel", box(Color("f4ead0"), Color("5d4526"), 1, 2, 4))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font_size("font_size", "TooltipLabel", 17)
	var rail := StyleBoxFlat.new()
	rail.bg_color = Color("b9a57c")
	rail.border_color = Color("5d4526")
	rail.set_border_width_all(1)
	rail.set_corner_radius_all(3)
	rail.content_margin_top = 4
	rail.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", rail)
	var filled := rail.duplicate()
	filled.bg_color = HEAD
	t.set_stylebox("grabber_area", "HSlider", filled)
	t.set_stylebox("grabber_area_highlight", "HSlider", filled)
	for k in ["grabber", "grabber_highlight", "grabber_disabled"]:
		t.set_icon(k, "HSlider", load(TEX % "ui_knob"))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.36, 0.27, 0.15, 0.16)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 5
	sb.content_margin_right = 5
	var sg := StyleBoxFlat.new()
	sg.bg_color = Color("8d6a27")
	sg.border_color = Color("5a3f12")
	sg.set_border_width_all(1)
	sg.set_corner_radius_all(4)
	for cls in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", cls, sb)
		for k in ["grabber", "grabber_highlight", "grabber_pressed"]:
			t.set_stylebox(k, cls, sg)
	for cls in ["CheckBox", "CheckButton"]:
		for k in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			t.set_stylebox(k, cls, StyleBoxEmpty.new())
		for k in ["font_color", "font_pressed_color", "font_focus_color"]:
			t.set_color(k, cls, TEXT)
		for k in ["font_hover_color", "font_hover_pressed_color"]:
			t.set_color(k, cls, HEAD)
		t.set_icon("checked", cls, load(TEX % "ui_switch_on"))
		t.set_icon("unchecked", cls, load(TEX % "ui_switch_off"))
		t.set_constant("h_separation", cls, 10)
	t.set_stylebox("normal", "RichTextLabel", StyleBoxEmpty.new())
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_font("normal_font", "RichTextLabel", font(500))
	t.set_font("bold_font", "RichTextLabel", font(800))
	t.set_font_size("normal_font_size", "RichTextLabel", 18)
	t.set_font_size("bold_font_size", "RichTextLabel", 18)
	return t


static func label(text: String, size := 20, color := TEXT, weight := 500, serif := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(weight, serif))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func title(text: String, size := 48) -> Label:
	return halo(label(text, size, HEAD, 900, true), maxi(6, int(size * 0.2)))


## 疊在畫面上的字：外圍描一圈紙色，任何背景都讀得到
static func halo(l: Label, width := 8) -> Label:
	l.add_theme_color_override("font_outline_color", Color("f4ead0"))
	l.add_theme_constant_override("outline_size", width)
	return l


## 把鮮豔的顏色壓成印在紙上的墨色
static func inked(c: Color) -> Color:
	if c.s < 0.12:
		return TEXT if c.v > 0.5 else c
	return Color.from_hsv(c.h, clampf(c.s * 1.25 + 0.15, 0.0, 0.92), minf(c.v, 0.52))


static func button(text: String, size := 22, min_w := 0, min_h := 52) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", font(700))
	b.add_theme_font_size_override("font_size", size)
	b.custom_minimum_size = Vector2(min_w, min_h)
	b.focus_mode = Control.FOCUS_NONE
	return b


static func panel(name := "ui_page") -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", skin(name))
	return p


## 黃銅牌樣式的按鈕（主要動作）
static func brass(b: Button, glow := false) -> Button:
	b.add_theme_stylebox_override("normal", skin("ui_brass_glow" if glow else "ui_brass"))
	b.add_theme_stylebox_override("hover", skin("ui_brass_hover"))
	b.add_theme_stylebox_override("pressed", skin("ui_brass"))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, TEXT)
	b.add_theme_color_override("font_outline_color", Color(1.0, 0.93, 0.72, 0.55))
	return b


static func unbrass(b: Button) -> void:
	for k in ["normal", "hover", "pressed"]:
		b.remove_theme_stylebox_override(k)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_outline_color"]:
		b.remove_theme_color_override(k)


static func vbox(sep := 10) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func hbox(sep := 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func spacer(w := 0, h := 0, expand := false) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, h)
	if expand:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


const NO_LINE_START := "，。、；：！？）」』》〉】％%…·,.;:!?)]}×"
const NO_LINE_END := "（「『《〈【([{"


## 中文斷行：逐字量寬度換行，並避免標點落在行首、左括號落在行尾
static func wrap_cjk(text: String, f: Font, size: int, width: float) -> String:
	var out := []
	for para in text.split("\n"):
		var line := ""
		for i in para.length():
			var ch: String = para[i]
			if line != "" and f.get_string_size(line + ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
				var cut := line.length()
				# 往前找允許斷行的位置：後面不能以標點開頭、前面不能以左括號結尾，也不拆開數字
				while cut > 1 and not _can_break(line[cut - 1], line[cut] if cut < line.length() else ch):
					cut -= 1
				if cut <= 1:
					cut = line.length()
				out.append(line.left(cut))
				line = line.substr(cut)
			line += ch
		out.append(line)
	return "\n".join(out)


static func _can_break(before: String, after: String) -> bool:
	if NO_LINE_START.contains(after) or NO_LINE_END.contains(before):
		return false
	return not (_is_word(before) and _is_word(after))


static func _is_word(ch: String) -> bool:
	var c := ch.unicode_at(0)
	return (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or ch == "+" or ch == "/" or ch == "-"


## 把一串短標籤排成多行，只在標籤之間換行
static func wrap_tokens(tokens: Array, f: Font, size: int, width: float, sep := "　") -> String:
	var lines := []
	var line := ""
	for tk in tokens:
		var candidate: String = str(tk) if line == "" else line + sep + str(tk)
		if line != "" and f.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
			lines.append(line)
			line = str(tk)
		else:
			line = candidate
	if line != "":
		lines.append(line)
	return "\n".join(lines)

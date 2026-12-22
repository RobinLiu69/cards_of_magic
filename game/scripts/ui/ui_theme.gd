extends RefCounted
## 奇幻風格 UI 主題（以程式產生）。

const SANS_PATH := "res://assets/fonts/NotoSansTC-Game.ttf"
const SERIF_PATH := "res://assets/fonts/NotoSerifTC-Game.ttf"

const BG := Color(0.055, 0.043, 0.1)
const PANEL := Color(0.085, 0.063, 0.16, 0.94)
const PANEL_LIGHT := Color(0.14, 0.105, 0.24, 0.96)
const GOLD := Color(0.83, 0.66, 0.31)
const GOLD_BRIGHT := Color(1.0, 0.86, 0.5)
const TEXT := Color(0.95, 0.91, 0.82)
const TEXT_DIM := Color(0.7, 0.66, 0.6)
const ACCENT := Color(0.55, 0.38, 1.0)
const DANGER := Color(0.9, 0.3, 0.3)
const GOOD := Color(0.4, 0.85, 0.45)

static var _fonts := {}


static func _base_font(path: String) -> Font:
	if _fonts.has(path):
		return _fonts[path]
	var f: Font = null
	if ResourceLoader.exists(path):
		f = load(path)
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(["Noto Sans CJK TC", "Microsoft JhengHei", "PingFang TC", "Noto Sans TC", "sans-serif"])
	if f == null:
		f = sys
	else:
		var fallbacks: Array[Font] = [sys]
		f.fallbacks = fallbacks
	_fonts[path] = f
	return f


static func font(weight := 500, serif := false) -> Font:
	var key := "%s:%d" % ["serif" if serif else "sans", weight]
	if _fonts.has(key):
		return _fonts[key]
	var fv := FontVariation.new()
	fv.base_font = _base_font(SERIF_PATH if serif else SANS_PATH)
	fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	_fonts[key] = fv
	return fv


static func box(bg: Color, border := GOLD, width := 2, radius := 10, shadow := 0) -> StyleBoxFlat:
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
		s.shadow_color = Color(0, 0, 0, 0.55)
		s.shadow_size = shadow
	s.anti_aliasing = true
	return s


static func build() -> Theme:
	var t := Theme.new()
	t.default_font = font(500)
	t.default_font_size = 20
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.8))
	t.set_constant("outline_size", "Label", 0)

	var bn := box(Color(0.16, 0.12, 0.28), GOLD.darkened(0.15), 2, 9, 4)
	var bh := box(Color(0.24, 0.17, 0.42), GOLD_BRIGHT, 2, 9, 6)
	var bp := box(Color(0.1, 0.075, 0.18), GOLD, 2, 9, 2)
	var bd := box(Color(0.12, 0.11, 0.15, 0.8), Color(0.35, 0.33, 0.38), 2, 9, 0)
	var bf := box(Color(0, 0, 0, 0), GOLD_BRIGHT, 2, 9, 0)
	for cls in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", cls, bn)
		t.set_stylebox("hover", cls, bh)
		t.set_stylebox("pressed", cls, bp)
		t.set_stylebox("disabled", cls, bd)
		t.set_stylebox("focus", cls, bf)
		t.set_color("font_color", cls, TEXT)
		t.set_color("font_hover_color", cls, GOLD_BRIGHT)
		t.set_color("font_pressed_color", cls, GOLD)
		t.set_color("font_disabled_color", cls, Color(0.5, 0.48, 0.5))
		t.set_color("font_focus_color", cls, TEXT)
	t.set_stylebox("panel", "Panel", box(PANEL, GOLD.darkened(0.25), 2, 14, 8))
	t.set_stylebox("panel", "PanelContainer", box(PANEL, GOLD.darkened(0.25), 2, 14, 8))
	var le := box(Color(0.05, 0.04, 0.09), GOLD.darkened(0.3), 2, 7)
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", box(Color(0.06, 0.05, 0.11), GOLD_BRIGHT, 2, 7))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_stylebox("normal", "SpinBox", le)
	var pop := box(Color(0.1, 0.08, 0.18, 0.98), GOLD.darkened(0.2), 2, 8, 6)
	t.set_stylebox("panel", "PopupMenu", pop)
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", GOLD_BRIGHT)
	t.set_stylebox("hover", "PopupMenu", box(Color(0.25, 0.18, 0.42), GOLD, 1, 6))
	t.set_stylebox("panel", "TooltipPanel", box(Color(0.08, 0.06, 0.14, 0.97), GOLD, 1, 6))
	t.set_color("font_color", "TooltipLabel", TEXT)
	var sl := StyleBoxFlat.new()
	sl.bg_color = Color(0.2, 0.16, 0.32)
	sl.set_corner_radius_all(4)
	sl.content_margin_top = 4
	sl.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", sl)
	var gr := StyleBoxFlat.new()
	gr.bg_color = GOLD
	gr.set_corner_radius_all(4)
	t.set_stylebox("grabber_area", "HSlider", gr)
	t.set_stylebox("grabber_area_highlight", "HSlider", gr)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.05, 0.1, 0.6)
	sb.set_corner_radius_all(4)
	t.set_stylebox("scroll", "VScrollBar", sb)
	var sg := StyleBoxFlat.new()
	sg.bg_color = GOLD.darkened(0.3)
	sg.set_corner_radius_all(4)
	t.set_stylebox("grabber", "VScrollBar", sg)
	t.set_stylebox("grabber_highlight", "VScrollBar", sg)
	t.set_stylebox("grabber_pressed", "VScrollBar", sg)
	t.set_color("font_color", "CheckBox", TEXT)
	t.set_color("font_hover_color", "CheckBox", GOLD_BRIGHT)
	t.set_color("font_color", "CheckButton", TEXT)
	var tabsel := box(Color(0.22, 0.16, 0.38), GOLD_BRIGHT, 2, 8)
	var tabun := box(Color(0.1, 0.08, 0.17), GOLD.darkened(0.4), 2, 8)
	t.set_stylebox("tab_selected", "TabBar", tabsel)
	t.set_stylebox("tab_unselected", "TabBar", tabun)
	t.set_stylebox("tab_hovered", "TabBar", box(Color(0.18, 0.13, 0.3), GOLD, 2, 8))
	t.set_color("font_selected_color", "TabBar", GOLD_BRIGHT)
	t.set_color("font_unselected_color", "TabBar", TEXT_DIM)
	t.set_color("font_hovered_color", "TabBar", TEXT)
	t.set_stylebox("panel", "TabContainer", box(PANEL, GOLD.darkened(0.3), 2, 10))
	t.set_stylebox("tab_selected", "TabContainer", tabsel)
	t.set_stylebox("tab_unselected", "TabContainer", tabun)
	t.set_stylebox("tab_hovered", "TabContainer", box(Color(0.18, 0.13, 0.3), GOLD, 2, 8))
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
	var l := label(text, size, GOLD_BRIGHT, 900, true)
	l.add_theme_color_override("font_outline_color", Color(0.15, 0.05, 0.2))
	l.add_theme_constant_override("outline_size", 10)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("shadow_offset_y", 4)
	return l


static func button(text: String, size := 22, min_w := 0, min_h := 52) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", font(700))
	b.add_theme_font_size_override("font_size", size)
	b.custom_minimum_size = Vector2(min_w, min_h)
	b.focus_mode = Control.FOCUS_NONE
	return b


static func panel(bg := PANEL, border := GOLD.darkened(0.25), radius := 14) -> PanelContainer:
	var p := PanelContainer.new()
	var s := box(bg, border, 2, radius, 10)
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 14
	s.content_margin_bottom = 14
	p.add_theme_stylebox_override("panel", s)
	return p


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

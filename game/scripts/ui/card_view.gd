extends Control
## 2D 卡牌外觀（手牌、組牌、抽卡、收藏共用）。基準尺寸 200×290，以 card_scale 縮放。

signal pressed(view)
signal right_pressed(view)
signal hovered(view, on)

const UiTheme := preload("res://scripts/ui/ui_theme.gd")
const CardArt := preload("res://scripts/ui/card_art.gd")
const BASE := Vector2(200, 290)

static var _grad_cache := {}
static var _fit_cache := {}
static var portrait_provider = null   # 具有 get_portrait(id) -> Texture2D 與 portrait_ready 訊號的物件

var card_id := ""
var uid := -1
var card_scale := 1.0
var count := -1
var highlight := false
var dimmed := false
var face_down := false
var data := {}

var _root: Control
var _frame: Panel
var _art: TextureRect
var _portrait: TextureRect
var _glyph: Label
var _name: Label
var _type: Label
var _text: Label
var _atk: PanelContainer
var _hp: PanelContainer
var _count_lbl: Label
var _back: Panel
var _glow: Panel


func setup(id: String, scale_value := 1.0, extra := {}) -> Control:
	card_id = id
	card_scale = scale_value
	data = extra
	uid = int(extra.get("uid", -1))
	custom_minimum_size = BASE * card_scale
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	return self


func _build() -> void:
	for c in get_children():
		c.queue_free()
	var db = CardDB
	var d: Dictionary = db.card(card_id)
	var col: Color = db.card_color(card_id)
	var rarity: String = db.rarity(card_id) if db.cards.has(card_id) else "common"
	_root = Control.new()
	_root.scale = Vector2(card_scale, card_scale)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_glow = Panel.new()
	_glow.position = Vector2(-7, -7)
	_glow.size = BASE + Vector2(14, 14)
	var gs := StyleBoxFlat.new()
	gs.bg_color = Color(0, 0, 0, 0)
	gs.border_color = Color(1.0, 0.85, 0.35)
	gs.set_border_width_all(4)
	gs.set_corner_radius_all(16)
	gs.shadow_color = Color(1.0, 0.8, 0.3, 0.6)
	gs.shadow_size = 12
	_glow.add_theme_stylebox_override("panel", gs)
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow.visible = highlight
	_root.add_child(_glow)

	_frame = Panel.new()
	_frame.size = BASE
	var fs := StyleBoxFlat.new()
	fs.bg_color = col.darkened(0.78)
	fs.border_color = col.lerp(Color.WHITE, 0.15)
	fs.set_border_width_all(4)
	fs.set_corner_radius_all(12)
	fs.shadow_color = Color(0, 0, 0, 0.5)
	fs.shadow_size = 6
	fs.anti_aliasing = true
	_frame.add_theme_stylebox_override("panel", fs)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_frame)

	var inner := Panel.new()
	inner.position = Vector2(8, 8)
	inner.size = BASE - Vector2(16, 16)
	var is_ := StyleBoxFlat.new()
	is_.bg_color = Color(0.07, 0.055, 0.11)
	is_.border_color = UiTheme.GOLD.darkened(0.35)
	is_.set_border_width_all(1)
	is_.set_corner_radius_all(8)
	inner.add_theme_stylebox_override("panel", is_)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(inner)

	_art = TextureRect.new()
	_art.position = Vector2(12, 38)
	_art.size = Vector2(176, 112)
	_art.texture = _gradient(col)
	_art.stretch_mode = TextureRect.STRETCH_SCALE
	var has_model: bool = db.heroes.has(card_id) or str(d.get("type", "")) in ["summon", "device"]
	_art.material = CardArt.material(card_id, has_model)
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_art)

	_glyph = UiTheme.label(str(d.get("name", "?")).left(1), 58, Color(1, 1, 1, 0.92), 900, true)
	_glyph.position = _art.position
	_glyph.size = _art.size
	_glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_glyph.add_theme_color_override("font_outline_color", col.darkened(0.6))
	_glyph.add_theme_constant_override("outline_size", 12)
	_glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_glyph)

	_portrait = TextureRect.new()
	_portrait.position = _art.position
	_portrait.size = _art.size
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_portrait)
	if has_model:
		_request_portrait()

	var art_border := Panel.new()
	art_border.position = _art.position - Vector2(2, 2)
	art_border.size = _art.size + Vector2(4, 4)
	var ab := StyleBoxFlat.new()
	ab.bg_color = Color(0, 0, 0, 0)
	ab.border_color = col.lerp(UiTheme.GOLD, 0.5)
	ab.set_border_width_all(2)
	ab.set_corner_radius_all(4)
	art_border.add_theme_stylebox_override("panel", ab)
	art_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(art_border)

	_name = UiTheme.label(str(d.get("name", card_id)), 19, UiTheme.GOLD_BRIGHT, 800, true)
	_name.position = Vector2(10, 9)
	_name.size = Vector2(180, 28)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_name.add_theme_constant_override("outline_size", 4)
	_name.clip_text = true
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_name)

	var type_text := ""
	if db.heroes.has(card_id):
		type_text = "英雄 · %s" % (db.faction_name(str(d.get("faction"))) if d.get("faction") != null else "無派系")
	else:
		type_text = str(db.type_names.get(d.get("type", ""), ""))
		if d.has("element"):
			type_text += " · " + str(db.element_names.get(d["element"], ""))
		type_text += " · " + db.faction_name(str(d.get("faction", "")))
	_type = UiTheme.label(type_text, 12, col.lerp(Color.WHITE, 0.45), 600)
	_type.position = Vector2(12, 152)
	_type.size = Vector2(150, 18)
	_type.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_type)

	var gem := Panel.new()
	gem.size = Vector2(12, 12)
	gem.position = Vector2(176, 156)
	gem.rotation = deg_to_rad(45)
	var gstyle := StyleBoxFlat.new()
	gstyle.bg_color = db.RARITY_COLORS.get(rarity, Color.WHITE)
	gstyle.border_color = Color(0, 0, 0, 0.6)
	gstyle.set_border_width_all(1)
	gem.add_theme_stylebox_override("panel", gstyle)
	gem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gem.tooltip_text = db.RARITY_NAMES.get(rarity, "")
	_root.add_child(gem)

	var body := str(d.get("ability", "")) if db.heroes.has(card_id) else db.full_text(card_id)
	var text_box := Vector2(172, 78 if d.get("type", "") == "summon" else 104)
	var fitted := _fit_text(body, text_box)
	_text = UiTheme.label(fitted[0], fitted[1], UiTheme.TEXT, 500)
	_text.add_theme_constant_override("line_spacing", 0)
	_text.clip_text = true
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.position = Vector2(14, 172)
	_text.size = text_box
	_root.add_child(_text)

	if d.get("type", "") == "summon":
		_atk = _badge(str(int(data.get("atk", d.get("attack", 0)))), Color(0.95, 0.55, 0.15), "攻")
		_atk.position = Vector2(10, 250)
		_root.add_child(_atk)
		_hp = _badge(str(int(data.get("hp", d.get("health", 0)))), Color(0.85, 0.18, 0.2), "血")
		_hp.position = Vector2(152, 250)
		_root.add_child(_hp)

	_count_lbl = UiTheme.label("", 18, Color.WHITE, 800)
	_count_lbl.position = Vector2(66, 252)
	_count_lbl.size = Vector2(68, 30)
	_count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_count_lbl.add_theme_constant_override("outline_size", 6)
	_count_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_count_lbl)
	set_count(count)

	_back = Panel.new()
	_back.size = BASE
	var bs := StyleBoxFlat.new()
	bs.bg_color = Color(0.16, 0.1, 0.3)
	bs.border_color = UiTheme.GOLD
	bs.set_border_width_all(5)
	bs.set_corner_radius_all(12)
	_back.add_theme_stylebox_override("panel", bs)
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var star := UiTheme.label("★", 90, UiTheme.GOLD_BRIGHT, 900, true)
	star.size = BASE
	star.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	star.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	star.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.add_child(star)
	var mark := UiTheme.label("魔法卡牌", 18, UiTheme.GOLD, 800, true)
	mark.position = Vector2(0, 232)
	mark.size = Vector2(200, 30)
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.add_child(mark)
	_back.visible = face_down
	_root.add_child(_back)
	_apply_dim()


## 依文字量挑選放得下的字級並斷行：回傳 [斷行後文字, 字級]
static func _fit_text(body: String, box: Vector2) -> Array:
	var key := "%s|%d" % [body, int(box.y)]
	if _fit_cache.has(key):
		return _fit_cache[key]
	var f: Font = UiTheme.font(500)
	var res := [body, 9]
	for fs in range(14, 8, -1):
		var wrapped: String = UiTheme.wrap_cjk(body, f, fs, box.x)
		res = [wrapped, fs]
		if (wrapped.count("\n") + 1) * f.get_height(fs) <= box.y:
			break
	_fit_cache[key] = res
	return res


func _badge(text: String, color: Color, tip: String) -> PanelContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = color.darkened(0.15)
	s.border_color = Color(1, 0.92, 0.7)
	s.set_border_width_all(2)
	s.set_corner_radius_all(19)
	p.add_theme_stylebox_override("panel", s)
	p.custom_minimum_size = Vector2(38, 34)
	p.size = Vector2(38, 34)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UiTheme.label(text, 20, Color.WHITE, 900)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 5)
	l.tooltip_text = tip
	p.add_child(l)
	return p


static func _gradient(col: Color) -> Texture2D:
	var key := col.to_html()
	if _grad_cache.has(key):
		return _grad_cache[key]
	var g := Gradient.new()
	g.set_color(0, col.lerp(Color.WHITE, 0.25))
	g.set_color(1, col.darkened(0.75))
	g.add_point(0.45, col.darkened(0.2))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.42)
	t.fill_to = Vector2(1.05, 1.0)
	t.width = 128
	t.height = 96
	_grad_cache[key] = t
	return t


func _request_portrait() -> void:
	if portrait_provider == null:
		return
	var tex = portrait_provider.get_portrait(card_id)
	if tex != null:
		_set_portrait(tex)
	else:
		if not portrait_provider.portrait_ready.is_connected(_on_portrait_ready):
			portrait_provider.portrait_ready.connect(_on_portrait_ready)


func _on_portrait_ready(id: String, tex: Texture2D) -> void:
	if id == card_id and is_instance_valid(self):
		_set_portrait(tex)


func _set_portrait(tex: Texture2D) -> void:
	_portrait.texture = tex
	_glyph.visible = false


func set_count(n: int) -> void:
	count = n
	if _count_lbl == null:
		return
	if n < 0:
		_count_lbl.text = ""
	else:
		_count_lbl.text = "×%d" % n
		_count_lbl.add_theme_color_override("font_color", Color.WHITE if n > 0 else Color(1, 0.4, 0.4))


func set_count_text(text: String) -> void:
	if _count_lbl != null:
		_count_lbl.text = text


func set_highlight(on: bool) -> void:
	highlight = on
	if _glow != null:
		_glow.visible = on


func set_dimmed(on: bool) -> void:
	dimmed = on
	_apply_dim()


func set_face_down(on: bool) -> void:
	face_down = on
	if _back != null:
		_back.visible = on


func set_stats(atk: int, hp: int) -> void:
	if _atk != null:
		(_atk.get_child(0) as Label).text = str(atk)
	if _hp != null:
		(_hp.get_child(0) as Label).text = str(hp)


func _apply_dim() -> void:
	if _root != null:
		_root.modulate = Color(0.55, 0.55, 0.6) if dimmed else Color.WHITE


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			pressed.emit(self)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			right_pressed.emit(self)
			accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_ENTER:
		hovered.emit(self, true)
	elif what == NOTIFICATION_MOUSE_EXIT:
		hovered.emit(self, false)

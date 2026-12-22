extends Control
## 顯示英雄或卡牌肖像的小圖框（背景著色器＋3D 模型貼圖）。

const CardArt := preload("res://scripts/ui/card_art.gd")
const UiTheme := preload("res://scripts/ui/ui_theme.gd")

var card_id := ""
var tex: TextureRect
var glyph: Label


func setup(id: String, px: Vector2) -> Control:
	card_id = id
	custom_minimum_size = px
	size = px
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.color = Color(0.1, 0.08, 0.16)
	if CardDB.card(id).get("faction") != null:
		bg.material = CardArt.material(id, true)
	add_child(bg)
	glyph = UiTheme.label(CardDB.card_name(id).left(1), int(px.y * 0.5), Color(1, 1, 1, 0.85), 900, true)
	glyph.set_anchors_preset(Control.PRESET_FULL_RECT)
	glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(glyph)
	tex = TextureRect.new()
	tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tex)
	var border := Panel.new()
	border.set_anchors_preset(Control.PRESET_FULL_RECT)
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	border.add_theme_stylebox_override("panel", UiTheme.box(Color(0, 0, 0, 0), CardDB.card_color(id).lerp(UiTheme.GOLD, 0.4), 2, 4))
	add_child(border)
	var got = Portraits.get_portrait(id)
	if got != null:
		_apply(id, got)
	elif Portraits.enabled:
		Portraits.portrait_ready.connect(_apply)
	return self


func _apply(id: String, t: Texture2D) -> void:
	if id == card_id:
		tex.texture = t
		glyph.visible = false

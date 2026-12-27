extends Control
## 顯示英雄或卡牌插圖的小圖框。

const UiTheme := preload("res://scripts/ui/ui_theme.gd")

var card_id := ""
var tex: TextureRect


func setup(id: String, px: Vector2, border := Color("4a3a2c")) -> Control:
	card_id = id
	custom_minimum_size = px
	size = px
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := Panel.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.PAPER, border, 0, 0))
	add_child(bg)
	tex = TextureRect.new()
	tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tex.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tex)
	var frame := Panel.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := UiTheme.box(Color(0, 0, 0, 0), border, 2, 1)
	st.draw_center = false
	frame.add_theme_stylebox_override("panel", st)
	add_child(frame)
	var got: Texture2D = Portraits.get_portrait(id)
	if got != null:
		tex.texture = got
	elif Portraits.enabled:
		Portraits.portrait_ready.connect(_apply)
	return self


## 還沒有的英雄：褪成一張淡淡的鉛筆底稿
func set_locked(on: bool) -> void:
	tex.material = null
	if not on:
		return
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/unmet.gdshader")
	tex.material = m


func _apply(id: String, t: Texture2D) -> void:
	if id == card_id:
		tex.texture = t

extends Control
## 2D 卡牌外觀（手牌、組牌、抽卡、收藏共用）。基準尺寸 200×290，以 card_scale 縮放。

signal pressed(view)
signal right_pressed(view)
signal hovered(view, on)

const UiTheme := preload("res://scripts/ui/ui_theme.gd")
const BASE := Vector2(200, 290)
const FRAME := "res://assets/textures/card_%s.webp"
const EngineScript := preload("res://scripts/core/engine.gd")
const SEAL := {"atk": preload("res://assets/textures/seal_atk.png"), "hp": preload("res://assets/textures/seal_hp.png"),
	"soul": preload("res://assets/textures/seal_soul.png")}
const NUMERALS := "〇一二三四五六七八九"

static var _fit_cache := {}

var card_id := ""
var uid := -1
var card_scale := 1.0
var count := -1
var highlight := false
var dimmed := false
var face_down := false
var data := {}

var _root: Control
var _portrait: TextureRect
var _name: Label
var _type: Label
var _text: Label
var _atk: TextureRect
var _hp: TextureRect
var _count_lbl: Label
var _back: TextureRect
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
	var rarity: String = db.rarity(card_id) if db.cards.has(card_id) else "common"
	var hero: bool = db.heroes.has(card_id)
	_root = Control.new()
	_root.scale = Vector2(card_scale, card_scale)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_glow = Panel.new()                                   # 可以打出的卡：邊緣滲出魔力的藍光
	_glow.position = Vector2(-5, -5)
	_glow.size = BASE + Vector2(10, 10)
	var gs := StyleBoxFlat.new()
	gs.bg_color = UiTheme.MANA
	gs.border_color = Color("d8f3ff")
	gs.set_border_width_all(2)
	gs.set_corner_radius_all(13)
	gs.shadow_color = Color(UiTheme.MANA, 0.65)
	gs.shadow_size = 13
	_glow.add_theme_stylebox_override("panel", gs)
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow.visible = highlight
	_root.add_child(_glow)

	_root.add_child(_picture(load(FRAME % frame_of(card_id)), Rect2(Vector2.ZERO, BASE)))
	_portrait = _picture(Portraits.get_portrait(card_id), Rect2(12, 38, 176, 112))
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_root.add_child(_portrait)
	if _portrait.texture == null and Portraits.enabled:
		Portraits.portrait_ready.connect(_on_portrait_ready)

	_name = _line(str(d.get("name", card_id)), 17, UiTheme.CREAM, Rect2(18, 12, 164, 24), 800, true)
	_name.add_theme_color_override("font_outline_color", Color(0.08, 0.06, 0.12, 0.85))
	_name.add_theme_constant_override("outline_size", 5)

	var type_text := ""
	if hero:
		type_text = "英雄・%s" % (db.faction_name(str(d.get("faction"))) if d.get("faction") != null else "無派系")
	else:
		type_text = str(db.RANK_NAMES.get(int(d.get("rank", 0)), db.type_names.get(d.get("type", ""), "")))
		if d.has("element"):
			type_text += "・" + str(db.element_names.get(d["element"], ""))
		type_text += "・" + db.faction_name(str(d.get("faction", "")))
	_type = _line(type_text, 11, UiTheme.TEXT_DIM, Rect2(34, 153, 132, 17), 700)
	var no: int = (db.hero_ids if hero else db.card_ids).find(card_id) + 1
	var fig := _line("圖%s" % numeral(no) if not hero else "像%s" % numeral(no), 8, UiTheme.TEXT_DIM, Rect2(14, 138, 60, 12), 700)
	fig.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	fig.add_theme_color_override("font_outline_color", Color(0.95, 0.91, 0.82, 0.9))
	fig.add_theme_constant_override("outline_size", 3)

	if not hero:
		var gem := _picture(preload("res://assets/textures/ui_star.png"), Rect2(170, 153, 17, 17))
		gem.modulate = db.RARITY_COLORS.get(rarity, Color.WHITE)
		gem.tooltip_text = db.RARITY_NAMES.get(rarity, "")
		_root.add_child(gem)

	var body := str(d.get("ability", "") if d.get("ability") != null else "") if hero else str(db.full_text(card_id))
	var text_box := Vector2(166, 72 if d.get("type", "") == "summon" else 98)
	var fitted := _fit_text(body, text_box)
	_text = UiTheme.label(fitted[0], fitted[1], UiTheme.TEXT, 700)
	_text.add_theme_constant_override("line_spacing", 0)
	_text.clip_text = true
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.position = Vector2(17, 176)
	_text.size = text_box
	_root.add_child(_text)

	if d.get("type", "") == "summon":
		_atk = _badge("atk", int(data.get("atk", d.get("attack", 0))), Vector2(6, 244), "攻擊力")
		_hp = _badge("hp", int(data.get("hp", d.get("health", 0))), Vector2(150, 244), "血量")

	var need := int(EngineScript.SOUL_COST.get(card_id, 0))
	if need > 0:
		_badge("soul", need, Vector2(4, 34), "消耗靈能").scale = Vector2(0.86, 0.86)

	_count_lbl = _line("", 17, UiTheme.HEAD, Rect2(50, 254, 100, 24), 800)
	_count_lbl.add_theme_color_override("font_outline_color", Color("f6ecd2"))
	_count_lbl.add_theme_constant_override("outline_size", 6)
	set_count(count)

	_back = _picture(preload("res://assets/textures/card_back.webp"), Rect2(Vector2.ZERO, BASE))
	var mark := UiTheme.label("基礎魔導概論", 15, UiTheme.GOLD_BRIGHT, 700, true)
	mark.position = Vector2(0, 220)
	mark.size = Vector2(200, 24)
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.add_child(mark)
	_back.visible = face_down
	_root.add_child(_back)
	_apply_dim()


## 卡框依元素或派系
static func frame_of(id: String) -> String:
	var d: Dictionary = CardDB.card(id)
	if d.has("element"):
		return str(d["element"])
	var f = d.get("faction")
	return str(f) if f != null and CardDB.FACTION_COLORS.has(f) else "none"


## 課本的圖號：1 → 一、12 → 十二、103 → 一〇三
static func numeral(n: int) -> String:
	if n <= 0:
		return "〇"
	if n < 100:
		var t := floori(n / 10.0)
		return ("" if t == 0 else ("十" if t == 1 else NUMERALS[t] + "十")) + ("" if n % 10 == 0 else NUMERALS[n % 10])
	var out := ""
	for c in str(n):
		out += NUMERALS[int(c)]
	return out


func _picture(tex: Texture2D, r: Rect2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.position = r.position
	t.size = r.size
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


func _line(text: String, size_px: int, color: Color, r: Rect2, weight := 600, serif := false) -> Label:
	var l := UiTheme.label(text, size_px, color, weight, serif)
	l.position = r.position
	l.size = r.size
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(l)
	return l


## 依文字量挑選放得下的字級並斷行：回傳 [斷行後文字, 字級]
static func _fit_text(body: String, box: Vector2) -> Array:
	var key := "%s|%d" % [body, int(box.y)]
	if _fit_cache.has(key):
		return _fit_cache[key]
	var f: Font = UiTheme.font(700)
	var res := [body, 9]
	for fs in range(14, 8, -1):
		var wrapped: String = UiTheme.wrap_cjk(body, f, fs, box.x)
		res = [wrapped, fs]
		if (wrapped.count("\n") + 1) * f.get_height(fs) <= box.y:
			break
	_fit_cache[key] = res
	return res


## 蠟封或銅牌上的數字
func _badge(key: String, value: int, pos: Vector2, tip: String) -> TextureRect:
	var t := _picture(SEAL[key], Rect2(pos, Vector2(44, 44)))
	t.tooltip_text = tip
	var l := UiTheme.label(str(value), 21, UiTheme.CREAM, 900)
	l.size = t.size + Vector2(0, -1)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Color(0.10, 0.07, 0.12))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.add_child(l)
	_root.add_child(t)
	return t


func _on_portrait_ready(id: String, tex: Texture2D) -> void:
	if id == card_id and is_instance_valid(_portrait):
		_portrait.texture = tex


func set_count(n: int) -> void:
	count = n
	if _count_lbl == null:
		return
	if n < 0:
		_count_lbl.text = ""
	else:
		_count_lbl.text = "×%d" % n
		_count_lbl.add_theme_color_override("font_color", UiTheme.HEAD if n > 0 else UiTheme.DANGER)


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
		_root.modulate = Color(0.94, 0.90, 0.82, 0.50) if dimmed else Color.WHITE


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

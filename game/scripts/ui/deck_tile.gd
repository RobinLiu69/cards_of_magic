extends PanelContainer
## 牌組列表中的一格：英雄肖像、名稱、派系、張數與是否合規。

signal pressed(index)

const UiTheme := preload("res://scripts/ui/ui_theme.gd")
const PortraitView := preload("res://scripts/ui/portrait_view.gd")
const DeckRules := preload("res://scripts/core/deck_rules.gd")

var index := -1
var selected := false
var color := Color.WHITE


func setup(deck: Dictionary, i: int, is_selected := false) -> Control:
	index = i
	custom_minimum_size = Vector2(0, 84)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	var faction: String = DeckRules.faction_of(CardDB, deck)
	color = CardDB.faction_color(faction)
	var h := UiTheme.hbox(14)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(h)
	var hid := str(deck.get("hero", ""))
	if CardDB.heroes.has(hid):
		var pv = PortraitView.new()
		h.add_child(pv.setup(hid, Vector2(104, 66)))
	var v := UiTheme.vbox(1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var name_l := UiTheme.label(str(deck.get("name", "牌組")), 21, UiTheme.TEXT, 700)
	name_l.clip_text = true
	v.add_child(name_l)
	v.add_child(UiTheme.label("%s　%s" % [CardDB.faction_name(faction), CardDB.hero_name(hid)], 15, color.lerp(Color.WHITE, 0.4), 600))
	var errs: Array = DeckRules.validate(CardDB, deck, Profile.collection_limit())
	var st := UiTheme.label("%d 張　可出戰" % DeckRules.count(deck) if errs.is_empty() else str(errs[0]), 14, UiTheme.GOOD if errs.is_empty() else UiTheme.DANGER, 600)
	st.clip_text = true
	v.add_child(st)
	mouse_entered.connect(func(): Sfx.play("ui_hover", -14.0))
	set_selected(is_selected)
	return self


func set_selected(on: bool) -> void:
	selected = on
	var s := UiTheme.box(Color(0.2, 0.14, 0.3, 0.95) if on else Color(0.1, 0.075, 0.17, 0.9), UiTheme.GOLD_BRIGHT if on else color.darkened(0.45), 3 if on else 2, 10, 6 if on else 0)
	s.content_margin_top = 7
	s.content_margin_bottom = 7
	add_theme_stylebox_override("panel", s)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit(index)
		accept_event()

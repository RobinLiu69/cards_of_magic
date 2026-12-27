extends "res://scripts/ui/screens/screen_base.gd"
## 新的存檔：選一個學派，領走那一副入門牌組和它的英雄。其餘的都要抽。

var chosen := ""
var tiles := {}
var detail: VBoxContainer


func open(_args := {}) -> void:
	frame("選一副入門牌組", 0.70)
	back_button.visible = false
	var tip := dim_label("一開始只有這一副牌和一位英雄。其他卡牌到「抽卡」抽，其他英雄到「角色召喚」抽。", 19)
	body.add_child(tip)
	var h := UiTheme.hbox(18)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(h)
	var left := section("")
	(left.get_meta("panel") as Control).size_flags_stretch_ratio = 1.12
	h.add_child(left.get_meta("panel"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	left.add_child(grid)
	for f in CardDB.faction_ids:
		grid.add_child(_tile(f))
	detail = section("")
	h.add_child(detail.get_meta("panel"))
	pick(CardDB.faction_ids[0])


func go_back() -> void:
	pass


func _tile(f: String) -> Control:
	var s: Dictionary = DeckRules.starter(CardDB, f)
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 148)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.set_meta("title", CardDB.faction_name(f))
	b.pressed.connect(func(): pick(f))
	tiles[f] = b
	var h := UiTheme.hbox(14)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var pv = PortraitView.new()
	pv.setup(str(s["hero"]), Vector2(160, 102))
	pv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(pv)
	var v := UiTheme.vbox(4)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	v.add_child(UiTheme.label(CardDB.faction_name(f), 27, CardDB.faction_color(f), 800, true))
	v.add_child(UiTheme.label(CardDB.hero_name(str(s["hero"])), 18, UiTheme.TEXT, 600))
	return b


func pick(f: String) -> void:
	chosen = f
	for k in tiles:
		for st in ["normal", "hover", "pressed"]:
			tiles[k].add_theme_stylebox_override(st, UiTheme.skin("ui_slip_on" if k == f or st != "normal" else "ui_slip"))
	for c in detail.get_children():
		c.queue_free()
	var s: Dictionary = DeckRules.starter(CardDB, f)
	var hid := str(s["hero"])
	detail.add_child(UiTheme.label("%s　%s" % [CardDB.faction_name(f), CardDB.hero_name(hid)], 27, UiTheme.HEAD, 800, true))
	detail.add_child(dim_label(str(CardDB.heroes[hid]["ability"]), 16, 640))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 9)
	scroll.add_child(grid)
	var ids: Array = (s["cards"] as Dictionary).keys()
	ids.sort_custom(func(a, b): return CardDB.card_ids.find(a) < CardDB.card_ids.find(b))
	for cid in ids:
		var cv = CardView.new()
		cv.setup(str(cid), 0.605)
		cv.set_count(int(s["cards"][cid]))
		grid.add_child(cv)
		attach_preview(cv)
	var go := UiTheme.brass(UiTheme.button("就選%s" % CardDB.faction_name(f), 24, 0, 62))
	go.pressed.connect(func(): main.confirm("入門牌組只能領一副。要選%s嗎？" % CardDB.faction_name(f), _take))
	detail.add_child(go)


func _take() -> void:
	Profile.choose_starter(chosen)
	Sfx.play("pack_open")
	main.show_screen("menu")
	main.toast("領到「%s」，%s加入了" % [Profile.selected_deck()["name"], CardDB.hero_name(str(Profile.selected_deck()["hero"]))])

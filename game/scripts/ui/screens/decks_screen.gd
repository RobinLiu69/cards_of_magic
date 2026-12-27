extends "res://scripts/ui/screens/screen_base.gd"
## 牌組列表：選用、編輯、複製、刪除、新增。

var detail: VBoxContainer
var selected := 0


func open(args := {}) -> void:
	selected = int(args.get("index", Profile.data["selected_deck"]))
	frame("牌組")
	var h := UiTheme.hbox(20)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(h)
	var left := section("我的牌組")
	h.add_child(left.get_meta("panel"))
	var list := scroll_box(left)
	var tiles := []
	for i in Profile.decks().size():
		var tile = DeckTile.new()
		tile.setup(Profile.decks()[i], i, i == selected)
		tiles.append(tile)
		list.add_child(tile)
		tile.pressed.connect(func(index):
			selected = index
			Sfx.play("ui_click")
			for t in tiles:
				t.set_selected(t.index == index)
			_fill_detail())
	left.add_child(UiTheme.label("建立新牌組", 18, UiTheme.TEXT_DIM, 600))
	var row := GridContainer.new()          # 兩排，派系再多也不會把右欄擠出去
	row.columns = 4
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 6)
	left.add_child(row)
	for f in CardDB.faction_ids:
		var b := UiTheme.button(CardDB.faction_name(f), 17, 0, 40)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for k in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(k, UiTheme.skin("ui_slip" if k == "normal" else "ui_slip_on"))
		for k in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(k, CardDB.faction_color(f))
		b.add_theme_constant_override("outline_size", 0)
		var fid: String = f
		if Profile.hero_of(fid) == "":                     # 這個派系還沒有英雄
			b.modulate.a = 0.45
			b.tooltip_text = "還沒有%s的英雄" % CardDB.faction_name(fid)
		b.pressed.connect(func():
			if Profile.hero_of(fid) == "":
				main.toast("還沒有%s的英雄，到「角色召喚」抽看看" % CardDB.faction_name(fid))
				Sfx.play("error", -6.0)
				return
			main.show_screen("builder", {"index": -1, "faction": fid}))
		row.add_child(b)
	detail = section("")
	h.add_child(detail.get_meta("panel"))
	_fill_detail()


func _fill_detail() -> void:
	for c in detail.get_children():
		c.queue_free()
	if selected < 0 or selected >= Profile.decks().size():
		detail.add_child(dim_label("選擇左邊的牌組，或建立一副新的。", 18))
		return
	var d: Dictionary = Profile.decks()[selected]
	var top := UiTheme.hbox(14)
	detail.add_child(top)
	if CardDB.heroes.has(str(d["hero"])):
		var pv = PortraitView.new()
		top.add_child(pv.setup(str(d["hero"]), Vector2(176, 112)))
	var tv := UiTheme.vbox(4)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(tv)
	tv.add_child(UiTheme.label(str(d["name"]), 28, UiTheme.HEAD, 800, true))
	tv.add_child(UiTheme.label(CardDB.hero_name(str(d["hero"])), 19, UiTheme.TEXT, 700))
	tv.add_child(dim_label(str(CardDB.card(str(d["hero"])).get("ability", "")), 15, 480))
	var is_active: bool = selected == int(Profile.data["selected_deck"])
	var btns := UiTheme.hbox(10)
	detail.add_child(btns)
	var use := UiTheme.button("出戰中" if is_active else "設為出戰", 19, 130, 48)
	use.disabled = is_active
	use.pressed.connect(func():
		Profile.data["selected_deck"] = selected
		Profile.save_profile()
		_fill_detail())
	btns.add_child(use)
	var edit := UiTheme.button("編輯", 19, 110, 48)
	edit.pressed.connect(func(): main.show_screen("builder", {"index": selected}))
	btns.add_child(edit)
	var copy := UiTheme.button("複製", 19, 110, 48)
	copy.pressed.connect(func():
		var nd: Dictionary = d.duplicate(true)
		nd["name"] = (str(nd["name"]) + " 複本").left(16)
		var idx: int = Profile.save_deck(-1, nd)
		main.show_screen("decks", {"index": idx}))
	btns.add_child(copy)
	var del := UiTheme.button("刪除", 19, 110, 48)
	del.disabled = Profile.decks().size() <= 1
	del.pressed.connect(func():
		main.confirm("要刪除牌組「%s」嗎？" % d["name"], func():
			Profile.delete_deck(selected)
			main.show_screen("decks", {"index": 0}), "刪除"))
	btns.add_child(del)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(grid)
	var ids: Array = (d["cards"] as Dictionary).keys()
	ids.sort_custom(func(a, b): return CardDB.card_ids.find(a) < CardDB.card_ids.find(b))
	for cid in ids:
		var cv = CardView.new()
		cv.setup(str(cid), 0.68)
		cv.set_count(int(d["cards"][cid]))
		grid.add_child(cv)
		attach_preview(cv)

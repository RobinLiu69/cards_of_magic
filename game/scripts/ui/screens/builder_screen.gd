extends "res://scripts/ui/screens/screen_base.gd"
## 組牌：左邊點卡加入，右邊點一下移出。

const FILTERS := [["全部", ""], ["召喚物", "summon"], ["法術", "spell"], ["裝置", "device"], ["任務", "quest"]]

var index := -1
var deck := {}
var faction := ""
var filter := ""
var grid: GridContainer
var list: VBoxContainer
var count_label: Label
var error_label: Label
var save_btn: Button
var name_edit: LineEdit
var hero_row: HBoxContainer
var hero_text: Label
var views := {}
var dirty := false


func open(args := {}) -> void:
	back_to = "decks"
	index = int(args.get("index", -1))
	if index >= 0 and index < Profile.decks().size():
		deck = (Profile.decks()[index] as Dictionary).duplicate(true)
		faction = DeckRules.faction_of(CardDB, deck)
	else:
		faction = str(args.get("faction", CardDB.faction_ids[0]))
		var first: String = Profile.hero_of(faction)
		deck = {"name": "新%s牌組" % CardDB.faction_name(faction), "hero": first if first != "" else CardDB.heroes_of(faction)[0], "cards": {}}
		dirty = true
	frame("編輯牌組：%s" % CardDB.faction_name(faction), 0.72)
	var h := UiTheme.hbox(18)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(h)

	var left := section("")
	(left.get_meta("panel") as Control).size_flags_stretch_ratio = 2.5
	h.add_child(left.get_meta("panel"))
	var bar := UiTheme.hbox(8)
	left.add_child(bar)
	bar.add_child(toggle_row(FILTERS.map(func(f): return f[0]), 0, func(i):
		filter = FILTERS[i][1]
		_fill_grid(), 17, 76))
	bar.add_child(UiTheme.spacer(0, 0, true))
	var free := CheckButton.new()
	free.text = "自由組牌（不限收藏）"
	free.focus_mode = Control.FOCUS_NONE
	free.button_pressed = Profile.free_build()
	free.add_theme_font_size_override("font_size", 16)
	free.toggled.connect(func(on):
		Profile.set_setting("free_build", on)
		_fill_heroes()
		_refresh())
	bar.add_child(free)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	grid = GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	scroll.add_child(grid)
	left.add_child(dim_label("左鍵加入，右鍵移出。卡牌下方是「牌組中／擁有」的張數。", 15))

	var right := section("")
	h.add_child(right.get_meta("panel"))
	name_edit = LineEdit.new()
	name_edit.text = str(deck["name"])
	name_edit.max_length = 16
	name_edit.custom_minimum_size = Vector2(0, 46)
	name_edit.text_changed.connect(func(t):
		deck["name"] = t
		dirty = true)
	right.add_child(name_edit)
	hero_row = UiTheme.hbox(8)
	right.add_child(hero_row)
	hero_text = dim_label("", 14)
	right.add_child(hero_text)
	count_label = UiTheme.label("", 22, UiTheme.HEAD, 800)
	right.add_child(count_label)
	list = scroll_box(right, 4)
	error_label = UiTheme.label("", 15, UiTheme.DANGER, 600)
	right.add_child(error_label)
	var br := UiTheme.hbox(8)
	right.add_child(br)
	var fill := UiTheme.button("自動補滿", 17, 0, 46)
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fill.pressed.connect(_auto_fill)
	br.add_child(fill)
	var clear := UiTheme.button("清空", 17, 80, 46)
	clear.pressed.connect(func():
		deck["cards"] = {}
		dirty = true
		_refresh())
	br.add_child(clear)
	save_btn = UiTheme.brass(UiTheme.button("儲存", 22, 0, 54))
	save_btn.pressed.connect(_save)
	right.add_child(save_btn)
	_fill_heroes()
	_fill_grid()


func go_back() -> void:
	if dirty and DeckRules.count(deck) > 0:
		main.confirm("牌組還沒儲存，要放棄變更嗎？", func(): main.show_screen("decks"), "放棄變更")
	else:
		main.show_screen("decks")


func _fill_heroes() -> void:
	for c in hero_row.get_children():
		c.queue_free()
	for hid in CardDB.heroes_of(faction):
		var b := UiTheme.button("", 16, 0, 84)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var on: bool = hid == deck["hero"]
		for k in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(k, UiTheme.skin("ui_slip_on" if on or k == "hover" else "ui_slip"))
		var v := UiTheme.vbox(0)
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(v)
		var pv = PortraitView.new()
		pv.setup(hid, Vector2(84, 53))
		pv.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(pv)
		var mine: bool = Profile.has_hero(hid)
		pv.set_locked(not mine)
		var l := UiTheme.label(CardDB.hero_name(hid), 14, UiTheme.TEXT if on else UiTheme.TEXT_DIM, 700)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
		var target: String = hid
		b.pressed.connect(func():
			if not mine:
				main.toast("還沒有「%s」，到「角色召喚」抽看看" % CardDB.hero_name(target))
				Sfx.play("error", -6.0)
				return
			deck["hero"] = target
			dirty = true
			_fill_heroes()
			_refresh())
		hero_row.add_child(b)
	hero_text.text = UiTheme.wrap_cjk(str(CardDB.card(deck["hero"]).get("ability", "")), UiTheme.font(500), 14, 350)


func _fill_grid() -> void:
	for c in grid.get_children():
		c.queue_free()
	views.clear()
	for cid in CardDB.cards_of(faction):
		if filter != "" and str(CardDB.card(cid).get("type", "")) != filter:
			continue
		var cv = CardView.new()
		cv.setup(cid, 0.8)
		grid.add_child(cv)
		views[cid] = cv
		cv.pressed.connect(func(vw): _add(vw.card_id))
		cv.right_pressed.connect(func(vw): _remove(vw.card_id))
		attach_preview(cv)
	_refresh()


func _limit(cid: String) -> int:
	var n: int = CardDB.max_copies(cid)
	if not Profile.free_build():
		n = mini(n, Profile.owned(cid))
	return n


func _add(cid: String) -> void:
	var have := int(deck["cards"].get(cid, 0))
	if have == 0 and _limit(cid) > 0 and str(CardDB.card(cid).get("type", "")) == "quest":
		for q in DeckRules.quests_in(CardDB, deck):          # 任務只能選一個：點另一個就是換成它
			deck["cards"].erase(q)
			main.toast("任務只能選一個，「%s」換成「%s」" % [CardDB.card_name(q), CardDB.card_name(cid)])
	if DeckRules.count(deck) >= DeckRules.DECK_SIZE:
		main.toast("牌組已經有 20 張了")
		Sfx.play("error", -6.0)
		return
	if have >= _limit(cid):
		main.toast("「%s」最多 %d 張" % [CardDB.card_name(cid), CardDB.max_copies(cid)] if have >= CardDB.max_copies(cid) else "收藏中只有 %d 張「%s」，可以抽卡、合成，或開啟自由組牌" % [Profile.owned(cid), CardDB.card_name(cid)])
		Sfx.play("error", -6.0)
		return
	deck["cards"][cid] = have + 1
	dirty = true
	Sfx.play("card_draw", -4.0)
	_refresh()


func _remove(cid: String) -> void:
	var have := int(deck["cards"].get(cid, 0))
	if have <= 0:
		return
	if have == 1:
		deck["cards"].erase(cid)
	else:
		deck["cards"][cid] = have - 1
	dirty = true
	Sfx.play("ui_back", -4.0)
	_refresh()


func _refresh() -> void:
	for cid in views:
		var n := int(deck["cards"].get(cid, 0))
		var cv = views[cid]
		cv.set_count_text("%d／%s" % [n, "∞" if Profile.free_build() else str(Profile.owned(cid))])
		cv.set_dimmed(n >= _limit(cid))
	for c in list.get_children():
		c.queue_free()
	var ids: Array = (deck["cards"] as Dictionary).keys()
	ids.sort_custom(func(a, b): return CardDB.card_ids.find(a) < CardDB.card_ids.find(b))
	for cid in ids:
		var row := PanelContainer.new()
		var st := UiTheme.box(Color("f3e9ce"), CardDB.card_color(cid), 0, 0)
		st.border_width_left = 6
		st.border_width_bottom = 1
		st.content_margin_top = 3
		st.content_margin_bottom = 3
		row.add_theme_stylebox_override("panel", st)
		var rh := UiTheme.hbox(8)
		rh.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(rh)
		var nl := UiTheme.label(CardDB.card_name(cid), 17, UiTheme.TEXT, 600)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rh.add_child(nl)
		rh.add_child(UiTheme.label(str(CardDB.type_names.get(CardDB.card(cid).get("type", ""), "")), 13, UiTheme.TEXT_DIM, 500))
		rh.add_child(UiTheme.label("×%d" % int(deck["cards"][cid]), 18, UiTheme.HEAD, 800))
		var target: String = cid
		row.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed:
				_remove(target))
		row.tooltip_text = "點一下移出 1 張"
		list.add_child(row)
	var total := DeckRules.count(deck)
	count_label.text = "%d / %d 張" % [total, DeckRules.DECK_SIZE]
	count_label.add_theme_color_override("font_color", UiTheme.GOOD if total == DeckRules.DECK_SIZE else UiTheme.HEAD)
	var errs: Array = Profile.deck_errors(deck)
	error_label.text = "" if errs.is_empty() else UiTheme.wrap_cjk(str(errs[0]), UiTheme.font(600), 15, 350)


func _auto_fill() -> void:
	var pool: Array = CardDB.cards_of(faction)
	pool.shuffle()
	var guard := 0
	while DeckRules.count(deck) < DeckRules.DECK_SIZE and guard < 60:
		guard += 1
		for cid in pool:
			if DeckRules.count(deck) >= DeckRules.DECK_SIZE:
				break
			var have := int(deck["cards"].get(cid, 0))
			if have == 0 and str(CardDB.card(cid).get("type", "")) == "quest" and not DeckRules.quests_in(CardDB, deck).is_empty():
				continue
			if have < mini(_limit(cid), 4 if guard < 8 else 99) and have < guard:
				deck["cards"][cid] = have + 1
	dirty = true
	_refresh()


func _save() -> void:
	if str(deck["name"]).strip_edges() == "":
		deck["name"] = CardDB.faction_name(faction)
	var idx: int = Profile.save_deck(index, deck)
	index = idx
	dirty = false
	var errs: Array = Profile.deck_errors(deck)
	main.show_screen("decks", {"index": idx})
	main.toast("已儲存" if errs.is_empty() else "已儲存，但還不能出戰：%s" % errs[0], UiTheme.HEAD if errs.is_empty() else UiTheme.DANGER)

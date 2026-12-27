extends "res://scripts/ui/screens/screen_base.gd"
## 收藏與圖鑑：各派系卡牌、合成，以及英雄故事。

const HeroPool := preload("res://scripts/core/hero_pool.gd")

var content: VBoxContainer
var tab := 0


func open(args := {}) -> void:
	tab = int(args.get("tab", 0))
	frame("收藏與圖鑑", 0.72, true)
	var names: Array = CardDB.faction_ids.map(func(f): return CardDB.faction_name(f))
	names.append("英雄故事")
	body.add_child(toggle_row(names, tab, func(i):
		tab = i
		_fill(), 19, 130))
	content = section("")
	body.add_child(content.get_meta("panel"))
	_fill()


func _fill() -> void:
	for c in content.get_children():
		c.queue_free()
	if tab >= CardDB.faction_ids.size():
		_fill_heroes()
		return
	var fid: String = CardDB.faction_ids[tab]
	var ids: Array = CardDB.cards_of(fid, false)
	var owned_kinds := 0
	var deckable := 0
	for cid in ids:
		if CardDB.is_deckable(cid):
			deckable += 1
			if Profile.owned(cid) > 0:
				owned_kinds += 1
	content.add_child(dim_label("已收集 %d／%d 種。點卡牌可以放大，或用粉塵合成。" % [owned_kinds, deckable]))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)
	for cid in ids:
		var cv = CardView.new()
		cv.setup(cid, 0.86)
		if CardDB.is_deckable(cid):
			cv.set_count(Profile.owned(cid))
			cv.set_dimmed(Profile.owned(cid) == 0)
		grid.add_child(cv)
		cv.pressed.connect(func(vw):
			Sfx.play("ui_click")
			_detail(vw.card_id, vw))
		cv.hovered.connect(func(vw, on): vw.set_highlight(on))


func _detail(cid: String, source) -> void:
	var holder: Control = main.modal(760)
	var v: VBoxContainer = holder.get_meta("box")
	var h := UiTheme.hbox(28)
	v.add_child(h)
	var cv = CardView.new()
	cv.setup(cid, 1.45)
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(cv)
	var info := UiTheme.vbox(10)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(info)
	info.add_child(UiTheme.label(CardDB.card_name(cid), 32, UiTheme.HEAD, 800, true))
	var rarity: String = CardDB.rarity(cid)
	if CardDB.is_deckable(cid):
		info.add_child(UiTheme.label(CardDB.RARITY_NAMES[rarity], 20, CardDB.RARITY_COLORS[rarity], 700))
		info.add_child(UiTheme.label("擁有 %d 張　牌組上限 %s" % [Profile.owned(cid), "不限" if CardDB.max_copies(cid) > 20 else "%d 張" % CardDB.max_copies(cid)], 18, UiTheme.TEXT, 600))
		info.add_child(UiTheme.label("合成需要 %d 粉塵（目前 %d）" % [Profile.craft_cost(cid), int(Profile.data["dust"])], 17, UiTheme.TEXT_DIM, 500))
		info.add_child(UiTheme.spacer(0, 0, true))
		var craft := UiTheme.button("合成 1 張", 20, 0, 52)
		craft.disabled = not Profile.can_craft(cid)
		craft.pressed.connect(func():
			if Profile.craft(cid):
				Sfx.play("reveal_rare")
				holder.queue_free()
				refresh_money()
				if is_instance_valid(source):
					source.set_count(Profile.owned(cid))
					source.set_dimmed(false)
				_detail(cid, source))
		info.add_child(craft)
	else:
		info.add_child(dim_label("由規則自動提供，不能放進牌組。", 17))
		info.add_child(UiTheme.spacer(0, 0, true))
	var close := UiTheme.button("關閉", 20, 0, 48)
	close.pressed.connect(holder.queue_free)
	info.add_child(close)


func _fill_heroes() -> void:
	var list := scroll_box(content, 12)
	var ids: Array = CardDB.hero_ids.filter(func(x): return x in Profile.data["heroes"])      # 已經有的排前面
	for hid in ids + CardDB.hero_ids.filter(func(x): return not x in ids):
		var d: Dictionary = CardDB.heroes[hid]
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UiTheme.skin("ui_slip"))
		list.add_child(p)
		var h := UiTheme.hbox(20)
		p.add_child(h)
		var pv = PortraitView.new()
		h.add_child(pv.setup(hid, Vector2(236, 150)))
		var mine: bool = hid in Profile.data["heroes"]
		if d.get("faction") != null:
			pv.set_locked(not mine)
		var v := UiTheme.vbox(6)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_child(v)
		var row := UiTheme.hbox(14)
		v.add_child(row)
		row.add_child(UiTheme.label(str(d["name"]), 26, UiTheme.HEAD, 800, true))
		row.add_child(UiTheme.label(CardDB.faction_name(str(d["faction"])) if d.get("faction") != null else "無派系", 17, CardDB.faction_color(d.get("faction")), 600))
		if d.get("faction") != null:
			var rar: String = HeroPool.rarity(CardDB, hid)
			row.add_child(UiTheme.label(CardDB.RARITY_NAMES[rar], 17, CardDB.RARITY_COLORS[rar], 700))
			if not mine:
				row.add_child(dim_label("還沒有這位英雄", 16))
		if str(d.get("lore", "")) != "":
			v.add_child(UiTheme.label("「%s」" % str(d["lore"]), 18, UiTheme.TEXT, 500, true))
		v.add_child(dim_label(str(d["ability"]) if d.get("ability") != null else "尚未參戰", 16))

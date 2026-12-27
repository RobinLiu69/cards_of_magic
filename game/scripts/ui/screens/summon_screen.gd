extends "res://scripts/ui/screens/stage_screen.gd"
## 角色召喚：和卡包分開的角色池。畫面後面是 3D 舞台（summon_stage.gd），這裡只管按鈕、名牌與流程。
## 抽的當下就已經存檔，之後都只是演出：隨時可以點一下跳過，中途離開也不會少拿。

const Stage := preload("res://scripts/summon/summon_stage.gd")

var home: Control                    # 大廳：按鈕、保底與機率
var pity_label: Label
var one_btn: Button
var multi_btn: Button
var results: Array = []
var at := 0


func open(_args := {}) -> void:
	set_stage(Stage.new())
	stage.show_owned(Profile.data["heroes"])
	stage.arrived.connect(func():
		if at >= 1 and at <= results.size():
			_name_plate(results[at - 1]))
	_build_home()
	build_head("角色召喚")
	_refresh()


func _build_home() -> void:
	home = Control.new()
	home.set_anchors_preset(Control.PRESET_FULL_RECT)
	home.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(home)
	var v := bottom_box(home, 190)
	pity_label = pale("", 21, GILT, 700)
	pity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(pity_label)
	var row := center_row(22)
	v.add_child(row)
	one_btn = UiTheme.brass(UiTheme.button("", 23, 300, 66))
	multi_btn = UiTheme.brass(UiTheme.button("", 23, 300, 66), true)
	for b in [[one_btn, 1], [multi_btn, HeroPool.multi(CardDB)]]:
		b[0].set_meta("silent", true)
		b[0].pressed.connect(draw_heroes.bind(b[1]))
		row.add_child(b[0])
	var cfg: Dictionary = HeroPool.cfg(CardDB)
	var odds := []
	for r in HeroPool.ORDER:
		odds.append("%s %d%%" % [CardDB.RARITY_NAMES[r], roundi(float(cfg["odds"][r]) * 100)])
	var refund: Array = HeroPool.ORDER.map(func(r): return str(HeroPool.dust(CardDB, r)))
	var note := pale("%s。抽到已經有的角色會變成粉塵（%s），粉塵可以合成卡牌。" % ["　".join(odds), "／".join(refund)], 17, SOFT, 500)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(note)


func _refresh() -> void:
	refresh_money()
	var all := HeroPool.heroes(CardDB).size()
	var missing: Array = Profile.heroes_missing()
	head_note.text = "　已經有 %d／%d 位" % [all - missing.size(), all]
	var n := HeroPool.multi(CardDB)
	one_btn.text = "召喚一次　%d 金幣" % Profile.hero_price()
	multi_btn.text = "召喚%s次　%d 金幣" % ["〇一二三四五六七八九十"[n] if n <= 10 else str(n), Profile.hero_price(n)]
	var gold := int(Profile.data["gold"])
	one_btn.disabled = missing.is_empty() or gold < Profile.hero_price()
	multi_btn.disabled = missing.is_empty() or gold < Profile.hero_price(n)
	if missing.is_empty():
		pity_label.text = "%d 位角色都到齊了" % all
		return
	var parts := []
	for k in [["new", "新的角色", true], ["legendary", "還沒有的傳說角色", missing.any(func(h): return HeroPool.rarity(CardDB, h) == "legendary")]]:
		if k[2]:
			var left := HeroPool.within(CardDB, Profile.data["hero_pity"], k[0])
			parts.append("%s一定有%s" % ["下一次" if left == 1 else "%d 次以內" % left, k[1]])
	pity_label.text = "　　".join(parts)


# ---------------------------------------------------------------- 流程

func draw_heroes(count: int) -> void:
	if stage.playing or not results.is_empty():
		return
	results = Profile.draw_heroes(count)
	if results.is_empty():
		main.toast("金幣不足，去對戰賺一點吧")
		Sfx.play("error")
		return
	Sfx.play("coin")
	refresh_money()
	at = 0
	_show_home(false)
	_next()


func _show_home(on: bool) -> void:
	home.create_tween().tween_property(home, "modulate:a", 1.0 if on else 0.0, 0.25)
	for b in [one_btn, multi_btn]:
		b.mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE
	head.visible = on
	catch_clicks(not on)
	show_skip(not on and results.size() > 1, _finish)


## 點一下：還在演就跳到結果，結果出來了就看下一位
func advance(_at := Vector2.ZERO) -> void:
	if stage.playing:
		stage.skip()
	elif plate != null and at <= results.size():
		Sfx.play("ui_click", -4.0)
		_next()


func _next() -> void:
	clear_plate()
	if at < results.size():
		at += 1
		stage.summon(results[at - 1], at == 1)
	elif results.size() > 1:
		_finish()
	else:
		_home()


func _finish() -> void:
	at = results.size() + 1
	show_skip(false)
	catch_clicks(false)
	stage.group(results)
	_group_plate()


func _home() -> void:
	clear_plate()
	results = []
	stage.home()
	_refresh()
	_show_home(true)


# ---------------------------------------------------------------- 名牌

func _name_plate(r: Dictionary) -> void:
	var id := str(r["id"])
	var rar := str(r["rarity"])
	var d: Dictionary = CardDB.heroes[id]
	var fac := str(d["faction"])
	var col := rarity_color(rar)
	new_plate()
	var strip := shade(Vector2(0.45, 0), Vector2(0, 0), 0.88)
	strip.anchor_left = 0.36
	strip.anchor_right = 1.0
	strip.anchor_bottom = 1.0
	plate.add_child(strip)
	var width := 610.0
	var v := UiTheme.vbox(12)
	v.anchor_left = 1.0
	v.anchor_right = 1.0
	v.anchor_bottom = 1.0
	v.offset_left = -width - 70
	v.offset_right = -70
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(v)
	var top := UiTheme.hbox(16)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(star_row(rar, 34))
	top.add_child(pale(CardDB.RARITY_NAMES[rar], 26, col, 800, true))
	v.add_child(top)
	var nm := str(d["name"])
	var size := 78
	while size > 40 and UiTheme.font(900, true).get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
		size -= 2
	v.add_child(pale(nm, size, Color.WHITE.lerp(col, 0.25), 900, true))
	v.add_child(rule_line(col, width))
	v.add_child(pale(CardDB.faction_name(fac), 27, bright(CardDB.faction_color(fac)), 700))
	if str(d.get("lore", "")) != "":
		v.add_child(pale(UiTheme.wrap_cjk("「%s」" % str(d["lore"]), UiTheme.font(500, true), 23, width), 23, Color("e6ddf4"), 500, true))
	v.add_child(UiTheme.spacer(0, 4))
	v.add_child(pale(UiTheme.wrap_cjk(str(d["ability"]), UiTheme.font(600), 21, width), 21, UiTheme.CREAM, 600))
	v.add_child(UiTheme.spacer(0, 6))
	var tag := UiTheme.panel("ui_brass" if r["new"] else "ui_slip")
	tag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_child(UiTheme.label("新的角色加入了" if r["new"] else "已經有了，化為 %d 粉塵" % int(r["dust"]), 22, UiTheme.TEXT, 700))
	v.add_child(tag)
	if r["new"] and not CardDB.cards_of(fac).any(func(c): return Profile.owned(c) > 0):
		v.add_child(pale(UiTheme.wrap_cjk("還沒有%s的卡牌：到「抽卡」選這個派系的課本就能收集。" % CardDB.faction_name(fac), UiTheme.font(500), 18, width), 18, SOFT, 500))
	for i in v.get_child_count():
		enter(v.get_child(i), i)
	hint_line(plate, "點一下看下一位（%d／%d）" % [at, results.size()] if results.size() > 1 else "點一下繼續", 0.765)


## 連抽的結算：每位角色腳下一張名條
func _group_plate() -> void:
	var v := bottom_box(new_plate(), 240, 16)
	var row := center_row(14)
	v.add_child(row)
	for i in results.size():
		var r: Dictionary = results[i]
		var c := UiTheme.vbox(2)
		c.custom_minimum_size = Vector2(226, 0)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var st := star_row(str(r["rarity"]), 24)
		st.alignment = BoxContainer.ALIGNMENT_CENTER
		c.add_child(st)
		var nm := CardDB.hero_name(str(r["id"]))
		for l in [pale(nm, 25 if nm.length() < 7 else 23, Color.WHITE.lerp(rarity_color(str(r["rarity"])), 0.3), 800, true),
				pale("新的角色" if r["new"] else "+%d 粉塵" % int(r["dust"]), 18, GILT if r["new"] else Color("bdb4d6"), 700)]:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			c.add_child(l)
		row.add_child(c)
		enter(c, i, 0.0)
	var btns := center_row()
	v.add_child(btns)
	var ok := UiTheme.brass(UiTheme.button("回到大廳", 23, 220, 60))
	ok.pressed.connect(_home)
	btns.add_child(ok)

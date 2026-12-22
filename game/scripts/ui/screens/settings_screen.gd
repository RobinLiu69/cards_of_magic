extends "res://scripts/ui/screens/screen_base.gd"
## 設定：名稱、音量、動畫速度、視窗、組牌限制與重設。


func open(_args := {}) -> void:
	frame("設定")
	var c := CenterContainer.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(c)
	var v := section("", false)
	(v.get_meta("panel") as Control).custom_minimum_size = Vector2(720, 0)
	v.add_theme_constant_override("separation", 18)
	c.add_child(v.get_meta("panel"))
	var name_edit := LineEdit.new()
	name_edit.text = Profile.player_name()
	name_edit.max_length = 12
	name_edit.custom_minimum_size = Vector2(380, 46)
	var commit := func():
		var n := name_edit.text.strip_edges()
		if n != "" and n != Profile.player_name():
			Profile.data["name"] = n
			Profile.save_profile()
	name_edit.text_submitted.connect(func(_t): commit.call())
	name_edit.focus_exited.connect(commit)
	name_edit.tree_exiting.connect(commit)
	v.add_child(_row("玩家名稱", name_edit))
	v.add_child(_row("音樂音量", _slider("music", 0.0, 1.0, 0.05, 0.55, func(_x): Sfx.apply_volumes(), true)))
	v.add_child(_row("音效音量", _slider("sfx", 0.0, 1.0, 0.05, 0.8, func(_x):
		Sfx.apply_volumes()
		Sfx.play("ui_click"), true)))
	v.add_child(_row("對戰動畫速度", _slider("anim_speed", 0.5, 3.0, 0.25, 1.0, func(_x): pass, false)))
	var full := CheckButton.new()
	full.focus_mode = Control.FOCUS_NONE
	full.button_pressed = bool(Profile.setting("fullscreen", false))
	full.toggled.connect(func(on):
		Profile.set_setting("fullscreen", on)
		main.apply_window_mode())
	v.add_child(_row("全螢幕（F11）", full))
	var free := CheckButton.new()
	free.focus_mode = Control.FOCUS_NONE
	free.button_pressed = Profile.free_build()
	free.toggled.connect(func(on): Profile.set_setting("free_build", on))
	v.add_child(_row("自由組牌（不限收藏）", free))
	v.add_child(dim_label("開啟後可以直接使用所有卡牌組牌，適合只想跟朋友對戰的時候。", 15))
	var reset := UiTheme.button("重設存檔", 18, 180, 46)
	reset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	reset.pressed.connect(func():
		main.confirm("收藏、牌組、金幣和戰績都會回到初始狀態，要重設嗎？", func():
			Profile.data = Profile.default_data()
			Profile.save_profile()
			Sfx.apply_volumes()
			main.show_screen("settings")
			main.toast("存檔已重設"), "重設"))
	v.add_child(reset)


func _row(text: String, w: Control) -> HBoxContainer:
	var h := UiTheme.hbox(20)
	var l := UiTheme.label(text, 20, UiTheme.TEXT, 600)
	l.custom_minimum_size = Vector2(230, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	h.add_child(w)
	return h


func _slider(key: String, mn: float, mx: float, step: float, default: float, on_change: Callable, percent: bool) -> HBoxContainer:
	var h := UiTheme.hbox(14)
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = step
	s.value = float(Profile.setting(key, default))
	s.custom_minimum_size = Vector2(300, 32)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := UiTheme.label("", 18, UiTheme.GOLD_BRIGHT, 700)
	l.custom_minimum_size = Vector2(70, 0)
	var show := func(x: float): l.text = "%d%%" % roundi(x * 100) if percent else "%.2f×" % x
	show.call(s.value)
	s.value_changed.connect(func(x):
		Profile.set_setting(key, x)
		show.call(x)
		on_change.call(x))
	h.add_child(s)
	h.add_child(l)
	return h

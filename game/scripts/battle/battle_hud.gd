extends CanvasLayer
## 對戰介面：手牌、玩家資訊框、提示列、選擇對話框、紀錄、卡牌預覽、回合橫幅、結算畫面。

const UiTheme := preload("res://scripts/ui/ui_theme.gd")
const CardView := preload("res://scripts/ui/card_view.gd")

const PortraitView := preload("res://scripts/ui/portrait_view.gd")
const HAND_SCALE := 0.62
const REVEAL_SCALE := 0.95      # 左上角展示的牌
const REVEAL_TOP := 92.0
const STOLEN_SCALE := 0.50
const BAR_W := 196.0
const SAFE_HP: int = preload("res://scripts/core/engine.gd").SAFE_HP
const RPS_LABELS := ["石頭", "布", "剪刀"]

var view
var root: Control
var local_seat := -1
var players: Array = []
var state := {}
var frames := {}            # seat -> Dictionary of widgets
var hand_root: Control
var hand_views: Array = []  # CardView
var hand_hover: Control = null
var stolen_views: Array = []  # 盜竊區（右下角）
var stolen_tag: PanelContainer
var stolen_label: Label
var playable: Array = []
var tucked := false
var end_btn: Button
var power_btn: Button
var order_btn: Button
var _order_uid := -1
var revive_btn: Button
var piles_btn: Button
var log_btn: Button
var menu_btn: Button
var turn_label: Label
var top_bar: HBoxContainer
var prompt_panel: PanelContainer
var prompt_label: Label
var prompt_cancel: Button
var prompt_confirm: Button
var dialog_layer: Control      # 需要回答的決策
var util_layer: Control        # 牌堆、確認視窗等，不影響決策
var preview: Control = null
var log_panel: PanelContainer
var log_text: RichTextLabel
var banner: Label
var reveal_holder: Control
var menu_panel: PanelContainer
var concede_btn: Button
var overlay: Control = null
var _revive_ids: Array = []


func setup(battle_view, player_list: Array, me: int) -> void:
	view = battle_view
	players = player_list
	local_seat = me
	layer = 2
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.build()
	add_child(root)
	_build_top()
	_build_frames()
	_build_hand()
	_build_side_buttons()
	_build_prompt()
	_build_log()
	root.move_child(menu_panel, -1)            # 選單要在玩家資訊框和手牌上面
	banner = UiTheme.title("", 64)
	banner.set_anchors_preset(Control.PRESET_CENTER)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner.size = Vector2(1200, 120)
	banner.position = Vector2(-600, -140)
	banner.modulate.a = 0.0
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(banner)
	reveal_holder = Control.new()
	reveal_holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	reveal_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(reveal_holder)
	dialog_layer = Control.new()
	dialog_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	dialog_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dialog_layer)
	util_layer = Control.new()
	util_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	util_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(util_layer)


## 劇情對戰：在輪次旁邊寫著這一場要做什麼
func show_goal(text: String) -> void:
	var slip := UiTheme.panel("ui_slip_on")
	slip.add_child(UiTheme.label("目標：" + text, 19, UiTheme.HEAD, 700))
	top_bar.add_child(slip)


func screen_size() -> Vector2:
	return root.get_viewport_rect().size if root != null else Vector2(1600, 900)


# ---------------------------------------------------------------- 上方列與選單

func _build_top() -> void:
	var bar := UiTheme.hbox(10)
	bar.position = Vector2(16, 12)
	root.add_child(bar)
	turn_label = UiTheme.label("準備中…", 19, UiTheme.HEAD, 700)
	var slip := UiTheme.panel("ui_slip")
	slip.add_child(turn_label)
	bar.add_child(slip)
	top_bar = bar
	var right := UiTheme.hbox(8)
	right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	right.position = Vector2(-340, 10)
	right.size = Vector2(330, 44)
	right.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(right)
	log_btn = UiTheme.button("紀錄／聊天" if view.callbacks.has("chat") else "紀錄", 17, 72, 40)
	log_btn.pressed.connect(func(): log_panel.visible = not log_panel.visible)
	right.add_child(log_btn)
	piles_btn = UiTheme.button("牌堆", 17, 72, 40)
	piles_btn.pressed.connect(show_piles)
	right.add_child(piles_btn)
	menu_btn = UiTheme.button("選單", 17, 72, 40)
	menu_btn.pressed.connect(_toggle_menu)
	right.add_child(menu_btn)
	menu_panel = UiTheme.panel()
	menu_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	menu_panel.position = Vector2(-300, 60)
	menu_panel.visible = false
	root.add_child(menu_panel)
	var mv := UiTheme.vbox(8)
	menu_panel.add_child(mv)
	mv.add_child(UiTheme.label("動畫速度", 17, UiTheme.TEXT_DIM))
	var sp := HSlider.new()
	sp.min_value = 0.5
	sp.max_value = 3.0
	sp.step = 0.25
	sp.value = float(Profile.setting("anim_speed", 1.0))
	sp.custom_minimum_size = Vector2(240, 28)
	sp.value_changed.connect(func(v):
		Profile.set_setting("anim_speed", v)
		view.ui_speed(v))
	mv.add_child(sp)
	var music := HSlider.new()
	music.min_value = 0.0
	music.max_value = 1.0
	music.step = 0.05
	music.value = float(Profile.setting("music", 0.55))
	music.custom_minimum_size = Vector2(240, 28)
	music.value_changed.connect(func(v):
		Profile.set_setting("music", v)
		Sfx.apply_volumes())
	mv.add_child(UiTheme.label("音樂音量", 17, UiTheme.TEXT_DIM))
	mv.add_child(music)
	var sfxs := HSlider.new()
	sfxs.min_value = 0.0
	sfxs.max_value = 1.0
	sfxs.step = 0.05
	sfxs.value = float(Profile.setting("sfx", 0.8))
	sfxs.custom_minimum_size = Vector2(240, 28)
	sfxs.value_changed.connect(func(v):
		Profile.set_setting("sfx", v)
		Sfx.apply_volumes())
	mv.add_child(UiTheme.label("音效音量", 17, UiTheme.TEXT_DIM))
	mv.add_child(sfxs)
	concede_btn = UiTheme.button("投降", 19, 240, 44)
	concede_btn.pressed.connect(func():                    # 不再問一次：選單本身就是一道確認
		menu_panel.visible = false
		view.ui_concede())
	mv.add_child(concede_btn)
	var leave := UiTheme.button("離開對戰", 19, 240, 44)
	leave.pressed.connect(func():
		menu_panel.visible = false
		confirm_dialog(str(view.callbacks.get("leave_warning", "確定要離開對戰嗎？")), func(): view.ui_leave()))
	mv.add_child(leave)


func _toggle_menu() -> void:
	menu_panel.visible = not menu_panel.visible
	concede_btn.disabled = not view.can_concede()


# ---------------------------------------------------------------- 玩家資訊框

func _build_frames() -> void:
	for p in players:
		var seat: int = p["seat"]
		var color: Color = view.seat_color(seat)
		var panel := UiTheme.panel("ui_slip")               # 一張夾著緞帶書籤的名牌
		panel.custom_minimum_size = Vector2(300, 0)
		panel.mouse_filter = Control.MOUSE_FILTER_PASS
		root.add_child(panel)
		var v := UiTheme.hbox(10)
		panel.add_child(v)
		var pv = PortraitView.new()
		pv.setup(str(p["hero"]), Vector2(64, 78), color.darkened(0.15))
		pv.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		v.add_child(pv)
		var col := UiTheme.vbox(2)
		v.add_child(col)
		var top := UiTheme.hbox(6)
		col.add_child(top)
		var hero_name := UiTheme.label(CardDB.hero_name(str(p["hero"])), 17, CardDB.faction_color(p.get("faction", "")), 800, true)
		top.add_child(hero_name)
		var pname := UiTheme.label(str(p["name"]) + ("（你）" if seat == local_seat else ""), 13, UiTheme.TEXT_DIM, 500)
		pname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pname.clip_text = true
		top.add_child(pname)
		var bar_bg := Panel.new()
		bar_bg.custom_minimum_size = Vector2(BAR_W, 19)
		var bs := UiTheme.box(Color("cdbb93"), Color("4a3a2c"), 1, 2)
		bar_bg.add_theme_stylebox_override("panel", bs)
		col.add_child(bar_bg)
		var fill := Panel.new()
		fill.add_theme_stylebox_override("panel", UiTheme.box(Color("a92a26"), Color("6a1218"), 1, 2))
		fill.size = Vector2(BAR_W, 19)
		bar_bg.add_child(fill)
		var notch := ColorRect.new()                        # 半血保險的界線
		notch.color = Color(UiTheme.CREAM, 0.9)
		notch.position = Vector2(BAR_W * 0.5 - 1, 1)
		notch.size = Vector2(2, 17)
		bar_bg.add_child(notch)
		var shield_fill := Panel.new()
		shield_fill.add_theme_stylebox_override("panel", UiTheme.box(Color("3f8ad0"), Color("173c70"), 1, 1))
		shield_fill.size = Vector2(0, 7)
		shield_fill.position = Vector2(0, 12)
		bar_bg.add_child(shield_fill)
		var hp_text := UiTheme.label("20 / 20", 14, UiTheme.CREAM, 800)
		hp_text.size = Vector2(BAR_W, 19)
		hp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hp_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hp_text.add_theme_color_override("font_outline_color", Color("2b1418"))
		hp_text.add_theme_constant_override("outline_size", 5)
		bar_bg.add_child(hp_text)
		var stats := UiTheme.label("", 14, UiTheme.TEXT, 600)
		col.add_child(stats)
		var extra := UiTheme.label("", 13, UiTheme.HEAD, 600)
		extra.custom_minimum_size = Vector2(BAR_W, 0)
		extra.visible = false
		col.add_child(extra)
		var tab := Panel.new()                              # 座位顏色的書籤帶
		tab.add_theme_stylebox_override("panel", UiTheme.box(color, color.darkened(0.45), 1, 0))
		tab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tab.size = Vector2(13, 30)
		if view.is_mate(seat):                              # 2v2 的隊友：書籤上寫字
			tab.size = Vector2(50, 27)
			var tl := UiTheme.label("隊友", 15, UiTheme.CREAM, 800)
			tl.size = tab.size
			tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			tab.add_child(tl)
		root.add_child(tab)
		_ignore_mouse(v)
		var mark := Panel.new()
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.visible = false
		root.add_child(mark)
		panel.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				view.ui_frame_clicked(seat))
		frames[seat] = {"panel": panel, "tab": tab, "fill": fill, "notch": notch, "shield": shield_fill, "hp": hp_text,
			"stats": stats, "extra": extra, "color": color, "pname": pname, "mark": mark}


func _ignore_mouse(n: Control) -> void:
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in n.get_children():
		if c is Control:
			_ignore_mouse(c)


## 標出可以點選的玩家資訊框（紅色＝攻擊目標，綠色＝有利效果）
func mark_frames(seats: Array, friendly: bool) -> void:
	for seat in frames:
		var m: Panel = frames[seat]["mark"]
		m.visible = seat in seats
		if m.visible:
			var col := Color("4f9a34") if friendly else Color("c8321e")
			var st := UiTheme.box(Color(0, 0, 0, 0), col, 4, 5)
			st.shadow_color = Color(col, 0.45)
			st.shadow_size = 9
			st.draw_center = false
			m.add_theme_stylebox_override("panel", st)


func position_frames(screen_pos: Dictionary) -> void:
	var ss := screen_size()
	for seat in frames:
		var f: Dictionary = frames[seat]
		var panel: PanelContainer = f["panel"]
		var mark: Panel = f["mark"]
		(f["tab"] as Panel).position = panel.position + Vector2(panel.size.x - 15 - (f["tab"] as Panel).size.x, -8)
		mark.position = panel.position - Vector2(5, 5)
		mark.size = panel.size + Vector2(10, 10)
		if seat == local_seat:
			panel.position = Vector2(16, ss.y - panel.size.y - 16)
			continue
		if not screen_pos.has(seat):
			continue
		var p: Vector2 = screen_pos[seat]
		var pos := p
		if absf(p.x - ss.x * 0.5) < 140.0:
			pos += Vector2(80, -40)            # 正對面的玩家：放在英雄右側
		elif p.x < ss.x * 0.5:
			pos += Vector2(-panel.size.x - 50, -30)
			pos.y = maxf(pos.y, REVEAL_TOP + CardView.BASE.y * REVEAL_SCALE + 16.0)      # 上面留給展示的牌
		else:
			pos += Vector2(50, -30)
		pos.x = clampf(pos.x, 10, ss.x - panel.size.x - 10)
		pos.y = clampf(pos.y, 56, ss.y - panel.size.y - 220)
		panel.position = pos


func update_state(s: Dictionary) -> void:
	state = s
	var cur: int = int(s.get("current", -1))
	var cur_name := ""
	for p in s.get("players", []):
		var seat: int = p["seat"]
		if int(p["seat"]) == cur:
			cur_name = str(p["name"])
		if not frames.has(seat):
			continue
		var f: Dictionary = frames[seat]
		var hp := int(p["hp"])
		var top := maxi(int(p["max_hp"]), 1)
		var mx := mini(top, maxi(30, hp))      # 上限 100 的英雄從 30 點開始：以 30 點為滿格，超過就一直是滿的
		var sh := int(p["shield"])
		(f["fill"] as Panel).size = Vector2(BAR_W * clampf(float(hp) / mx, 0.0, 1.0), 19)
		(f["notch"] as ColorRect).position.x = BAR_W * float(SAFE_HP) / mx - 1
		(f["shield"] as Panel).size = Vector2(BAR_W * clampf(float(sh) / mx, 0.0, 1.0), 7)
		(f["shield"] as Panel).visible = sh > 0
		(f["fill"] as Panel).visible = hp > 0
		(f["hp"] as Label).text = "%d / %d%s" % [hp, top, ("　護盾 %d" % sh) if sh > 0 else ""]
		var parts := ["手牌 %d" % int(p["hand_count"]), "牌庫 %d" % int(p["deck_count"])]
		if str(p.get("faction", "")) == "fallen" or int(p.get("soul", 0)) > 0:
			parts.push_front("靈能 %d" % int(p.get("soul", 0)))
		if int(p["plague"]) > 0:
			parts.append("瘟疫 %d" % int(p["plague"]))
		if not (p["sacrificed"] as Array).is_empty():
			parts.append("獻祭 %d" % (p["sacrificed"] as Array).size())
		if int(p.get("stolen_count", 0)) > 0:
			parts.append("盜竊 %d" % int(p["stolen_count"]))
		(f["stats"] as Label).text = "　".join(parts)
		(f["stats"] as Label).add_theme_color_override("font_color", UiTheme.GOOD if int(p["plague"]) > 0 else UiTheme.TEXT)
		var extra := []
		for q in p.get("quests", []):
			extra.append("%s %d/%d" % [CardDB.card_name(str(q["id"])), int(q["stage"]), (CardDB.card(str(q["id"])).get("stages", []) as Array).size()])
		if p.get("barrier", false):
			extra.append("結界")
		if p.get("spread_fear", false):
			extra.append("散佈恐懼")
		if int(p.get("battery", 0)) > 0:
			extra.append("電池 %d" % int(p["battery"]))
		if p.get("double_next", false):
			extra.append("下一法術雙重觸發")
		extra.append_array(status_tokens(p))
		if str(p.get("faction", "")) == "holy":
			extra.append("聖劍 %d/%d" % [int(p.get("sword_dmg", 1)), int(p.get("sword_shield", 1))])
		(f["extra"] as Label).text = UiTheme.wrap_tokens(extra, UiTheme.font(600), 13, BAR_W)
		(f["extra"] as Label).visible = not extra.is_empty()
		var panel: PanelContainer = f["panel"]
		panel.add_theme_stylebox_override("panel", UiTheme.skin("ui_slip_on" if seat == cur and bool(p["alive"]) else "ui_slip"))
		panel.modulate = Color.WHITE if p["alive"] else Color(0.86, 0.82, 0.76, 0.72)
		panel.reset_size()
		if not p["alive"]:
			(f["hp"] as Label).text = "淘汰"
		elif p.get("down", false):
			(f["hp"] as Label).text = "沉睡中（會以 %d 醒來）" % int(p.get("witness", 0))
	turn_label.text = "第 %d 輪　%s 的回合　瘟疫向%s傳遞" % [int(s.get("round", 0)), cur_name, "右" if int(s.get("direction", 1)) == 1 else "左"]
	if s.get("game_over", false):
		turn_label.text = "對戰結束"
	var me := _me(s)
	if not me.is_empty() and me.has("hand"):
		set_hand(me["hand"])
		set_stolen(me.get("stolen", []))
		power_btn.tooltip_text = "%s：%s" % [CardDB.hero_name(str(me["hero"])), str(CardDB.card(str(me["hero"])).get("ability", ""))]


## 詐術術師與夢境行者留在身上的效果
static func status_tokens(p: Dictionary) -> Array:
	var out := []
	if p.get("safe", false):
		out.append("半血保險")
	if p.get("chained", false):
		out.append("鎖鏈")
	if p.get("silenced", false):
		out.append("不能施法")
	if p.get("covert", false):
		out.append("秘密行動")
	if p.get("ward", false):
		out.append("不可見之牆")
	if p.get("plated", false):
		out.append("裝甲鍍層")
	if p.get("exposed", false):
		out.append("破綻")
	if p.get("charmed", false):
		out.append("被魅惑")
	if int(p.get("witness", 0)) > 0 and not p.get("down", false):
		out.append("見證死亡 %d" % int(p["witness"]))
	if int(p.get("robbery", 0)) > 0:
		out.append("搶劫待發")
	if int(p.get("gift", 0)) > 0:
		out.append("惡魔的禮物")
	if p.get("mirror", false):
		out.append("折射鏡")
	if p.get("double_night", false):
		out.append("下個惡夢兩次")
	if p.get("double_sweet", false):
		out.append("下個美夢兩次")
	match str(p.get("dream_last", "")):
		"nightmare":
			out.append("接下來：美夢")
		"sweet":
			out.append("接下來：惡夢")
	if int(p.get("temp_shield", 0)) > 0:
		out.append("夢盾 %d" % int(p["temp_shield"]))
	return out


func _me(s: Dictionary) -> Dictionary:
	for p in s.get("players", []):
		if int(p["seat"]) == local_seat:
			return p
	return {}


# ---------------------------------------------------------------- 手牌

func _build_hand() -> void:
	hand_root = Control.new()
	hand_root.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	hand_root.position = Vector2(0, -10)
	hand_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hand_root)
	stolen_tag = UiTheme.panel("ui_slip")
	stolen_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stolen_label = UiTheme.label("", 14, UiTheme.HEAD, 700)
	stolen_tag.add_child(stolen_label)
	stolen_tag.visible = false
	hand_root.add_child(stolen_tag)


func set_hand(cards: Array) -> void:
	hand_views = _sync_views(hand_views, cards, HAND_SCALE)
	_layout_hand(true)
	_order_hand()
	_apply_playable()


## 盜竊區：只有自己看得到內容，每張都標明是誰的牌
func set_stolen(cards: Array) -> void:
	stolen_views = _sync_views(stolen_views, cards, STOLEN_SCALE)
	for i in cards.size():
		stolen_views[i].set_count_text("%s的" % view.player_name(int(cards[i].get("origin", -1))).left(6) if int(cards[i].get("origin", -1)) != local_seat else "自己藏的")
	stolen_tag.visible = not cards.is_empty()
	stolen_label.text = "盜竊區（%d）　用過會歸還" % cards.size()
	_layout_stolen(true)
	_order_hand()
	_apply_playable()


func _sync_views(views: Array, cards: Array, scale_value: float) -> Array:
	var keep := {}
	for c in cards:
		keep[int(c["uid"])] = c
	var existing := {}
	for v in views:
		if keep.has(v.uid):
			existing[v.uid] = v
			continue
		if v == hand_hover:
			hand_hover = null
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tw: Tween = v.create_tween()
		tw.tween_property(v, "modulate:a", 0.0, 0.2)
		tw.tween_callback(v.queue_free)
	var ordered := []
	for c in cards:
		var u := int(c["uid"])
		ordered.append(existing[u] if existing.has(u) else _make_hand_card(c, scale_value))
	return ordered


func _make_hand_card(c: Dictionary, scale_value: float) -> Control:
	var cv = CardView.new()
	cv.setup(str(c["id"]), scale_value, {"uid": int(c["uid"])})
	hand_root.add_child(cv)
	var ss := screen_size()
	cv.position = Vector2(ss.x - 140, -260)
	cv.pivot_offset = cv.custom_minimum_size * Vector2(0.5, 1.0)
	cv.pressed.connect(func(v):
		update_hand_hover(view.mouse_pos)
		view.ui_hand_clicked((hand_hover if hand_hover != null else v).uid))
	cv.right_pressed.connect(func(v): show_preview((hand_hover if hand_hover != null else v).card_id, {}))
	if tucked:
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return cv


## 選目標時把手牌收低，並讓滑鼠穿過去，才點得到自己的英雄
func set_tucked(on: bool) -> void:
	if tucked == on:
		return
	tucked = on
	if on:
		hand_hover = null
	for cv in hand_views + stolen_views:
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE if on else Control.MOUSE_FILTER_STOP
	_layout_hand(true)
	_layout_stolen(true)


func _layout_stolen(animate: bool) -> void:
	var n := stolen_views.size()
	if n == 0:
		return
	var ss := screen_size()
	var w: float = CardView.BASE.x * STOLEN_SCALE
	var h: float = CardView.BASE.y * STOLEN_SCALE
	var room := 318.0
	var spacing := minf(w + 6.0, (room - w) / maxf(n - 1, 1))
	var x0 := ss.x - 34.0 - w - spacing * (n - 1)
	for i in n:
		var cv: Control = stolen_views[i]
		var target := Vector3(x0 + i * spacing, -h * 0.86, 0)
		var k := 1.0
		if tucked:
			target.y = -h * 0.2
		elif cv == hand_hover:
			k = 1.95
			target.y = -h
			target.x = minf(target.x, ss.x - w * 0.5 * (k + 1.0) - 8.0)
		_glide(cv, Vector2(target.x, target.y), target.z, k, animate)
	stolen_tag.reset_size()
	stolen_tag.position = Vector2(ss.x - 26.0 - stolen_tag.size.x, -h * 0.86 - stolen_tag.size.y - 4.0)
	stolen_tag.modulate.a = 0.0 if tucked or hand_hover in stolen_views else 1.0


func _glide(cv: Control, target: Vector2, rot: float, k: float, animate: bool) -> void:
	if animate:
		var tw: Tween = cv.create_tween().set_parallel(true)
		tw.tween_property(cv, "position", target, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(cv, "rotation", rot, 0.25)
		tw.tween_property(cv, "scale", Vector2.ONE * k, 0.18)
	else:
		cv.position = target
		cv.rotation = rot


func _layout_hand(animate: bool) -> void:
	var n := hand_views.size()
	if n == 0:
		return
	var ss := screen_size()
	var w: float = CardView.BASE.x * HAND_SCALE
	var h: float = CardView.BASE.y * HAND_SCALE
	var spacing := minf(w + 8.0, 760.0 / maxf(n, 1))
	var total := spacing * (n - 1) + w
	var x0 := ss.x * 0.5 - total * 0.5
	for i in n:
		var cv: Control = hand_views[i]
		var off := i - (n - 1) * 0.5
		var target := Vector2(x0 + i * spacing, -h * 0.72 + absf(off) * absf(off) * 2.0)
		var rot := deg_to_rad(off * 2.2)
		if tucked:
			target.y = -h * 0.2
		elif cv == hand_hover:
			target.y = -h
			rot = 0.0
		_glide(cv, target, rot, 1.65 if cv == hand_hover else 1.0, animate)


## 滑鼠在哪張手牌上。用橫向位置決定，左右移動時換牌的距離才會一樣；
## 不能靠控制項自己判斷，因為放大的那張會蓋住左邊的牌
func update_hand_hover(mouse: Vector2) -> void:
	if tucked:
		return
	var want = null
	var over := get_viewport().gui_get_hovered_control()
	for views in [hand_views, stolen_views]:
		if not (over in views):
			continue
		var k := HAND_SCALE if views == hand_views else STOLEN_SCALE
		var rest_top: float = hand_root.global_position.y - CardView.BASE.y * k * (0.72 if views == hand_views else 0.86)
		if hand_hover in views and mouse.y < rest_top:           # 在放大的牌上半部：維持這張
			want = hand_hover
		else:
			want = views[_hand_slot(views, mouse.x)]
	if want == hand_hover:
		return
	hand_hover = want
	_layout_hand(true)
	_layout_stolen(true)
	_order_hand()


## 手牌的前後順序用節點順序排，不用 z_index：z_index 會讓手牌浮到對話框和選單上面
func _order_hand() -> void:
	for cv in hand_views + stolen_views:
		if cv != hand_hover:
			hand_root.move_child(cv, -1)
	if hand_hover != null:
		hand_root.move_child(hand_hover, -1)


## 靜止排列時，這個橫向位置露出來的是第幾張（後面的牌疊在前面的上面）
func _hand_slot(views: Array, x: float) -> int:
	var n := views.size()
	var ss := screen_size()
	var x0 := 0.0
	var step := 0.0
	if views == hand_views:
		var w: float = CardView.BASE.x * HAND_SCALE
		step = minf(w + 8.0, 760.0 / maxf(n, 1))
		x0 = ss.x * 0.5 - (step * (n - 1) + w) * 0.5
	else:
		var w2: float = CardView.BASE.x * STOLEN_SCALE
		step = minf(w2 + 6.0, (318.0 - w2) / maxf(n - 1, 1))
		x0 = ss.x - 34.0 - w2 - step * (n - 1)
	return clampi(floori((x - hand_root.global_position.x - x0) / step), 0, n - 1)


func set_playable(uids: Array) -> void:
	playable = uids
	_apply_playable()


func _apply_playable() -> void:
	for cv in hand_views + stolen_views:
		cv.set_highlight(cv.uid in playable)


# ---------------------------------------------------------------- 右側按鈕

func _build_side_buttons() -> void:
	var box := UiTheme.vbox(10)
	box.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	box.position = Vector2(-190, -40)
	box.custom_minimum_size = Vector2(172, 0)
	root.add_child(box)
	revive_btn = UiTheme.button("復活怨魂", 18, 172, 46)
	revive_btn.visible = false
	revive_btn.pressed.connect(func():
		if not _revive_ids.is_empty():
			view.ui_revive(_revive_ids[0]))
	box.add_child(revive_btn)
	order_btn = UiTheme.button("百夫長：指揮", 18, 172, 46)
	order_btn.tooltip_text = "每回合一次：使一名友方攻擊（不視為普通攻擊）"
	order_btn.visible = false
	order_btn.pressed.connect(func():
		if _order_uid >= 0:
			view.ui_ability(_order_uid))
	box.add_child(order_btn)
	power_btn = UiTheme.button("英雄能力", 18, 172, 46)
	power_btn.visible = false
	power_btn.pressed.connect(func(): view.ui_hero_power())
	box.add_child(power_btn)
	end_btn = UiTheme.button("結束回合", 24, 172, 64)
	end_btn.disabled = true
	end_btn.pressed.connect(func(): view.ui_end_turn())
	box.add_child(end_btn)


func set_action_buttons(legal: Dictionary) -> void:
	var active := not legal.is_empty()
	end_btn.disabled = not active
	end_btn.text = "結束回合" if active else "等待中…"
	power_btn.visible = active and bool(legal.get("hero_power", false))
	power_btn.text = "靈能轉換" if str(_me(state).get("hero", "")) == "fallen_warrior" else "英雄能力"
	_order_uid = -1
	for uid in (legal.get("ability", []) if active else []):
		if view.units.has(int(uid)) and view.units[int(uid)].card_id == "centurion":
			_order_uid = int(uid)
	order_btn.visible = _order_uid >= 0
	_revive_ids = legal.get("revive", []) if active else []
	revive_btn.visible = not _revive_ids.is_empty()
	var glow := active and (legal.get("play", []) as Array).is_empty() and (legal.get("attack", {}) as Dictionary).is_empty() \
		and (legal.get("device", []) as Array).is_empty() and (legal.get("ability", []) as Array).is_empty()
	if glow:
		UiTheme.brass(end_btn, true)
	else:
		UiTheme.unbrass(end_btn)


# ---------------------------------------------------------------- 提示列

func _build_prompt() -> void:
	prompt_panel = UiTheme.panel()
	prompt_panel.custom_minimum_size = Vector2(380, 0)
	prompt_panel.visible = false
	root.add_child(prompt_panel)
	var pv := UiTheme.vbox(10)
	prompt_panel.add_child(pv)
	prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE       # 除了按鈕，點擊都穿過去
	pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_label = UiTheme.label("", 20, UiTheme.TEXT, 600)
	prompt_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pv.add_child(prompt_label)
	var h := UiTheme.hbox(12)
	pv.add_child(h)
	prompt_confirm = UiTheme.button("確定", 18, 96, 44)
	prompt_confirm.pressed.connect(func(): view.ui_confirm())
	h.add_child(prompt_confirm)
	prompt_cancel = UiTheme.button("取消", 18, 96, 44)
	prompt_cancel.pressed.connect(func(): view.ui_cancel())
	h.add_child(prompt_cancel)


func show_prompt(text: String, cancellable := false, confirm_text := "") -> void:
	prompt_label.text = UiTheme.wrap_cjk(text, UiTheme.font(600), 20, 318)
	prompt_cancel.visible = cancellable
	prompt_confirm.visible = confirm_text != ""
	prompt_confirm.text = confirm_text
	prompt_panel.visible = true
	prompt_panel.reset_size()
	# 選目標時手牌會收起來，右下角正好空著；放高一點會蓋住站在最右邊的召喚物
	var ss := screen_size()
	prompt_panel.position = Vector2(ss.x - prompt_panel.size.x - 18, minf(ss.y * 0.70, ss.y - prompt_panel.size.y - 14))


func clear_prompt() -> void:
	prompt_panel.visible = false


# ---------------------------------------------------------------- 對話框

func _dialog(title_text: String, width := 640.0, dim := true, util := false) -> VBoxContainer:
	var parent_layer := util_layer if util else dialog_layer
	for c in parent_layer.get_children():
		c.queue_free()
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_STOP if dim else Control.MOUSE_FILTER_IGNORE
	parent_layer.add_child(holder)
	if dim:
		var bg := ColorRect.new()
		bg.color = Color(0.16, 0.12, 0.14, 0.38)
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(center)
	var panel := UiTheme.panel()
	panel.custom_minimum_size = Vector2(width, 0)
	center.add_child(panel)
	var v := UiTheme.vbox(14)
	panel.add_child(v)
	var t := UiTheme.label(title_text, 23, UiTheme.HEAD, 700, true)
	t.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	holder.modulate.a = 0.0
	holder.create_tween().tween_property(holder, "modulate:a", 1.0, 0.15)
	return v


func close_dialog() -> void:
	for c in dialog_layer.get_children():
		c.queue_free()


func close_util() -> void:
	for c in util_layer.get_children():
		c.queue_free()


func confirm_dialog(text: String, on_yes: Callable) -> void:
	var v := _dialog(text, 520, true, true)
	var h := UiTheme.hbox(16)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)
	var yes := UiTheme.button("確定", 20, 160)
	yes.pressed.connect(func():
		close_util()
		on_yes.call())
	h.add_child(yes)
	var no := UiTheme.button("取消", 20, 160)
	no.pressed.connect(close_util)
	h.add_child(no)


func show_options(prompt: String, options: Array, cancellable: bool) -> void:
	var v := _dialog(prompt, 620)
	for i in options.size():
		var b := UiTheme.button(str(options[i]), 20, 0, 52)
		var idx := i
		b.pressed.connect(func():
			close_dialog()
			view.ui_answer(idx))
		v.add_child(b)
	if cancellable:
		var c := UiTheme.button("取消", 18, 0, 44)
		c.pressed.connect(func():
			close_dialog()
			view.ui_answer(-1))
		v.add_child(c)


func show_number(prompt: String, mn: int, mx: int, default_value: int) -> void:
	var v := _dialog(prompt, 600)
	var val := UiTheme.title(str(default_value), 56)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(val)
	var sl := HSlider.new()
	sl.min_value = mn
	sl.max_value = mx
	sl.step = 1
	sl.value = default_value
	sl.custom_minimum_size = Vector2(480, 32)
	sl.value_changed.connect(func(x): val.text = str(int(x)))
	v.add_child(sl)
	var h := UiTheme.hbox(10)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)
	for d in [-1, 1]:
		var b := UiTheme.button("－" if d < 0 else "＋", 22, 64, 48)
		var delta: int = d
		b.pressed.connect(func(): sl.value = clampi(int(sl.value) + delta, mn, mx))
		h.add_child(b)
	var ok := UiTheme.button("確定", 22, 200, 52)
	ok.pressed.connect(func():
		close_dialog()
		view.ui_answer(int(sl.value)))
	h.add_child(ok)


func show_cards(prompt: String, cards: Array, mn: int, mx: int, cancellable: bool) -> void:
	var v := _dialog(prompt, 980)
	var info := UiTheme.label("", 17, UiTheme.TEXT_DIM, 500)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(info)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(940, 250)
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var row := UiTheme.hbox(10)
	scroll.add_child(row)
	var chosen := []
	var ok := UiTheme.button("確定", 20, 200, 50)
	info.visible = mx > 0
	var refresh := func():
		info.text = "已選 %d 張（需要 %s 張）" % [chosen.size(), str(mn) if mn == mx else "%d～%d" % [mn, mx]]
		ok.disabled = chosen.size() < mn or chosen.size() > mx
	for c in cards:
		var cv = CardView.new()
		cv.setup(str(c["id"]), 0.78, {"uid": int(c["uid"])})
		row.add_child(cv)
		cv.pressed.connect(func(view_node):
			var u: int = view_node.uid
			if u in chosen:
				chosen.erase(u)
				view_node.set_highlight(false)
			else:
				if mx == 1 and chosen.size() == 1:
					for other in row.get_children():
						other.set_highlight(false)
					chosen.clear()
				if chosen.size() < mx:
					chosen.append(u)
					view_node.set_highlight(true)
			refresh.call())
	refresh.call()
	var h := UiTheme.hbox(14)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)
	ok.pressed.connect(func():
		close_dialog()
		view.ui_answer(chosen.duplicate()))
	h.add_child(ok)
	if cancellable:
		var c := UiTheme.button("取消", 20, 160, 50)
		c.pressed.connect(func():
			close_dialog()
			view.ui_answer(null))
		h.add_child(c)


## 吹牛：挑一張牌來宣稱。ids 依派系分組，按類型排列
func show_claim(prompt: String, ids: Array, real: String) -> void:
	var v := _dialog(prompt, 1040)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1000, 440)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var list := UiTheme.vbox(8)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var pick := [""]
	var ok := UiTheme.button("選一張牌", 20, 340, 50)
	ok.disabled = true
	var views := []
	var groups := {}
	for cid in ids:
		var key := "其實就是這張（說實話）" if cid == real else CardDB.faction_name(str(CardDB.card(cid).get("faction", "")))
		if not groups.has(key):
			groups[key] = []
		groups[key].append(cid)
	for key in groups:
		list.add_child(UiTheme.label(str(key), 17, UiTheme.HEAD, 700, true))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 8)
		flow.add_theme_constant_override("v_separation", 8)
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.add_child(flow)
		for cid in groups[key]:
			var cv = CardView.new()
			cv.setup(str(cid), 0.68)
			flow.add_child(cv)
			views.append(cv)
			cv.pressed.connect(func(n):
				for o in views:
					o.set_highlight(o == n)
				pick[0] = n.card_id
				ok.disabled = false
				ok.text = "宣稱「%s」" % CardDB.card_name(n.card_id))
	var h := UiTheme.hbox(14)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)
	ok.pressed.connect(func():
		close_dialog()
		view.ui_answer(pick[0]))
	h.add_child(ok)
	var c := UiTheme.button("取消", 20, 160, 50)
	c.pressed.connect(func():
		close_dialog()
		view.ui_answer(""))
	h.add_child(c)


## 蓋著的牌留在畫面左側，直到揭曉
var _bluff_card: Control = null

func show_bluff(claim: String, who: String) -> void:
	end_bluff()
	var cv = CardView.new()
	cv.setup(claim, REVEAL_SCALE)
	cv.set_face_down(true)
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_clear_reveals()
	cv.position = _reveal_slot()
	cv.pivot_offset = CardView.BASE * REVEAL_SCALE * 0.5
	cv.modulate.a = 0.0
	reveal_holder.add_child(cv)
	var cap := UiTheme.halo(UiTheme.label("%s宣稱是「%s」" % [who, CardDB.card_name(claim)], 19, UiTheme.HEAD, 700), 8)
	cap.position = Vector2(0, -32)
	cv.add_child(cap)
	cv.create_tween().tween_property(cv, "modulate:a", 1.0, 0.2)
	_bluff_card = cv


## 翻開：真的是什麼、有沒有被抓到
func flip_bluff(real: String, text: String, color: Color, dur: float) -> void:
	if _bluff_card == null or not is_instance_valid(_bluff_card):
		return
	var cv = _bluff_card
	_bluff_card = null
	var tw: Tween = cv.create_tween()
	tw.tween_property(cv, "scale:x", 0.02, 0.14)
	tw.tween_callback(func():
		for c in cv.get_children():
			c.queue_free()
		cv.setup(real, REVEAL_SCALE)
		var cap := UiTheme.halo(UiTheme.label(text, 24, UiTheme.inked(color), 800), 10)
		cap.position = Vector2(0, -38)
		cv.add_child(cap))
	tw.tween_property(cv, "scale:x", 1.0, 0.16)
	tw.tween_interval(dur)
	tw.tween_property(cv, "modulate:a", 0.0, 0.25)
	tw.tween_callback(cv.queue_free)


## 展示牌的位置：左上角；紀錄打開時排在紀錄右邊
func _reveal_slot() -> Vector2:
	return Vector2(24.0 if not log_panel.visible else log_panel.position.x + log_panel.size.x + 18.0, REVEAL_TOP)


## 新的牌要展示時，先收掉還沒消失的舊牌，不然會疊在一起
func _clear_reveals() -> void:
	for c in reveal_holder.get_children():
		if c != _bluff_card and c.get("card_id") != null:
			c.free()


func end_bluff() -> void:
	if _bluff_card != null and is_instance_valid(_bluff_card):
		_bluff_card.queue_free()
	_bluff_card = null


## 按鈕直接寫會做什麼，不寫「是／否」：例如問吹牛時，「是」會被看成「是那張牌」
const YESNO_LABELS := {
	"call_bluff": ["不信，抓吹牛", "相信，放行"],
	"counter": ["使用亂魔", "不使用"],
	"plagiarize": ["使用抄襲", "不使用"],
	"bear_cost": ["替對方承受", "拒絕"],
	"tome_store": ["放到古書後", "不放"],
	"wisdom_discard": ["棄置並抽牌", "不棄置"],
}


static func yesno_labels(req: Dictionary) -> Array:
	return YESNO_LABELS.get(str(req.get("intent", "")), ["是", "否"])


func show_yesno(prompt: String, extra: Dictionary) -> void:
	var v := _dialog(prompt, 620)
	var labels := yesno_labels(extra)
	if str(extra.get("intent", "")) == "call_bluff":
		var tip := UiTheme.label("對方宣稱的牌（不一定是真的）", 18, UiTheme.TEXT, 500, true)
		tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(tip)
	if extra.has("spell") or extra.has("card"):
		var cid := str(extra.get("spell", extra.get("card", "")))
		var cc := CenterContainer.new()
		v.add_child(cc)
		var cv = CardView.new()
		cv.setup(cid, 1.0)
		cc.add_child(cv)
	var h := UiTheme.hbox(16)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)
	var yes := UiTheme.button(str(labels[0]), 22, 200, 54)
	yes.pressed.connect(func():
		close_dialog()
		view.ui_answer(true))
	h.add_child(yes)
	var no := UiTheme.button(str(labels[1]), 22, 200, 54)
	no.pressed.connect(func():
		close_dialog()
		view.ui_answer(false))
	h.add_child(no)


func show_rps(prompt: String) -> void:
	var v := _dialog(prompt, 640)
	var h := UiTheme.hbox(16)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)
	for i in 3:
		var b := UiTheme.button(RPS_LABELS[i], 26, 170, 90)
		var idx := i
		b.pressed.connect(func():
			close_dialog()
			view.ui_answer(idx))
		h.add_child(b)


func show_rps_result(text: String) -> void:
	popup_center(text, Color(1, 0.9, 0.6))


func show_piles() -> void:
	var v := _dialog("各玩家的棄牌區與獻祭區", 1000, true, true)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(960, 480)
	v.add_child(scroll)
	var list := UiTheme.vbox(12)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for p in state.get("players", []):
		list.add_child(UiTheme.label("%s（%s）" % [p["name"], CardDB.hero_name(str(p["hero"]))], 20, UiTheme.HEAD, 700))
		for zone in [["棄牌區", p["discard"]], ["獻祭區", p["sacrificed"]]]:
			var names := []
			var counts := {}
			for cid in zone[1]:
				counts[cid] = int(counts.get(cid, 0)) + 1
			for cid in counts:
				names.append("%s×%d" % [CardDB.card_name(cid), counts[cid]] if counts[cid] > 1 else CardDB.card_name(cid))
			var l := UiTheme.label("%s（%d）：%s" % [zone[0], (zone[1] as Array).size(), "、".join(names) if not names.is_empty() else "無"], 16, UiTheme.TEXT, 500)
			l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
			l.custom_minimum_size = Vector2(920, 0)
			list.add_child(l)
		var devs := []
		for d in p.get("devices", []):
			devs.append(CardDB.card_name(str(d["id"])))
		if not devs.is_empty():
			list.add_child(UiTheme.label("裝置：" + "、".join(devs), 16, UiTheme.TEXT_DIM, 500))
	var close := UiTheme.button("關閉", 20, 200, 48)
	close.pressed.connect(close_util)
	var cc := CenterContainer.new()
	cc.add_child(close)
	v.add_child(cc)


# ---------------------------------------------------------------- 紀錄、預覽、橫幅

func _build_log() -> void:
	log_panel = UiTheme.panel()
	log_panel.position = Vector2(14, 60)
	log_panel.custom_minimum_size = Vector2(400, 420)
	log_panel.visible = false
	root.add_child(log_panel)
	log_text = RichTextLabel.new()
	log_text.custom_minimum_size = Vector2(370, 400)
	log_text.scroll_following = true
	log_text.bbcode_enabled = true
	log_text.add_theme_font_size_override("normal_font_size", 15)
	var lv := UiTheme.vbox(6)
	log_panel.add_child(lv)
	lv.add_child(log_text)
	if view.callbacks.has("chat"):
		var chat := LineEdit.new()
		chat.placeholder_text = "聊天：輸入後按 Enter"
		chat.max_length = 200
		chat.add_theme_font_size_override("font_size", 16)
		chat.keep_editing_on_text_submit = true
		chat.text_submitted.connect(func(t):
			view.ui_chat(t)
			chat.clear())
		lv.add_child(chat)


func add_log(text: String, color := UiTheme.TEXT) -> void:
	log_text.append_text("[color=#%s]%s[/color]\n" % [UiTheme.inked(color).to_html(false), text.replace("[", "［").replace("]", "］")])
	if log_text.get_paragraph_count() > 300:
		log_text.remove_paragraph(0)


func popup_chat(who: String, text: String) -> void:
	if log_panel.visible:
		return
	popup_at(Vector2(18, screen_size().y * 0.62), "%s：%s" % [who, text.left(40)], Color(0.7, 0.92, 1.0), 20)


func show_preview(card_id: String, info: Dictionary) -> void:
	hide_preview()
	if card_id == "":
		return
	var cv = CardView.new()
	cv.setup(card_id, 1.15, info)
	if not (info.get("mods", []) as Array).is_empty():
		var tag := UiTheme.panel("ui_slip")
		var lines := []
		for k in info["mods"]:
			lines.append("・" + str(CardDB.MOD_TEXT.get(k, k)))
		tag.add_child(UiTheme.label("\n".join(lines), 15, UiTheme.TEXT, 600))
		tag.position = Vector2(0, CardView.BASE.y * 1.15 + 8)
		cv.add_child(tag)
	if info.has("atk") or info.has("hp"):
		cv.set_stats(int(info.get("atk", 0)), int(info.get("hp", 0)))
	var ss := screen_size()
	cv.position = Vector2(ss.x - 200 * 1.15 - (12 if dialog_layer.get_child_count() > 0 else 194), 70)      # 開著對話框時靠到最右邊，不遮住選項
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(cv)
	preview = cv


func hide_preview() -> void:
	if preview != null and is_instance_valid(preview):
		preview.queue_free()
	preview = null


func turn_banner(text: String, color: Color) -> void:
	banner.text = text
	banner.add_theme_color_override("font_color", UiTheme.inked(color))
	var tw: Tween = banner.create_tween()
	banner.modulate.a = 0.0
	banner.scale = Vector2(0.8, 0.8)
	banner.pivot_offset = banner.size * 0.5
	tw.set_parallel(true)
	tw.tween_property(banner, "modulate:a", 1.0, 0.2)
	tw.tween_property(banner, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.chain().tween_interval(0.8)
	tw.chain().tween_property(banner, "modulate:a", 0.0, 0.35)


func popup_center(text: String, color: Color, size := 40, height := 0.36) -> void:
	var l := UiTheme.title(text, size)
	l.add_theme_color_override("font_color", UiTheme.inked(color))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(1000, 80)
	var ss := screen_size()
	l.position = Vector2(ss.x * 0.5 - 500, ss.y * height)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reveal_holder.add_child(l)
	var tw: Tween = l.create_tween()
	tw.tween_property(l, "position:y", l.position.y - 40, 1.3)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.5).set_delay(0.9)
	tw.tween_callback(l.queue_free)


func popup_at(pos: Vector2, text: String, color: Color, size := 24) -> void:
	var l := UiTheme.halo(UiTheme.label(text, size, UiTheme.inked(color), 800), 8)
	l.position = pos
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reveal_holder.add_child(l)
	var tw: Tween = l.create_tween()
	tw.tween_property(l, "position:y", pos.y - 40, 1.1)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.4).set_delay(0.7)
	tw.tween_callback(l.queue_free)


## 出牌展示：卡牌在畫面左側放大停留
func reveal_card(card_id: String, who: String, dur: float) -> void:
	_clear_reveals()
	var cv = CardView.new()
	cv.setup(card_id, REVEAL_SCALE)
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var target := _reveal_slot()
	var beside := _bluff_card != null and is_instance_valid(_bluff_card)
	if beside:                                       # 還蓋著的牌留在原位，放它旁邊
		target.x += CardView.BASE.x * REVEAL_SCALE + 18.0
	cv.position = target + Vector2(0, 60)
	cv.modulate.a = 0.0
	cv.pivot_offset = CardView.BASE * REVEAL_SCALE * 0.5
	reveal_holder.add_child(cv)
	var cap := UiTheme.halo(UiTheme.label(who, 18, UiTheme.HEAD, 700), 8)
	cap.position = Vector2(0, CardView.BASE.y * REVEAL_SCALE + 4.0 if beside else -30.0)      # 上面那行留給宣稱的文字
	cv.add_child(cap)
	var tw: Tween = cv.create_tween()
	tw.set_parallel(true)
	tw.tween_property(cv, "position", target, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(cv, "modulate:a", 1.0, 0.18)
	tw.chain().tween_interval(dur)
	tw.chain().tween_property(cv, "modulate:a", 0.0, 0.25)
	tw.parallel().tween_property(cv, "scale", Vector2(1.1, 1.1), 0.25)
	tw.chain().tween_callback(cv.queue_free)


## 本局戰績：前兩欄固定，其他欄有人做過才出現；每一欄最高的人標成金色
const RECAP := [["damage", "總傷害"], ["best", "最強一回合"], ["kills", "擊倒"], ["summoned", "召喚"], ["spells", "法術"],
	["healed", "恢復"], ["stolen", "偷牌"], ["plague", "散播瘟疫"], ["bluffs", "吹牛成功"], ["caught", "識破吹牛"]]


func recap_page(rows: Array) -> Control:
	var top := {}
	var ace = null
	for r in rows:
		for c in RECAP:
			top[c[0]] = maxi(int(top.get(c[0], 0)), int(r["stats"].get(c[0], 0)))
		if int(r["stats"].get("best", 0)) > 0 and (ace == null or int(r["stats"]["best"]) > int(ace["stats"]["best"])):
			ace = r
	var cols: Array = RECAP.filter(func(c): return c[0] in ["damage", "best"] or int(top[c[0]]) > 0)
	var page := UiTheme.panel()
	page.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var v := UiTheme.vbox(12)
	page.add_child(v)
	var grid := GridContainer.new()
	grid.columns = cols.size() + 1
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 9)
	v.add_child(grid)
	grid.add_child(UiTheme.label("本局戰績", 20, UiTheme.HEAD, 800))
	for c in cols:
		grid.add_child(_recap_cell(c[1], 17, UiTheme.TEXT_DIM, 600))
	for r in rows:
		var who := UiTheme.label("%s（%s）%s" % [r["name"], r["hero"], "　勝" if r["won"] else ""], 20, UiTheme.HEAD if r["me"] else UiTheme.TEXT, 800 if r["me"] else 600)
		grid.add_child(who)
		for c in cols:
			var n := int(r["stats"].get(c[0], 0))
			var best: bool = n > 0 and n == int(top[c[0]])
			grid.add_child(_recap_cell(str(n), 24 if best else 20, UiTheme.GOLD if best else UiTheme.TEXT, 900 if best else 500))
	if ace != null:
		v.add_child(_recap_cell("最強的一回合：%s 在第 %d 輪打出 %d 點傷害" % [ace["name"], int(ace["stats"]["best_round"]), int(ace["stats"]["best"])], 20, UiTheme.TEXT, 700))
	return page


func _recap_cell(text: String, size: int, color: Color, weight: int) -> Label:
	var l := UiTheme.label(text, size, color, weight)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func show_game_over(title_text: String, subtitle: String, color: Color, buttons: Array, recap := []) -> void:
	close_dialog()
	clear_prompt()
	end_bluff()
	hide_preview()
	set_action_buttons({})
	if overlay != null and is_instance_valid(overlay):
		overlay.queue_free()
	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(overlay)
	var bg := ColorRect.new()
	bg.color = Color(UiTheme.PAPER, 0.62)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var v := UiTheme.vbox(18)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(v)
	var t := UiTheme.title(title_text, 96)
	t.add_theme_color_override("font_color", UiTheme.inked(color))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var s := UiTheme.halo(UiTheme.label(subtitle, 24, UiTheme.TEXT, 600))
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(s)
	if not recap.is_empty():
		v.add_child(recap_page(recap))
	var h := UiTheme.hbox(18)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)
	for b in buttons:
		var btn := UiTheme.button(str(b[0]), 22, 220, 58)
		btn.pressed.connect(b[1])
		h.add_child(btn)
	overlay.modulate.a = 0.0
	t.scale = Vector2(0.6, 0.6)
	t.pivot_offset = Vector2(400, 60)
	var tw: Tween = overlay.create_tween()
	tw.tween_property(overlay, "modulate:a", 1.0, 0.4)
	tw.parallel().tween_property(t, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

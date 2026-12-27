extends Node
## 遊戲主程式：畫面切換、單人對戰與連線對戰的啟動。

const UiTheme := preload("res://scripts/ui/ui_theme.gd")
const Backdrop := preload("res://scripts/ui/menu_backdrop.gd")
const BattleView := preload("res://scripts/battle/battle_view.gd")
const Story := preload("res://scripts/story/story.gd")
const MatchScript := preload("res://scripts/core/match.gd")
const SCREENS := {
	"menu": preload("res://scripts/ui/screens/menu_screen.gd"),
	"solo": preload("res://scripts/ui/screens/solo_screen.gd"),
	"online": preload("res://scripts/ui/screens/online_screen.gd"),
	"decks": preload("res://scripts/ui/screens/decks_screen.gd"),
	"builder": preload("res://scripts/ui/screens/builder_screen.gd"),
	"collection": preload("res://scripts/ui/screens/collection_screen.gd"),
	"shop": preload("res://scripts/ui/screens/shop_screen.gd"),
	"summon": preload("res://scripts/ui/screens/summon_screen.gd"),
	"starter": preload("res://scripts/ui/screens/starter_screen.gd"),
	"settings": preload("res://scripts/ui/screens/settings_screen.gd"),
	"help": preload("res://scripts/ui/screens/help_screen.gd"),
	"story": preload("res://scripts/ui/screens/story_screen.gd"),
	"story_read": preload("res://scripts/ui/screens/story_read_screen.gd"),
}
const OWN_WORLD := ["story_read", "summon", "shop"]          # 自己有 3D 場景、不用穿堂當背景的畫面

var backdrop: Node3D = null
var layer: CanvasLayer
var root: Control
var overlay_root: Control
var screen: Control = null
var screen_name := ""
var view = null                  # 對戰畫面
var match_node = null            # 單人對戰的 Match
var last_local_seats: Array = []
var returning_box: Control = null      # 「正在重新連線」的視窗
var fade: ColorRect


func _ready() -> void:
	get_window().min_size = Vector2i(1100, 640)
	layer = CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.build()
	layer.add_child(root)
	overlay_root = Control.new()
	overlay_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_root.theme = root.theme
	layer.add_child(overlay_root)
	fade = ColorRect.new()
	fade.color = Color(UiTheme.PAPER, 1)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_root.add_child(fade)
	apply_window_mode()
	Net.match_started.connect(_on_net_match_started)
	Net.closed.connect(_on_net_closed)
	Net.return_started.connect(_on_net_return_started)
	Net.joined.connect(_on_net_joined)
	show_screen("starter" if Profile.needs_starter() else "menu")


func apply_window_mode() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if Profile.setting("fullscreen", false) else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != want and (want == DisplayServer.WINDOW_MODE_FULLSCREEN or DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN):
		DisplayServer.window_set_mode(want)


# ---------------------------------------------------------------- 畫面切換

func show_screen(id: String, args := {}) -> void:
	_close_battle()
	if screen != null:
		screen.queue_free()
		screen = null
	if id in OWN_WORLD:
		_drop_backdrop()
	elif backdrop == null:
		backdrop = Backdrop.new()
		add_child(backdrop)
	Sfx.play_music("menu")
	screen_name = id
	screen = SCREENS[id].new()
	screen.main = self
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(screen)
	screen.open(args)
	_fade_in(0.25)


func _drop_backdrop() -> void:
	if backdrop != null:
		backdrop.queue_free()
		backdrop = null


func _fade_in(dur: float) -> void:
	fade.color.a = 1.0 if view != null else 0.6
	fade.create_tween().tween_property(fade, "color:a", 0.0, dur)


func toast(text: String, color := UiTheme.HEAD) -> void:
	var p := UiTheme.panel()
	var l := UiTheme.label(text, 20, color, 700)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_root.add_child(p)
	p.reset_size()
	var ss := overlay_root.get_viewport_rect().size
	p.position = Vector2(ss.x * 0.5 - p.size.x * 0.5, ss.y - 170)
	var tw := p.create_tween()
	p.modulate.a = 0.0
	tw.tween_property(p, "modulate:a", 1.0, 0.15)
	tw.tween_interval(2.2)
	tw.tween_property(p, "modulate:a", 0.0, 0.4)
	tw.tween_callback(p.queue_free)


## 確認視窗
func confirm(text: String, on_yes: Callable, yes_text := "確定") -> void:
	var holder := _modal()
	var v: VBoxContainer = holder.get_meta("box")
	var l := UiTheme.label(text, 22, UiTheme.TEXT, 600)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var h := UiTheme.hbox(16)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)
	var yes := UiTheme.button(yes_text, 20, 170)
	yes.pressed.connect(func():
		holder.queue_free()
		on_yes.call())
	h.add_child(yes)
	var no := UiTheme.button("取消", 20, 170)
	no.pressed.connect(holder.queue_free)
	h.add_child(no)


## 置中彈出面板：回傳外層 Control，內容加到 meta "box"
func _modal(width := 560.0) -> Control:
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay_root.add_child(holder)
	var bg := ColorRect.new()
	bg.color = Color(0.16, 0.12, 0.14, 0.45)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(bg)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(cc)
	var p := UiTheme.panel()
	p.custom_minimum_size = Vector2(width, 0)
	cc.add_child(p)
	var v := UiTheme.vbox(16)
	p.add_child(v)
	holder.set_meta("box", v)
	return holder


func modal(width := 560.0) -> Control:
	return _modal(width)


# ---------------------------------------------------------------- 對戰

func _close_battle() -> void:
	if view != null:
		for s in [Net.events, Net.request, Net.chat_received]:      # 重新連線時新舊畫面會短暫並存，舊的別再收
			for c in s.get_connections():
				if c["callable"].get_object() == view:
					s.disconnect(c["callable"])
		view.queue_free()
		view = null
	if match_node != null:
		match_node.abort()
		match_node.queue_free()
		match_node = null


func _enter_battle() -> void:
	_close_battle()
	if screen != null:
		screen.queue_free()
		screen = null
	screen_name = "battle"
	_drop_backdrop()
	view = BattleView.new()
	add_child(view)


## 單人對戰。seats：Match.start 的座位陣列（第 0 席是本機玩家）
func start_local(seats: Array) -> void:
	last_local_seats = seats
	_enter_battle()
	match_node = MatchScript.new()
	add_child(match_node)
	match_node.events.connect(view.push_events)
	match_node.request.connect(view.push_request)
	match_node.start(seats)
	var m = match_node
	view.setup(match_node.info(), match_node.answer, {
		"concede": func(): m.concede(m.local_seat),
		"leave": func(): show_screen("menu"),
		"rematch": func(): start_local(last_local_seats),
		"record": Profile.record_game,
	})
	_fade_in(0.6)


## 故事裡的對戰：開場與規則由 data/story.json 決定，不給金幣也不計戰績
func start_story(id: String) -> void:
	_enter_battle()
	match_node = MatchScript.new()
	add_child(match_node)
	match_node.events.connect(view.push_events)
	match_node.request.connect(view.push_request)
	match_node.start(Story.seats(CardDB, id, int(Profile.setting("ai_level", 1))), -1, Story.scenario(CardDB, id))
	var m = match_node
	var b := Story.battle(CardDB, id)
	var w := Story.where(CardDB, id)
	view.setup(match_node.info(), match_node.answer, {
		"concede": func(): m.concede(m.local_seat),
		"leave": func(): show_screen("story"),
		"leave_text": "返回章節",
		"story": {
			"chapter": "%s　%s" % [Story.chapters(CardDB)[w[0]]["no"], b["title"]],
			"goal": str(b["goal_text"]),
			"beats": Story.beat_count(CardDB, id),
			"page": func(i: int): return Story.beat_page(CardDB, id, i),
			"won": func(): Profile.story_win(id),
			"retry": func(): start_story(id),
			"next": func(): show_screen("story_read", {"chapter": w[0], "page": w[1] + 1 + Story.beat_count(CardDB, id)}),
		},
	})
	_fade_in(0.6)


func _on_net_match_started(info: Dictionary) -> void:
	_hide_returning()
	_enter_battle()
	Net.events.connect(view.push_events)
	Net.request.connect(view.push_request)
	Net.chat_received.connect(view.on_chat)
	view.setup(info, Net.answer, {
		"concede": Net.concede,
		"leave": _leave_online,
		"record": Profile.record_game,
		"chat": Net.send_chat,
		"leave_text": "返回房間",
		"leave_warning": "你是主機，離開會結束所有人的對戰，確定嗎？" if Net.is_host() else "確定要離開嗎？你的英雄會先由電腦代打，對戰結束前都可以從主選單回來。",
	})
	_fade_in(0.6)


func _leave_online() -> void:
	if view != null and view.finished and Net.active():
		Net.back_to_lobby()
		show_screen("online")
	else:
		Net.leave()
		show_screen("menu")


func _on_net_closed(reason: String) -> void:
	_hide_returning()
	toast(reason, UiTheme.DANGER)
	if view != null:
		if view.is_over():
			return                       # 看完結算再離開
		show_screen("menu")
	elif screen_name == "online" and screen != null:
		screen.open({"error": reason})
	elif screen_name == "menu":
		show_screen("menu")              # 「回到對戰」那一格可能要收起來


# ---------------------------------------------------------------- 重新連線

## 玩家按「回到對戰」
func return_to_match() -> void:
	Net.return_to_match(Profile.player_name(), Profile.selected_deck())


## 對戰中斷線，或玩家按了「回到對戰」：蓋上視窗，成功後會換成新的對戰畫面
func _on_net_return_started() -> void:
	_hide_returning()
	returning_box = _modal(600)
	var v: VBoxContainer = returning_box.get_meta("box")
	var dropped := view != null
	var head := UiTheme.label("連線中斷了" if dropped else "回到對戰", 28, UiTheme.HEAD, 800, true)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var l := UiTheme.label("正在重新連上%s的房間…\n這段時間由電腦先幫你打。" % str(Net.ticket["host"]), 21, UiTheme.TEXT, 600)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var b := UiTheme.button("先回主選單" if dropped else "取消", 20, 170)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func():
		_hide_returning()
		Net.leave()
		show_screen("menu"))
	v.add_child(b)


func _hide_returning() -> void:
	if returning_box != null:
		returning_box.queue_free()
		returning_box = null


## 想回到對戰，但那場已經打完，主機讓我們進了房間
func _on_net_joined() -> void:
	if returning_box == null:
		return
	_hide_returning()
	show_screen("online")
	toast("那場對戰已經結束了，你回到了房間")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_F11:
		Profile.set_setting("fullscreen", not Profile.setting("fullscreen", false))
		apply_window_mode()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and screen != null and screen.has_method("go_back"):
		screen.go_back()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		Net.leave()

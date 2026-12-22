extends Node
## 遊戲主程式：畫面切換、單人對戰與連線對戰的啟動。

const UiTheme := preload("res://scripts/ui/ui_theme.gd")
const Backdrop := preload("res://scripts/ui/menu_backdrop.gd")
const BattleView := preload("res://scripts/battle/battle_view.gd")
const MatchScript := preload("res://scripts/core/match.gd")
const SCREENS := {
	"menu": preload("res://scripts/ui/screens/menu_screen.gd"),
	"solo": preload("res://scripts/ui/screens/solo_screen.gd"),
	"online": preload("res://scripts/ui/screens/online_screen.gd"),
	"decks": preload("res://scripts/ui/screens/decks_screen.gd"),
	"builder": preload("res://scripts/ui/screens/builder_screen.gd"),
	"collection": preload("res://scripts/ui/screens/collection_screen.gd"),
	"shop": preload("res://scripts/ui/screens/shop_screen.gd"),
	"settings": preload("res://scripts/ui/screens/settings_screen.gd"),
	"help": preload("res://scripts/ui/screens/help_screen.gd"),
}

var backdrop: Node3D = null
var layer: CanvasLayer
var root: Control
var overlay_root: Control
var screen: Control = null
var screen_name := ""
var view = null                  # 對戰畫面
var match_node = null            # 單人對戰的 Match
var last_local_seats: Array = []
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
	fade.color = Color(0, 0, 0, 1)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_root.add_child(fade)
	apply_window_mode()
	Net.match_started.connect(_on_net_match_started)
	Net.closed.connect(_on_net_closed)
	show_screen("menu")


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
	if backdrop == null:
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


func _fade_in(dur: float) -> void:
	fade.color.a = 1.0 if view != null else 0.6
	fade.create_tween().tween_property(fade, "color:a", 0.0, dur)


func toast(text: String, color := UiTheme.GOLD_BRIGHT) -> void:
	var p := UiTheme.panel(Color(0.08, 0.06, 0.15, 0.96), color, 12)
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
	bg.color = Color(0, 0, 0, 0.6)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(bg)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(cc)
	var p := UiTheme.panel(Color(0.09, 0.065, 0.16, 0.98), UiTheme.GOLD, 16)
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
	if backdrop != null:
		backdrop.queue_free()
		backdrop = null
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


func _on_net_match_started(info: Dictionary) -> void:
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
		"leave_warning": "你是主機，離開會結束所有人的對戰，確定嗎？" if Net.is_host() else "確定要離開嗎？你的英雄會由電腦接手。",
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
	toast(reason, UiTheme.DANGER)
	if view != null:
		if view.finished:
			return                       # 看完結算再離開
		show_screen("menu")
	elif screen_name == "online" and screen != null:
		screen.open({"error": reason})


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_F11:
		Profile.set_setting("fullscreen", not Profile.setting("fullscreen", false))
		apply_window_mode()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and screen != null and screen.has_method("go_back"):
		screen.go_back()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		Net.leave()

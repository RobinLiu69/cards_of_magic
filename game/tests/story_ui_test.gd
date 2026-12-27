extends Node
## 故事模式的操作測試：從主選單用滑鼠一路點進章節、翻頁、打對戰、回到故事。
## 參數：--chapter=0 --from=0 --to=99 --battle=play|skip --auto=1（對戰交給自動作答）--shots=資料夾 --snap=p02,battle --wait=秒（每頁停多久）--lite=1

const Main := preload("res://scenes/main.tscn")

var o := {"chapter": "0", "from": "0", "to": "999", "battle": "play", "shots": "", "snap": "", "wait": "0.4", "speed": "4"}
var main
var fails := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			o[a.substr(2, a.find("=") - 2)] = a.substr(a.find("=") + 1)
	Profile.save_path = "user://story_ui_test.json"
	Profile.data = Profile.default_data()
	Profile.choose_starter("arcane")
	Profile.data["settings"]["anim_speed"] = float(o["speed"])
	main = Main.instantiate()
	add_child(main)
	await _wait(0.6)
	await _snap("menu")
	await _press("故事模式")
	await _wait(0.6)
	_expect(main.screen_name == "story", "進入章節畫面")
	await _snap("chapters")
	var ch := int(o["chapter"])
	if int(o["from"]) > 0:
		main.show_screen("story_read", {"chapter": ch, "page": int(o["from"])})
	else:
		var starts := _buttons("從頭閱讀")
		_expect(starts.size() == 3, "三章都能從頭閱讀")
		await _click(starts[ch])
	await _wait(0.5)
	var seen := []
	var guard := 0
	while main.screen_name == "story_read" and guard < 90:
		guard += 1
		var s = main.screen
		if s.page >= s.pages.size() or s.page > int(o["to"]):
			break
		var p: Dictionary = s.pages[s.page]
		if p.has("battle"):
			await _wait(float(o["wait"]))
			await _snap("card_" + str(p["battle"]))
			if o["battle"] == "skip":
				await _press("只看故事")
			else:
				await _battle(str(p["battle"]))
			continue
		seen.append(str(p["shot"]))
		_expect(s.panel.visible, "%s 有文字框" % p["shot"])
		await _wait(float(o["wait"]))
		if str(p["shot"]) in (o["snap"] as String).split(","):
			s.panel._shown = 9999.0
			s.panel.text_box.visible_characters = -1
			await _snap(str(p["shot"]))
		var before: int = s.page
		await _mouse(Vector2(800, 300))                  # 第一下補完整段、第二下翻頁
		if s.page == before:
			_expect(not s.panel.typing(), "%s 點一下補完整段" % p["shot"])
			await _mouse(Vector2(800, 300))
		_expect(s.page == before + 1, "%s 翻到下一頁" % p["shot"])
	print("PAGES %d %s" % [seen.size(), ",".join(seen)])
	if main.screen_name == "story_read" and main.screen.page >= main.screen.pages.size():
		await _wait(0.6)
		await _snap("end_%d" % (ch + 1))
		_expect(Profile.story_done(["ch1", "ch2", "ch3"][ch]), "記住已讀完")
		await _press("返回章節")
		await _wait(0.4)
		_expect(main.screen_name == "story", "回到章節畫面")
		await _snap("chapters_after")
	print("STORY UI fails=%d won=%s" % [fails, str(Profile.data["story"])])
	get_tree().quit(1 if fails > 0 else 0)


func _battle(id: String) -> void:
	var page: int = main.screen.page
	await _press("開始對戰")
	await _wait(0.5)
	_expect(main.view != null, "%s 進入對戰" % id)
	if main.view == null:
		return
	if o.has("lite"):
		main.view.arena.visible = false
	var t0 := Time.get_ticks_msec()
	var snapped := false
	var beats := 0
	while main.view != null and Time.get_ticks_msec() - t0 < 60000:
		var v = main.view
		if not snapped and not v.pending_req.is_empty():
			await _wait(0.5)
			await _snap("battle_" + id)
			snapped = true
		var panel = v.hud.util_layer.get_children().filter(func(c): return c.has_method("show_text"))
		if not panel.is_empty():
			beats += 1
			await _wait(0.5)
			await _snap("beat_%s_%d" % [id, beats])
			await _mouse(Vector2(800, 300))
			await _mouse(Vector2(800, 300))
			await _wait(0.1)
			continue
		var over := _buttons("繼續故事")
		if not over.is_empty():
			await _wait(1.0)
			await _snap("over_" + id)
			await _click(_buttons("繼續故事")[0])
			break
		if not v.pending_req.is_empty():
			v._answer(v._auto_answer(v.pending_req))
		await get_tree().process_frame
	await _wait(0.6)
	_expect(main.screen_name == "story_read" and main.screen.page == page + 1 + beats, "%s 之後接著讀（過場 %d 段）" % [id, beats])


func _expect(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL ", what)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _buttons(text: String) -> Array:
	return find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree() and not b.is_queued_for_deletion() and (b.text == text or str(b.get_meta("title", "")) == text))


func _press(text: String) -> void:
	var list := _buttons(text)
	_expect(not list.is_empty(), "找得到按鈕「%s」" % text)
	if not list.is_empty():
		await _click(list[0])


func _click(b: Control) -> void:
	await _mouse(b.get_global_rect().get_center())


func _mouse(pos: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = get_viewport().get_screen_transform() * pos
		e.global_position = e.position
		Input.parse_input_event(e)
		await get_tree().process_frame
	await get_tree().process_frame


func _snap(id: String) -> void:
	if o["shots"] == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [o["shots"], id])

extends Node
## 真人操作測試：用滑鼠事件從選入門牌組開始，經過主選單，一路點到對戰結束、返回。
## --hero=英雄（選他派系的入門牌組）或 --deck=第幾個派系
## --concede=N：第 N 題時打開選單按「投降」；--concede_wait=1 改成等到別人的回合才按
## 需要有畫面（例如 xvfb-run）：godot --path game tests/click_test.tscn -- --opponents=1（--opponents=3 --ffa=1 是四人混戰） --speed=3 --max=300 --shots=資料夾 [--lite=1]

const Main := preload("res://scenes/main.tscn")
const DeckRules := preload("res://scripts/core/deck_rules.gd")

var opts := {}
var main
var elapsed := 0.0
var clicks := 0
var missed := {}
var kinds := {}
var handled := -1
var answered := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			opts[a.substr(2, a.find("=") - 2)] = a.substr(a.find("=") + 1)
	Profile.save_path = "user://click_test.json"               # 不碰玩家自己的存檔
	Profile.data = Profile.default_data()
	var faction: String = CardDB.faction_ids[int(opts.get("deck", "0"))]
	if opts.has("hero"):
		faction = CardDB.heroes[opts["hero"]]["faction"]
	Profile.data["settings"]["anim_speed"] = float(opts.get("speed", "3"))
	main = Main.instantiate()
	add_child(main)
	if opts.has("lite") and main.backdrop != null:
		main.backdrop.visible = false
	await _wait(1.0)
	await _press(CardDB.faction_name(faction))                 # 新的存檔：先選一副入門牌組
	await _press("就選" + CardDB.faction_name(faction))
	await _press("確定")
	await _wait(0.6)
	if main.screen_name != "menu" or Profile.decks().size() != 1 or DeckRules.faction_of(CardDB, Profile.selected_deck()) != faction:
		print("FAIL 選入門牌組：", main.screen_name, Profile.decks())
	if opts.has("hero") and str(Profile.selected_deck()["hero"]) != opts["hero"]:      # 不是入門英雄：當作已經抽到了
		Profile.data["heroes"].append(opts["hero"])
		Profile.data["decks"][0]["hero"] = opts["hero"]
	await _press("單人對戰")
	await _wait(0.5)
	await _press("四人混戰" if opts.has("ffa") else ["1 對 1", "三人混戰", "2 對 2"][int(opts.get("opponents", "1")) - 1])
	await _press("開始對戰")
	await _wait(1.0)
	if main.view == null:
		print("FAIL 沒有進入對戰")
		get_tree().quit(1)
		return
	if opts.has("lite"):                                       # 只測操作：不畫場地，軟體繪圖也跑得快
		get_tree().root.scaling_3d_scale = 0.25
		main.view.arena.sun.shadow_enabled = false
		main.view.arena.visible = false
	await _play()
	await _wait(2.0)
	print("CLICKS %d kinds=%s missed=%s gold=%d stats=%s" % [clicks, str(kinds), str(missed), int(Profile.data["gold"]), str(Profile.data["stats"])])
	await _wait(2.0)
	await _shot("end")
	if main.view.finished:
		await _press("返回主選單")
		await _wait(0.8)
		print("SCREEN after leave: ", main.screen_name)
	print("CLICK TEST DONE")
	get_tree().quit(0)


func _process(delta: float) -> void:
	elapsed += delta
	var every := float(opts.get("tick", "30"))
	if int(elapsed / every) != int((elapsed - delta) / every):
		print("%d 秒（實際 %.0f 秒），點擊 %d 次，%s" % [int(elapsed), Time.get_ticks_msec() / 1000.0, clicks, "" if main == null or main.view == null else main.view.hud.turn_label.text])


func _play() -> void:
	var shot_i := 0
	while main.view != null and not main.view.finished and elapsed < float(opts.get("max", "300")):
		var v = main.view
		if v.pending_req.is_empty() or int(v.pending_req["id"]) == handled:
			await get_tree().process_frame
			continue
		var req: Dictionary = v.pending_req
		var id := int(req["id"])
		var kind := str(req["kind"])
		answered += 1
		if opts.has("concede") and answered >= int(opts["concede"]) and kind == "action":
			await _concede(v)
			return
		var ans = v._auto_answer(req)
		var tag := kind if kind != "action" else "action:" + str(ans["type"])
		kinds[tag] = int(kinds.get(tag, 0)) + 1
		await _wait(0.25)
		if int(kinds[tag]) == 1 or (kind != "action" and int(kinds[tag]) <= 2):
			await _shot("%02d_%s" % [shot_i, tag.replace(":", "_")])
			shot_i += 1
		var ok := false
		for attempt in 3:
			if v.pending_req.is_empty() or int(v.pending_req["id"]) != id:
				ok = true
				break
			await _do(v, req, ans)
			await _wait(0.12)
			ok = v.finished or v.pending_req.is_empty() or int(v.pending_req["id"]) != id
			if ok:
				break
			v.ui_cancel() if v.mode == "attack_select" else null
		if not ok:
			missed[tag] = int(missed.get(tag, 0)) + 1
			await _shot("miss_%d_%s" % [id, tag.replace(":", "_")])
			print("MISS ", tag, " ans=", ans)
			for key in (["attacker", "target"] if tag == "action:attack" else []):
				await _explain(v, int(ans[key]))
			if kind == "unit":
				await _explain(v, int(ans))
			v._answer(ans)
		handled = id


## 從選單投降，量多久看到結果
func _concede(v) -> void:
	if opts.has("concede_wait"):                               # 結束自己的回合，趁別人在動的時候投降
		await _press("結束回合")
		while not v.pending_req.is_empty() or v.queue.size() < 6:
			await get_tree().process_frame
	await _press("選單")
	await _shot("menu")
	var from := elapsed
	var seat: int = v.local_seat
	await _press("投降")
	while v.hud.overlay == null and elapsed - from < 20.0:
		await get_tree().process_frame
	print("CONCEDE 遊戲時間 %.2f 秒後看到結果 finished=%s time_scale=%.1f %s" % [elapsed - from, v.finished, Engine.time_scale,
		"沒有畫面" if v.hud.overlay == null else str(v.hud.overlay.find_children("*", "Label", true, false).map(func(l): return l.text))])
	print("LOG ", v.hud.log_text.get_parsed_text().right(160).replace("\n", "｜"))
	if elapsed - from > 4.0 or v.hud.overlay == null or (v.finished and seat in v.alive_seats()):
		print("FAIL 投降沒有馬上生效")
	if not v.finished:                                          # 還有別人在打：繼續觀戰到結束
		await _press("繼續觀戰")
		while not v.finished and elapsed - from < 600.0:
			await get_tree().process_frame


func _do(v, req: Dictionary, ans) -> void:
	match str(req["kind"]):
		"action":
			match str(ans["type"]):
				"play":
					for cv in v.hud.hand_views + v.hud.stolen_views:
						if cv.uid == int(ans["uid"]):
							var r: Rect2 = cv.get_global_rect()
							await _click(Vector2(r.position.x + 14, minf(r.position.y + 40, get_viewport().get_visible_rect().size.y - 12)))
				"attack":
					await _click_unit(v, int(ans["attacker"]))
					await _wait(0.1)
					await _click_unit(v, int(ans["target"]))
				"device":
					await _click_unit(v, int(ans["uid"]))
				"ability":
					var boss = v.units.get(int(ans["uid"]))
					if boss != null and boss.card_id == "centurion":
						await _press("百夫長：指揮")
					else:
						await _click_unit(v, int(ans["uid"]))
				"hero_power":
					await _press(v.hud.power_btn.text)
				"end_turn":
					await _press("結束回合")
		"unit":
			await _click_unit(v, int(ans))
		"player":
			await _click_unit(v, v.hero_uid(int(ans)))
		"distribute":
			for u in ans:
				await _click_unit(v, int(u))
		"option":
			await _press(str(req["options"][int(ans)]))
		"number":
			await _press("確定")
		"claim":
			var cc = _find_card(v.hud.root, -1, str(ans))
			if cc != null:
				(cc.get_parent().get_parent().get_parent() as ScrollContainer).ensure_control_visible(cc)
				await get_tree().process_frame
				await get_tree().process_frame
				await _click(cc.get_global_rect().get_center())
			await _press("宣稱")
		"yesno":
			await _press(str(v.hud.yesno_labels(req)[0 if ans else 1]))
		"rps":
			await _press(str(v.hud.RPS_LABELS[int(ans)]))
		"cards":
			for u in ans:
				var cv = _find_card(v.hud.root, int(u))
				if cv != null:
					await _click(cv.get_global_rect().get_center())
			await _press("確定")


## 說明某個單位為什麼點不到：畫面位置、射線打到誰、哪個介面擋住
func _explain(v, uid: int) -> void:
	var n = v.units.get(uid, v.devices.get(uid))
	if n == null:
		print("   uid %d 不在場上" % uid)
		return
	var pos: Vector2 = v.camera.unproject_position(n.center_position())
	var o = v.pick_unit(pos)
	var who := "無" if o == null else str(o.card_id)
	await _click(pos)
	print("   %s 位置=%s 指到=%s 介面=%s mode=%s" % [n.card_id, str(pos), who, str(get_viewport().gui_get_hovered_control()), v.mode])


func _find_card(n: Node, uid: int, card_id := ""):
	for c in n.get_children():
		if c.get("card_id") != null and (c.get("uid") == uid if card_id == "" else str(c.get("card_id")) == card_id and c.get_parent() is HFlowContainer) and c is Control and not (c in main.view.hud.hand_views + main.view.hud.stolen_views):
			return c
		var r = _find_card(c, uid, card_id)
		if r != null:
			return r
	return null


func _click_unit(v, uid: int) -> void:
	var n = v.units.get(uid, v.devices.get(uid))
	if n == null:
		return
	await _click(v.camera.unproject_position(n.center_position()))


## 點擊畫面上文字相符、可以按的按鈕
func _press(text: String) -> bool:
	var b := _find_button(get_tree().root, text)
	if b == null:
		print("NO BUTTON ", text)
		return false
	await _click(b.get_global_rect().get_center())
	return true


func _find_button(n: Node, text: String) -> Button:
	var found: Button = null
	for c in n.get_children():
		if c is Button and ((c as Button).text.begins_with(text) or str(c.get_meta("title", "")) == text) and (c as Button).is_visible_in_tree() and not (c as Button).disabled:
			found = c
		var r := _find_button(c, text)
		if r != null:
			found = r
	return found


func _click(pos: Vector2) -> void:
	clicks += 1
	pos = get_tree().root.get_final_transform() * pos          # 視窗比畫布小時也點得準
	var m := InputEventMouseMotion.new()
	m.position = pos
	m.global_position = pos
	Input.parse_input_event(m)
	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().process_frame
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = pos
		e.global_position = pos
		Input.parse_input_event(e)
		await get_tree().process_frame
		await get_tree().physics_frame
	await get_tree().process_frame


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _shot(id: String) -> void:
	if not opts.has("shots") or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [opts["shots"], id])

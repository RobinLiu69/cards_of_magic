extends Node
## 開發用：依序打開每個選單畫面並截圖。
## 參數：--shots=資料夾 --only=menu,solo

const Main := preload("res://scenes/main.tscn")
var shots := ""
var only: Array = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if a.begins_with("--shots="):
			shots = a.substr(8)
		elif a.begins_with("--only="):
			only = Array(a.substr(7).split(","))
	var m = Main.instantiate()
	add_child(m)
	await _wait(1.0)
	var plan := [["menu", {}], ["solo", {}], ["solo4", {}], ["online", {}], ["decks", {}], ["builder", {"index": 0}],
		["collection", {}], ["collection8", {"tab": 8}], ["collection2", {"tab": 2}], ["collection7", {"tab": 7}], ["collection6", {"tab": 6}], ["shop", {}], ["settings", {}], ["help", {}]]
	for p in plan:
		var id: String = p[0]
		if not only.is_empty() and not (id in only):
			continue
		if id == "online":                    # 假裝附近有兩個房間
			for r in [["小明", 24680, 2, 3, false], ["雷恩", 24681, 2, 2, true]]:
				var d = Net.Discovery.new()
				add_child(d)
				d.announce(func(): return {"id": r[0], "name": r[0], "port": r[1], "taken": r[2], "seats": r[3], "playing": r[4], "hash": Net.data_hash()})
		if id == "solo4":
			Profile.data["settings"]["solo_opponents"] = [{"faction": "arcane", "level": 1}, {"faction": "fallen", "level": 1}, {"faction": "", "level": 0}]
		m.show_screen(id.trim_suffix("8").trim_suffix("7").trim_suffix("6").trim_suffix("4").trim_suffix("2"), p[1])
		await _wait(1.2)
		var guard := 0
		while Portraits.enabled and (Portraits.busy or not Portraits.queue.is_empty()) and guard < 400:
			guard += 1
			await get_tree().process_frame
		await _snap(id)
		if id == "shop":
			Profile.data["gold"] = 1000
			m.screen._buy()
			await _wait(3.0)
			await _snap("shop_backs")
			for i in m.screen.card_nodes.size():
				m.screen._flip(i, 0.0)
			await _wait(1.5)
			await _snap("shop_open")
		elif id == "online":
			var edit: LineEdit = m.screen.find_children("*", "LineEdit", true, false).filter(func(e): return e.placeholder_text.begins_with("XXXX"))[0]
			edit.text = "8.8.4.4"                # 用位址加入時多出連接埠與通行碼
			edit.text_changed.emit(edit.text)
			edit.text_submitted.emit(edit.text)
			await _wait(0.4)
			await _snap("online_address")
			m.screen._build_connect()
			var err: String = Net.host(24680, Profile.player_name(), Profile.selected_deck())
			print("HOST ", err)
			Net.set_seat_kind(1, "ai")
			Net.set_seat_kind(2, "open")
			m.screen._build_lobby()
			Net.send_chat("大家好，準備開打")
			await _wait(0.8)
			await _snap("lobby")
			Net.set_seat_kind(2, "ai")
			Net.set_seat_kind(3, "ai")
			await _wait(0.5)
			await _snap("lobby4")
			Net.external_ip = "8.8.4.4"          # 最擠的情況：外網房號加上提醒
			Net.upnp_status = "外網已開放，位址 8.8.4.4（這台路由器不支援期限，遊戲如果當掉，請再開一次外網並正常離開房間，轉發才會收回）"
			Net.lobby_changed.emit()
			await _wait(0.5)
			await _snap("lobby_open")
			Net.leave()
		elif id == "collection":
			m.screen._detail("clay_spirit_king", null)
			await _wait(1.0)
			await _snap("detail")
			m.overlay_root.get_child(m.overlay_root.get_child_count() - 1).queue_free()
		print("SCREEN ", id)
	print("SCREENS DONE")
	get_tree().quit()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _snap(id: String) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [shots, id])

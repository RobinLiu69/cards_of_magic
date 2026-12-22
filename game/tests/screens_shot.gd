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
	var plan := [["menu", {}], ["solo", {}], ["online", {}], ["decks", {}], ["builder", {"index": 0}],
		["collection", {}], ["collection5", {"tab": 5}], ["shop", {}], ["settings", {}], ["help", {}]]
	for p in plan:
		var id: String = p[0]
		if not only.is_empty() and not (id in only):
			continue
		m.show_screen(id.trim_suffix("5"), p[1])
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
			m.screen._build_connect()
			var err: String = Net.host(24999, Profile.player_name(), Profile.selected_deck())
			print("HOST ", err)
			Net.set_seat_kind(1, "ai")
			Net.set_seat_kind(2, "open")
			m.screen._build_lobby()
			Net.send_chat("大家好，準備開打")
			await _wait(0.8)
			await _snap("lobby")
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

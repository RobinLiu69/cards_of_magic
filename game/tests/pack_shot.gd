extends Node
## 開發用：抽卡的演出，逐段截圖。--shots=資料夾 --cards=id,id,… --faction=holy --at=0.8,1.6 --show=0:0.8/2.0,3:1.5 --all=1

const Main := preload("res://scenes/main.tscn")

var o := {"shots": "", "cards": "rabbit,imp,wraith,soul_drain,underworld_king", "faction": "warlock", "at": "0.9,1.7,2.2,2.6,3.0", "show": "", "home": "1"}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			o[a.substr(2, a.find("=") - 2)] = a.substr(a.find("=") + 1)
	Profile.data = Profile.default_data()
	Profile.save_path = "user://pack_shot.json"
	Profile.choose_starter(o["faction"])
	var main = Main.instantiate()
	add_child(main)
	main.show_screen("shop")
	var s = main.screen
	await get_tree().create_timer(1.0).timeout
	if o.has("cams"):                                         # 試鏡頭：--cams=x,y,z,看的高度,視角/…
		for c in o["cams"].split("/"):
			var p: PackedFloat64Array = c.split_floats(",")
			s.stage._move([Vector3(p[0], p[1], p[2]), Vector3(0, p[3], 0), p[4]], 0.0)
			await get_tree().create_timer(0.15).timeout
			await _snap("cam_" + c)
	if o["home"] == "1":
		await _snap("home")
		s.stage.hovered = "arcane"                             # 滑鼠指著一本課本的樣子
		s.stage.look = Vector2(-0.4, -0.7)
		await get_tree().create_timer(0.6).timeout
		await _snap("hover")
		s.stage.hovered = null
	var got := []
	for id in o["cards"].split(","):
		got.append({"id": id, "rarity": CardDB.rarity(id), "new": got.size() % 2 == 0, "dust": 0})
	s.play_pack(got)
	var last := 0.0
	for x in o["at"].split(",", false):
		await get_tree().create_timer(float(x) - last).timeout
		last = float(x)
		await _snap("open_" + x)
	while s.opening:
		await get_tree().process_frame
	await get_tree().create_timer(0.8).timeout
	await _snap("row")
	for part in o["show"].split(",", false):
		var i := int(part.get_slice(":", 0))
		s.flip(i)
		last = 0.0
		for x in part.get_slice(":", 1).split("/", false):
			await get_tree().create_timer(float(x) - last).timeout
			last = float(x)
			await _snap("%s_%s" % [got[i]["id"], x])
		if s.stage.playing:
			await s.stage.arrived
		await get_tree().create_timer(1.0).timeout
		await _snap("%s_end" % got[i]["id"])
		s.advance()
		await get_tree().create_timer(0.8).timeout
	if o["show"] != "":
		s.flip_all()
		await get_tree().create_timer(1.4).timeout
		await _snap("flipped")
	if o.has("collect"):                                      # 翻開、收進收藏
		s.flip_all()
		await get_tree().create_timer(1.8).timeout
		s._to_home()
		await get_tree().create_timer(2.0).timeout
	print("DONE")
	get_tree().quit()


func _snap(id: String) -> void:
	await RenderingServer.frame_post_draw
	if o["shots"] != "":
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [o["shots"], id])
	print("SHOT ", id, " t=", Time.get_ticks_msec())

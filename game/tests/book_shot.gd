extends Node
## 開發用：近看大課本翻頁。配合 --write-movie 逐格輸出。--faction=holy --cam=x,y,z --look=x,y,z --whirl=1 --spread=underworld_king

const Stage := preload("res://scripts/summon/pack_stage.gd")

var o := {"faction": "elemental", "cam": "0,3.0,5.6", "look": "0,1.1,0.2", "whirl": "0", "spread": "", "sec": "2.2"}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			o[a.substr(2, a.find("=") - 2)] = a.substr(a.find("=") + 1)
	Profile.data = Profile.default_data()
	Profile.save_path = "user://book_shot.json"
	Profile.choose_starter(o["faction"])
	var s := Stage.new()
	add_child(s)
	s.choose(o["faction"], true)
	for f in s.tomes:
		s.tomes[f]["root"].visible = false
	var v := func(t: String) -> Vector3:
		var p := t.split_floats(",")
		return Vector3(p[0], p[1], p[2])
	s._move([v.call(o["cam"]), v.call(o["look"]), 40.0], 0.0)
	s._idle = 99.0
	if o["whirl"] == "1":
		s.pages.rate_goal = 8.0
		s.pages.glow(Color("6fd0ff"), 0.75)
	elif o["spread"] == "":
		s.pages.turn_page(1.7)
	if o["spread"] != "":
		s.mood(1.0, "arcane")
		s.pages.glow(Color("6fd0ff"), 0.75)
		s.pages.show_spread(Portraits.get_portrait(o["spread"]), Color("6fd0ff"), 0.75)
		await get_tree().create_timer(0.9).timeout
		s._step_up("epic")
		await get_tree().create_timer(0.5).timeout
		s._step_up("holy")
		await get_tree().create_timer(0.6).timeout
		s.pages.empty_spread(0.8)
	await get_tree().create_timer(float(o["sec"])).timeout
	print("DONE")
	get_tree().quit()

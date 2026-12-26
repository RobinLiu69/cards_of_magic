extends Node3D
## 故事分鏡檢視。參數：--shots=p02,p03 --out=資料夾 --wait=秒 --panel=1（連文字框一起拍）--instant=1
const Stage := preload("res://scripts/story/story_stage.gd")


func _ready() -> void:
	var o := {"shots": "p02", "out": "/tmp", "wait": "1.2", "instant": "0"}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			o[a.substr(2).get_slice("=", 0)] = a.get_slice("=", 1)
	var st := Stage.new()
	add_child(st)
	if o.has("lod"):
		get_viewport().mesh_lod_threshold = float(o["lod"])
	for id in (o["shots"] as String).split(","):
		var w := float(o["wait"])
		if id.contains(":"):
			w = float(id.get_slice(":", 1))
			id = id.get_slice(":", 0)
		var t0 := Time.get_ticks_msec()
		await st.show_shot(id, o["instant"] == "1")
		await get_tree().create_timer(w).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [o["out"], id])
		print("SHOT %s %.1f 秒" % [id, (Time.get_ticks_msec() - t0) / 1000.0])
	get_tree().quit()

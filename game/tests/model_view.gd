extends Node3D
## 模型檢視：把指定模型排成一列拍照。參數：--ids=a,b --out=路徑 --yaw=度數 --cols=4 --pal=arcane
const ModelLib := preload("res://scripts/battle/model_lib.gd")
const Ink := preload("res://scripts/battle/ink.gd")


func _ready() -> void:
	var o := {"ids": "arcane_jackal,rhine_maxwell,gaiton", "out": "/tmp/view.png", "yaw": "25", "cols": "4", "pal": "arcane", "pitch": "12"}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			o[a.substr(2).get_slice("=", 0)] = a.get_slice("=", 1)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("cfc0a0")
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 145, 0)
	sun.light_energy = float(o.get("light", "0.8"))
	sun.shadow_enabled = true
	add_child(sun)
	var ids: PackedStringArray = o["ids"].split(",")
	for id in ids:
		if not ModelLib.has(id.get_slice(":", 0)):
			printerr("ERROR: 沒有模型 ", id)
			get_tree().quit(1)
			return
	var cols := mini(int(o["cols"]), ids.size())
	var rows := ceili(float(ids.size()) / cols)
	var cell := Vector2(1600.0 / cols, 900.0 / rows)
	var cont := GridContainer.new()
	cont.columns = cols
	cont.add_theme_constant_override("h_separation", 0)
	cont.add_theme_constant_override("v_separation", 0)
	add_child(cont)
	for i in ids.size():
		var svc := SubViewportContainer.new()
		svc.custom_minimum_size = cell
		svc.stretch = true
		cont.add_child(svc)
		var vp := SubViewport.new()
		vp.own_world_3d = true
		vp.msaa_3d = Viewport.MSAA_4X
		svc.add_child(vp)
		var w := Node3D.new()
		vp.add_child(w)
		var we2 := WorldEnvironment.new()
		we2.environment = env
		w.add_child(we2)
		var s2 := sun.duplicate()
		w.add_child(s2)
		var pal: String = o["pal"]
		var id := ids[i]
		if id.contains(":"):
			pal = id.get_slice(":", 1)
			id = id.get_slice(":", 0)
		var d := ModelLib.make(id, pal)
		var r: Node3D = d["root"]
		w.add_child(r)
		r.rotation_degrees.y = float(o["yaw"])
		var fl := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(6, 6)
		fl.mesh = pm
		fl.material_override = Ink.plain(Color("a8977a"), 3, 0.0)
		w.add_child(fl)
		var cam := Camera3D.new()
		cam.fov = 30
		w.add_child(cam)
		var h: float = maxf(d["height"], 0.5)
		var wide: float = maxf(h, float(d["extras"].get("wide", h)))
		var dist := wide * 0.5 / tan(deg_to_rad(15.0)) * float(o.get("zoom", "1.14"))
		var cy := h * float(o.get("cy", "0.5"))
		var p := deg_to_rad(float(o["pitch"]))
		cam.position = Vector3(0, cy + sin(p) * dist, -cos(p) * dist)
		cam.look_at(Vector3(0, cy, 0))
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(o["out"])
	get_tree().quit()

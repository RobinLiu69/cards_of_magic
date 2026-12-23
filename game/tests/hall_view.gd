extends Node3D
## 概念檢視：決鬥場＋新模型。參數 --out= --n=2 --terrain=fire,water
const Arena := preload("res://scripts/battle/arena.gd")
const ModelLib := preload("res://scripts/battle/model_lib.gd")
const CreatureAnim := preload("res://scripts/battle/creature_anim.gd")
func _ready() -> void:
	var o := {"out": "/tmp/hall.png", "n": "2", "terrain": "", "cam": "0,8.8,12.4,0,0.2,-0.6,46"}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			o[a.substr(2).get_slice("=", 0)] = a.get_slice("=", 1)
	Arena.TerrainProps.hide_all = o.has("noprops")
	var ar := Arena.new()
	add_child(ar)
	var n := int(o["n"])
	ar.build(n, 0, n)
	var ts: PackedStringArray = str(o["terrain"]).split(",", false)
	for i in ts.size():
		var w := {}
		for k in ts[i].split("+"):
			w[k] = 1.0
		ar.set_terrain(i % n, w)
		for k in w:
			ar.zones[i % n]["current"][k] = 0.95
	ar._push_floor_uniforms()
	var cast := [["rhine_maxwell", 0, -1, 1.12], ["ernest", 1, -1, 1.12], ["arcane_jackal", 0, 2, 1.2], ["arcane_jackal", 0, 1, 1.2], ["plague_rat", 1, 3, 1.2], ["stray_cat", 1, 2, 1.2]]
	for c in cast:
		var z: Dictionary = ar.zone_of(c[1])
		var d := ModelLib.make(c[0], "arcane" if c[1] == 0 else "warlock")
		add_child(d["root"])
		d["root"].position = z["hero_pos"] if c[2] < 0 else z["slots"][c[2]]
		d["root"].scale = Vector3.ONE * c[3]
		var f: Vector3 = z["forward"]
		d["root"].rotation.y = atan2(-f.x, -f.z)
		var an := CreatureAnim.new()
		add_child(an)
		an.setup(d)
	var c: PackedStringArray = o["cam"].split(",")
	var cam := Camera3D.new()
	cam.fov = float(c[6])
	add_child(cam)
	cam.position = Vector3(float(c[0]), float(c[1]), float(c[2]))
	cam.look_at(Vector3(float(c[3]), float(c[4]), float(c[5])))
	ar.ripple(Vector3(3, 0, -4))
	for i in 12:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(o["out"])
	get_tree().quit()

extends Node
## 開發用：角色召喚的舞台，逐段截圖。--shots=資料夾 --hero=ernest --rarity=legendary --at=0.5,1.9,2.6 --group=sata,bell --each=patty,sata

const Stage := preload("res://scripts/summon/summon_stage.gd")

func _ready() -> void:
	var o := {"shots": "", "hero": "ernest", "at": "", "group": "", "slow": "1"}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			o[a.substr(2, a.find("=") - 2)] = a.substr(a.find("=") + 1)
	var s = Stage.new()
	add_child(s)
	s.show_owned(["rhine_maxwell", "bell", "sata"])
	var veil := ColorRect.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(0, 0, 0, 0)
	add_child(veil)
	s.flash.connect(func(c, k):
		veil.color = Color(c, k)
		veil.create_tween().tween_property(veil, "color:a", 0.0, 0.5))
	await get_tree().create_timer(0.6).timeout
	await _snap(o, "home")
	if o["at"] != "":
		var last := 0.0
		s.summon({"id": o["hero"], "rarity": s.HeroPool.rarity(CardDB, o["hero"]), "new": true, "dust": 0})
		for x in o["at"].split(","):
			await get_tree().create_timer(float(x) - last).timeout
			last = float(x)
			await _snap(o, "%s_%s" % [o["hero"], x])
		if s.playing:
			await s.arrived
		await get_tree().create_timer(0.9).timeout
		await _snap(o, o["hero"] + "_end")
	for h in o.get("each", "").split(",", false):              # 只看每位英雄登場的最後一刻
		s.summon({"id": h, "rarity": s.HeroPool.rarity(CardDB, h), "new": true, "dust": 0}, false)
		s.speed = 2.0
		while s.playing:
			await get_tree().process_frame
		s.speed = 1.0
		await get_tree().create_timer(0.35).timeout
		await _snap(o, h)
	if o["group"] != "":
		s.group(Array(o["group"].split(",")).map(func(h): return {"id": h, "rarity": s.HeroPool.rarity(CardDB, h), "new": true, "dust": 0}))
		await get_tree().create_timer(2.2).timeout
		await _snap(o, "group")
	print("DONE")
	get_tree().quit()


func _snap(o: Dictionary, id: String) -> void:
	await RenderingServer.frame_post_draw
	if o["shots"] != "":
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [o["shots"], id])
	print("SHOT ", id, " t=", Time.get_ticks_msec())

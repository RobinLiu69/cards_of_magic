extends Node
## 特效檢視：在真的戰場上播放指定法術，固定時間間隔擷取畫面並拼成一張圖。
## godot --fixed-fps 20 --path game tests/fx_view.tscn -- --out=/tmp/fx.png --fx=fireball,judgment --step=4 --shots=6 [--hud] [--cards=自己的召喚物 --foecards=對手的召喚物]
## --zoom=視角 把鏡頭轉向目標並拉近（例如 14）；--skip=幀 施法後先略過幾幀；--nohit 不接受傷反應；法術名後面加 ! 打英雄
const MatchScript := preload("res://scripts/core/match.gd")
const BattleView := preload("res://scripts/battle/battle_view.gd")
const EngineScript := preload("res://scripts/core/engine.gd")
const SpellFx := preload("res://scripts/battle/spell_fx.gd")
const DeckRules := preload("res://scripts/core/deck_rules.gd")
var o := {"out": "/tmp/fx.png", "fx": "fireball", "step": "4", "shots": "6", "scale": "1.0", "cards": "arcane_jackal,stray_cat,guardian", "me": "arcane", "foe": "elemental"}
var view


func _say(what: String) -> void:
	print("%6.1f 秒  第 %d 幀  %s" % [Time.get_ticks_msec() / 1000.0, Engine.get_process_frames(), what])


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			o[a.substr(2).get_slice("=", 0)] = a.get_slice("=", 1) if a.contains("=") else "1"
	var seats := []
	for i in 2:
		var f: String = o["me"] if i == 0 else o["foe"]
		seats.append({"kind": "local", "name": "玩家", "hero": CardDB.heroes_of(f)[int(o.get("hero", "0")) if i == 0 else 0], "deck": DeckRules.expand(DeckRules.starter(CardDB, f))})
	var m = MatchScript.new()
	add_child(m)
	view = BattleView.new()
	add_child(view)
	m.events.connect(view.push_events)
	m.request.connect(view.push_request)
	m.start(seats, 5)
	var info: Dictionary = m.info()
	info["speed"] = 1.0
	view.setup(info, m.answer, {})
	_say("建好")
	while view.pending_req.is_empty():
		await get_tree().process_frame
	view.vfx.speed = 1.0
	var me: int = view.local_seat
	_say("暖身")
	view.hud.root.visible = o.has("hud")
	var foe: Array = []
	var uid := 9000
	for s in [me, 1 - me]:
		var cs: PackedStringArray = str(o["cards"] if s == me else o.get("foecards", o["cards"])).split(",")
		for k in cs.size():
			uid += 1
			var c: Dictionary = CardDB.card(cs[k])
			var n = view._spawn_unit({"uid": uid, "id": cs[k], "owner": s, "atk": int(c.get("attack", 1)), "hp": int(c.get("health", 1)), "max_hp": int(c.get("health", 1)),
				"taunt": cs[k] in EngineScript.TAUNT, "shield": 2 if k == 1 else 0})
			n.global_position = view.arena.slot_position(s, k, cs.size())
			if s != me:
				foe.append(uid)
	foe.append(view.hero_uid(1 - me))
	for i in 6:
		await get_tree().process_frame
	var step := int(o["step"])
	var shots := int(o["shots"])
	if o.has("zoom"):
		var look: Vector3 = view.unit_center(foe[3] if str(o["fx"]).contains("!") else foe[0])
		view.camera.fov = float(o["zoom"])
		view.camera.look_at(look, Vector3.UP)
		view.cam_base = view.camera.transform
	var rows: Array = []
	for kind in str(o["fx"]).split(","):
		var mine: bool = kind in ["heal", "hope", "manna", "absorb", "flourish", "sanctuary", "moss_totem", "cleanse", "light_wisp"]
		var tg: Array = [foe[0] - 3] if mine else ([foe[3]] if kind.ends_with("!") else [foe[0]])
		if kind in ["arcane_missiles", "water_ball", "bio_spread"]:
			tg = [foe[0], foe[1], foe[2], foe[0]]
		kind = kind.trim_suffix("!")
		var h = view.units[view.hero_uid(me)]
		match kind:
			"summon":
				view._ev_summon({"unit": {"uid": 9900, "id": o.get("card", "arcane_dragon"), "owner": me, "atk": 6, "hp": 6, "max_hp": 6}})
			"death":
				view._ev_death({"uid": foe[0]})
			"attack":
				view._ev_attack({"src": foe[0] - 3 + int(o.get("who", "0")), "dst": tg[0]})
				get_tree().create_timer(0.42).timeout.connect(func(): view._ev_damage({"dst": tg[0], "amount": 6, "hp": 1, "shield": 0}))
			"fall":
				view._ev_eliminated({"seat": 1 - me})
			"sacrifice":
				view._ev_sacrifice({"uid": foe[1], "seat": 1 - me, "id": "stray_cat"})
			"pass":
				view._ev_plague_pass({"from": me, "to": 1 - me, "amount": 3})
			_:
				h.cast(1.0)
				for i in 6:
					await get_tree().process_frame
				_cast({"kind": kind, "seat": me, "src": -1, "targets": tg}, 0 if mine or o.has("nohit") else 2)
		var row: Array = []
		for i in int(o.get("skip", "0")):
			await get_tree().process_frame
		for i in shots:
			for j in step:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			row.append(get_viewport().get_texture().get_image())
		rows.append(row)
		_say(kind)
		for i in 14 if rows.size() < str(o["fx"]).split(",").size() else 0:
			await get_tree().process_frame
	var w: int = rows[0][0].get_width()
	var ht: int = rows[0][0].get_height()
	var sheet := Image.create(w * shots, ht * rows.size(), false, Image.FORMAT_RGB8)
	for r in rows.size():
		for c in shots:
			var im: Image = rows[r][c]
			im.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(im, Rect2i(0, 0, w, ht), Vector2i(c * w, r * ht))
	sheet.save_png(o["out"])
	get_tree().quit()


## 放法術，命中之後接著受傷，跟真的對戰一樣
func _cast(ev: Dictionary, amount: int) -> void:
	await SpellFx.play(view, ev)
	if amount > 0:
		for t in ev["targets"]:
			view._ev_damage({"dst": t, "amount": amount, "hp": 4, "shield": 0})

extends Node3D
## 3D 對戰畫面：建立戰場、依序播放引擎事件（動畫、特效、音效）、處理玩家的操作與決策。
## 不含規則邏輯：本機對戰由 Match 執行引擎，連線對戰由主機執行，這裡只收事件與詢問。

const Arena := preload("res://scripts/battle/arena.gd")
const UnitNode := preload("res://scripts/battle/unit_node.gd")
const VFX := preload("res://scripts/battle/vfx.gd")
const SpellFx := preload("res://scripts/battle/spell_fx.gd")
const Space := preload("res://scripts/battle/space.gd")
const Ink := preload("res://scripts/battle/ink.gd")
const Hud := preload("res://scripts/battle/battle_hud.gd")
const Picker := preload("res://scripts/battle/picker.gd")
const UiTheme := preload("res://scripts/ui/ui_theme.gd")
const StoryPanel := preload("res://scripts/story/story_panel.gd")

const FRIENDLY_INTENTS := ["heal", "buff", "shield", "sanctuary", "grow", "revive", "cleanse", "moss", "taunt", "spirit_cost", "own", "wisp", "hope", "draw_other", "abyss", "bear_ask", "soul_offer", "order"]

var arena
var camera: Camera3D
var hud
var vfx
var local_seat := -1
var players: Array = []
var state := {}
var units := {}            # uid -> UnitNode（英雄與召喚物）
var devices := {}          # uid -> UnitNode（裝置）
var queue: Array = []
var pumping := false
var kick_scheduled := false
var pending_req := {}
var mode := ""
var attack_src := -1
var dist_picks: Array = []
var mouse_pos := Vector2(-1, -1)
var _hover_wait := 0.0
var _reading := false          # 正在看對戰中的過場
var _beat_panel = null
var _conceding := false        # 按了投降：剩下的演出都不等
var _order_wait := 0.0
var sender: Callable
var callbacks := {}
var base_speed := 1.0
var _chain := 0                # 這回合已經演出的動作數
var unit_scale := 1.0
var autoplay := false
var finished := false
var cam_base := Transform3D()
var shake := 0.0
var t := 0.0
var arrow: Line2D
var hovered_uid := -1
var _rng := RandomNumberGenerator.new()


## info = {"you": seat, "players": [{"seat","name","hero","faction"}]}
## send = func(req_id: int, answer)；callbacks: concede / leave / rematch（皆為 Callable，可省略）
func setup(info: Dictionary, send: Callable, cbs := {}) -> void:
	local_seat = int(info.get("you", -1))
	players = info.get("players", [])
	sender = send
	callbacks = cbs
	autoplay = bool(info.get("autoplay", false))
	base_speed = float(Profile.setting("anim_speed", 1.0))
	if info.has("speed"):
		base_speed = float(info["speed"])
	_rng.randomize()
	arena = Arena.new()
	add_child(arena)
	arena.build(players.size(), local_seat, teams_on())
	camera = Camera3D.new()
	add_child(camera)
	var n := players.size()
	if n <= 2:
		unit_scale = 1.35
		camera.fov = 42.0
		camera.position = Vector3(0, 7.6, 12.0)
		camera.look_at(Vector3(0, 0.35, -0.55), Vector3.UP)
	else:
		unit_scale = 1.22
		camera.fov = 46.0
		camera.position = Vector3(0, 14.0, 14.6)
		camera.look_at(Vector3(0, 0, 0.35), Vector3.UP)
	camera.current = true
	cam_base = camera.transform
	vfx = VFX.new(self)
	vfx.speed = base_speed
	vfx.bodies = solids
	vfx.unit_of = func(uid: int): return units.get(uid, devices.get(uid))
	vfx.arena_r = arena.radius - 0.6
	vfx.on_impact = func(pos: Vector3, power: float):
		arena.ripple(pos)
		if power >= 1.1:
			arena.cheer(3 + int(power * 3.0))
	hud = Hud.new()
	add_child(hud)
	hud.setup(self, players, local_seat)
	if callbacks.has("story"):
		hud.show_goal(str(callbacks["story"]["goal"]))
	arrow = Line2D.new()
	arrow.width = 6.0
	arrow.default_color = Color(1.0, 0.35, 0.25, 0.85)
	arrow.begin_cap_mode = Line2D.LINE_CAP_ROUND
	arrow.end_cap_mode = Line2D.LINE_CAP_ROUND
	arrow.visible = false
	hud.root.add_child(arrow)
	hud.root.move_child(arrow, hud.hand_root.get_index())      # 在手牌和視窗下面
	Sfx.play_music("battle")


func seat_color(seat: int) -> Color:
	return Arena.seat_color(seat, teams_on())


func seat_palette(seat: int) -> String:
	return "mate%d" % seat if teams_on() and seat >= 2 else "seat%d" % (seat % 4)


## 有人同隊就是 2 對 2
func teams_on() -> bool:
	var seen := {}
	for p in players:
		seen[int(p.get("team", p["seat"]))] = true
	return seen.size() < players.size()


func team_of(seat: int) -> int:
	for p in players:
		if int(p["seat"]) == seat:
			return int(p.get("team", seat))
	return -1


## 不是自己的隊友
func is_mate(seat: int) -> bool:
	return local_seat >= 0 and seat != local_seat and team_of(seat) == team_of(local_seat)


func player_name(seat: int) -> String:
	for p in players:
		if int(p["seat"]) == seat:
			return str(p["name"])
	return "玩家%d" % (seat + 1)


# ---------------------------------------------------------------- 事件佇列

func push_events(batch: Array) -> void:
	for ev in batch:
		if str(ev.get("t", "")) in ["eliminated", "game_over"] and (not pending_req.is_empty() or queue.any(func(it): return it.has("req"))):
			_clear_request()                               # 等我回答的時候有人投降：這一題作廢，引擎會重新問
			queue = queue.filter(func(it): return it.has("ev"))
		queue.append({"ev": ev})
	_schedule_kick()


func push_request(req: Dictionary) -> void:
	queue.append({"req": req})
	_schedule_kick()


func _schedule_kick() -> void:
	if pumping or kick_scheduled:
		return
	kick_scheduled = true
	_pump.call_deferred()


func _pump() -> void:
	kick_scheduled = false
	if pumping:
		return
	pumping = true
	while not queue.is_empty() and pending_req.is_empty() and is_inside_tree():
		var backlog := queue.size()
		var fast := 1.0
		if backlog > 60:
			fast = 8.0
		elif backlog > 25:
			fast = 3.0
		vfx.speed = base_speed * fast * (1.0 + clampf((_chain - 6) * 0.07, 0.0, 1.6))   # 一回合連鎖越長，演出越快
		var item: Dictionary = queue.pop_front()
		Engine.time_scale = 1.0
		if item.has("req"):
			_show_request(item["req"])
			break
		await _play_event(item["ev"])
	pumping = false
	Engine.time_scale = 1.0


func _play_event(ev: Dictionary) -> void:
	match str(ev.get("t", "")):
		"sync":
			_apply_state(ev["state"])
		"log":
			hud.add_log(str(ev["text"]))
		"turn":
			await _ev_turn(ev)
		"turn_end":
			await vfx.wait(0.1)
		"play":
			await _ev_play(ev)
		"fx":
			_dodge_ahead()
			await SpellFx.play(self, ev)
		"summon":
			await _ev_summon(ev)
		"attack":
			await _ev_attack(ev)
		"damage":
			await _ev_damage(ev)
		"lose_hp":
			await _ev_lose_hp(ev)
		"heal":
			await _ev_heal(ev)
		"shield":
			_ev_shield(ev)
		"buff":
			_ev_buff(ev)
		"blocked":
			_ev_blocked(ev)
		"death":
			await _ev_death(ev)
		"remove":
			if str(ev.get("why", "")) == "offer" and units.has(int(ev["uid"])):      # 犧牲亡魂：魂火流回主人身邊
				vfx.soul_stream(units[int(ev["uid"])].center_position(), cast_point(int(ev["seat"]), -1), "fallen", 7, 0.7)
				Sfx.play("soul", -3.0, 0.8)
			await _ev_vanish(int(ev["uid"]))
		"sacrifice":
			await _ev_sacrifice(ev)
		"to_hand":
			await _ev_to_hand(ev)
		"draw":
			_ev_draw(ev)
		"discard":
			_ev_discard(ev)
		"reveal":
			_ev_reveal(ev)
		"reshuffle":
			_popup_seat(int(ev["seat"]), "洗牌", Color(0.8, 0.85, 1.0))
		"plague":
			_ev_plague(ev)
		"plague_pass":
			await _ev_plague_pass(ev)
		"device_placed":
			await _ev_device_placed(ev)
		"device":
			await _ev_device(ev)
		"device_uses":
			var d = devices.get(int(ev["uid"]))
			if d != null:
				d.update_info({"uses": int(ev["uses"])})
		"device_removed":
			await _ev_device_removed(ev)
		"quest":
			_ev_quest(ev)
		"hero_power":
			_ev_hero_power(ev)
		"countered":
			await _ev_countered(ev)
		"rescued":
			await _ev_rescued(ev)
		"eliminated":
			await _ev_eliminated(ev)
		"game_over":
			await _ev_game_over(ev)
		"story":
			await _ev_story(int(ev["beat"]))
		"rps":
			_ev_rps(ev)
		"direction":
			arena.set_direction(int(ev["dir"]))
			hud.popup_center("瘟疫傳遞方向反轉！", Color(0.6, 1.0, 0.4))
			Sfx.play("wind")
		"sword":
			_popup_seat(int(ev["seat"]), "聖劍強化 %d/%d" % [int(ev["dmg"]), int(ev["shield"])], Color(1.0, 0.9, 0.5))
		"steal":
			await _ev_steal(ev)
		"hide":
			Sfx.play("card_draw", -4.0, 0.8)
			_popup_seat(int(ev["seat"]), "藏了一張牌進盜竊區", STEAL_COLOR)
		"returned":
			hud.add_log("「%s」歸還給 %s" % [CardDB.card_name(str(ev["id"])), player_name(int(ev["to"]))])
		"kept":
			_popup_seat(int(ev["seat"]), "「%s」不歸還" % CardDB.card_name(str(ev["id"])), STEAL_COLOR)
		"refresh":
			var rn = units.get(int(ev["uid"]))
			if rn != null:
				rn.update_info({"charge": true, "sick": false})
				rn.glow_pulse(Ink.PALETTES[rn.palette][2], vfx.speed)
				vfx.floating_text(rn.top_position(), str(ev.get("why", "快攻")), STEAL_COLOR, 50)
		"device_layers":
			var ld = devices.get(int(ev["uid"]))
			if ld != null:
				ld.update_info({"layers": int(ev["layers"])})
				vfx.floating_text(ld.top_position(), "第 %d 層" % int(ev["layers"]), STEAL_COLOR, 44)
		"bluff":
			await _ev_bluff(ev)
		"bluff_called":
			await _ev_bluff_called(ev)
		"bluff_reveal":
			await _ev_bluff_reveal(ev)
		"soul":
			_ev_soul(ev)
		"expose":
			_ev_expose(ev)
		"saved":
			await _ev_saved(ev)
		"dream_down":
			await _ev_dream_down(ev)
		"dream_return":
			await _ev_dream_return(ev)
		"tome":
			_popup_seat(int(ev["seat"]), "「%s」收進古書" % CardDB.card_name(str(ev["card"])), Color(0.7, 0.8, 1.0))


# ---------------------------------------------------------------- 狀態同步

func _apply_state(s: Dictionary) -> void:
	state = s
	arena.plague_total = int(s.get("plague_total", 0))
	arena.set_direction(int(s.get("direction", 1)))
	var seen := {}
	var seen_dev := {}
	var fresh := []
	for p in s.get("players", []):
		var seat: int = p["seat"]
		var huid: int = p["hero_uid"]
		seen[huid] = true
		if not units.has(huid):
			_spawn_hero(p)
		var hnode = units[huid]
		hnode.update_info({"hp": p["hp"], "max_hp": p["max_hp"], "shield": p["shield"], "taunt": p["taunt"],
			"invincible": p["invincible"], "reversal": p["reversal"], "chained": p.get("chained", false),
			"ward": p.get("ward", false), "covert": p.get("covert", false), "silenced": p.get("silenced", false),
			"soul": p.get("soul", 0), "exposed": p.get("exposed", false), "plated": p.get("plated", false), "charmed": p.get("charmed", false)})
		if not hnode.dying:
			hnode.set_down(bool(p.get("down", false)) and bool(p["alive"]), vfx.speed)
		if not p["alive"] and not hnode.dying:
			_fall_hero(hnode)
		var board: Array = p["board"]
		for i in board.size():
			var u: Dictionary = board[i]
			var uid: int = u["uid"]
			seen[uid] = true
			if not units.has(uid):
				fresh.append(uid)
				_spawn_unit(u)
			units[uid].update_info(u)
		var row := _row(seat, board.map(func(u): return units[int(u["uid"])]))
		for i in board.size():
			var n = units[int(board[i]["uid"])]
			if n.uid in fresh:
				n.global_position = row[i]
			elif not n.dying:
				n.move_to(row[i], vfx.speed)
		var devs: Array = p["devices"]
		var z: Dictionary = arena.zone_of(seat)
		for i in devs.size():
			var d: Dictionary = devs[i]
			var duid: int = d["uid"]
			seen_dev[duid] = true
			if not devices.has(duid):
				_spawn_device(d, false)
			var dn = devices[duid]
			dn.update_info(d)
			if not dn.dying and not z.is_empty():
				dn.move_to(_device_slot(z, i), vfx.speed)
		arena.set_terrain(seat, _terrain_weights(p, s))
	for uid in units.keys():
		if not seen.has(uid) and not units[uid].dying:
			_ev_vanish(uid)
	for uid in devices.keys():
		if not seen_dev.has(uid) and not devices[uid].dying:
			var dn = devices[uid]
			devices.erase(uid)
			_vanish_node(dn)
	hud.update_state(s)
	_refresh_highlights()


func _device_slot(z: Dictionary, i: int) -> Vector3:
	var slots: Array = z["device_slots"]
	if i < slots.size():
		return slots[i]
	return (slots[i % slots.size()] as Vector3) + (z["outward"] as Vector3) * 0.9 * float(i / slots.size())


func _terrain_weights(p: Dictionary, s: Dictionary) -> Dictionary:
	var w := {"fire": 0.0, "water": 0.0, "wood": 0.0, "wind": 0.0, "earth": 0.0, "plague": 0.0,
		"holy": 0.0, "dark": 0.0, "arcane": 0.0, "trick": 0.0, "dream": 0.0, "fallen": 0.0, "active": 0.0, "dead": 0.0}
	var arcane_units := 0
	for u in p["board"]:
		var cid := str(u["id"])
		var el := str(CardDB.card(cid).get("element", ""))
		if w.has(el):
			w[el] += 0.5
		if cid == "spirit_amalgam":
			for e in ["fire", "water", "wood", "wind", "earth"]:
				w[e] += 0.22
		elif cid == "clay_spirit_king":
			w["earth"] += 0.6
		if str(CardDB.card(cid).get("faction", "")) == "arcane":
			arcane_units += 1
	for d in p["devices"]:
		var el := str(CardDB.card(str(d["id"])).get("element", ""))
		if w.has(el):
			w[el] += 0.3
	match str(p.get("faction", "")):
		"holy":
			w["holy"] += 0.35 + 0.08 * (p["board"] as Array).size() + 0.02 * int(p["shield"])
		"warlock":
			w["dark"] += 0.25 + 0.07 * (p["sacrificed"] as Array).size()
		"arcane":
			w["arcane"] += 0.3 + 0.12 * arcane_units
		"plague":
			w["plague"] += 0.06
		"trickster":
			w["trick"] += 0.42 + 0.06 * int(p.get("stolen_count", 0)) + 0.06 * (p["board"] as Array).size()
		"dream":
			w["dream"] += 0.40 + 0.07 * (p["board"] as Array).size() + 0.02 * int(p["shield"])
		"fallen":
			w["fallen"] += 0.40 + 0.06 * (p["board"] as Array).size() + 0.015 * int(p.get("soul", 0))
	w["plague"] += 0.17 * int(p["plague"])
	w["active"] = 1.0 if int(s.get("current", -1)) == int(p["seat"]) else 0.0
	w["dead"] = 0.0 if p["alive"] else 1.0
	for k in w:
		w[k] = clampf(w[k], 0.0, 1.0)
	return w


func _spawn_hero(p: Dictionary):
	var seat: int = p["seat"]
	var z: Dictionary = arena.zone_of(seat)
	var node = UnitNode.new()
	add_child(node)
	node.setup({"uid": p["hero_uid"], "id": p["hero"], "owner": seat, "hp": p["hp"], "max_hp": p["max_hp"], "shield": p["shield"]},
		"hero", seat_color(seat), z.get("forward", Vector3.FORWARD))
	node.global_position = z.get("hero_pos", Vector3.ZERO)
	node.scale = Vector3.ONE * unit_scale
	if seat == local_seat:     # 自己的英雄靠左下角：數值移到身側，不被資訊框蓋住
		node.plate_to_corner()
	elif node.facing.z > 0.7:      # 正對面的英雄被自己的前排擋住：數值移到肩膀旁，免得像是前排的數字
		node.plate_to_side()
	units[int(p["hero_uid"])] = node
	return node


func _spawn_unit(u: Dictionary):
	var seat := int(u["owner"])
	var z: Dictionary = arena.zone_of(seat)
	var node = UnitNode.new()
	add_child(node)
	node.setup(u, "summon", seat_color(seat), z.get("forward", Vector3.FORWARD))
	node.scale = Vector3.ONE * unit_scale
	units[int(u["uid"])] = node
	return node


func _spawn_device(d: Dictionary, animate: bool):
	var seat := int(d["owner"])
	var z: Dictionary = arena.zone_of(seat)
	var node = UnitNode.new()
	add_child(node)
	node.setup(d, "device", seat_color(seat), z.get("forward", Vector3.FORWARD))
	node.scale = Vector3.ONE * unit_scale
	var idx := devices.values().filter(func(o): return o.owner_seat == seat).size()
	if not z.is_empty():
		node.global_position = _device_slot(z, idx)
	devices[int(d["uid"])] = node
	if animate:
		node.appear(vfx.speed)
	return node


func _fall_hero(node) -> void:
	node.fall(vfx.speed)


func _vanish_node(node) -> void:
	await node.vanish(vfx.speed)
	if is_instance_valid(node):
		node.queue_free()


# ---------------------------------------------------------------- 查詢（給 SpellFx 用）

func unit_center(uid: int):
	if units.has(uid):
		return units[uid].center_position()
	if devices.has(uid):
		return devices[uid].center_position()
	return null


func unit_ground(uid: int) -> Vector3:
	if units.has(uid):
		return units[uid].global_position
	if devices.has(uid):
		return devices[uid].global_position
	return Vector3.ZERO


## 從 from 打過來時，打在誰的身體表面哪一點
func unit_heart(uid: int) -> Vector3:
	var n = units.get(uid, devices.get(uid))
	return n.heart_position() if n != null else Vector3.ZERO


func unit_surface(uid: int, from: Vector3) -> Vector3:
	var n = units.get(uid, devices.get(uid))
	return n.surface_from(from) if n != null else Vector3.ZERO


func facing_of(uid: int) -> Vector3:
	var n = units.get(uid, devices.get(uid))
	return Vector3(n.facing.x, 0, n.facing.z).normalized() if n != null else Vector3(0, 0, 1)


## 那一家最前面的身體離場地中央多遠
func row_front(seat: int) -> float:
	var z: Dictionary = arena.zone_of(seat)
	var near: float = Vector2(z["slots"][2].x, z["slots"][2].z).length()
	for n in units_of_seat(seat, false):
		near = minf(near, (n.global_position as Vector3).dot(z["outward"]) - float(n.shape["idle"]["front"]) * n.scale.x)
	return near


## 法術離手的位置
func cast_point(seat: int, src_uid: int) -> Vector3:
	if src_uid >= 0 and units.has(src_uid):
		return units[src_uid].cast_position()
	if src_uid >= 0 and devices.has(src_uid):
		return devices[src_uid].cast_position()
	var h = units.get(hero_uid(seat))
	return h.cast_position() if h != null else hero_ground(seat) + Vector3(0, 1.4, 0)


func hero_yaw(seat: int) -> float:
	var f: Vector3 = arena.zone_of(seat).get("forward", Vector3.FORWARD)
	return atan2(-f.x, -f.z)


func unit_center_node(node) -> Vector3:
	return node.center_position()


func unit_ground_node(node) -> Vector3:
	return node.global_position


func caster_position(seat: int, src_uid: int) -> Vector3:
	if src_uid >= 0 and units.has(src_uid):
		return units[src_uid].global_position
	if src_uid >= 0 and devices.has(src_uid):
		return devices[src_uid].global_position
	return hero_ground(seat)


func hero_uid(seat: int) -> int:
	for p in state.get("players", []):
		if int(p["seat"]) == seat:
			return int(p["hero_uid"])
	return -1


func hero_ground(seat: int) -> Vector3:
	var z: Dictionary = arena.zone_of(seat)
	return z.get("hero_pos", Vector3.ZERO)


func zone_center(seat: int) -> Vector3:
	var z: Dictionary = arena.zone_of(seat)
	if z.is_empty():
		return Vector3.ZERO
	return z["slots"][2]


## 場上所有會被撞到的東西（見 space.gd）
func solids() -> Array:
	var out: Array = arena.solids()
	for group in [units, devices]:
		for uid in group:
			if not group[uid].dying:
				out.append(group[uid].solid())
	return out


func seat_of_unit(uid: int) -> int:
	if units.has(uid):
		return units[uid].owner_seat
	if devices.has(uid):
		return devices[uid].owner_seat
	return -1


func units_of_seat(seat: int, include_hero := true) -> Array:
	var out := []
	var keys := units.keys()
	keys.sort()
	for uid in keys:
		var n = units[uid]
		if n.owner_seat == seat and not n.dying and (include_hero or n.kind != "hero"):
			out.append(n)
	return out


func all_unit_nodes() -> Array:
	var out := []
	for uid in units:
		if not units[uid].dying:
			out.append(units[uid])
	return out


func alive_seats() -> Array:
	var out := []
	for p in state.get("players", []):
		if p["alive"]:
			out.append(int(p["seat"]))
	return out


func _row(seat: int, nodes: Array) -> Array:
	return arena.row_positions(seat, nodes.map(func(n): return n.half_width()))


## 重新排好一排；還沒出現的那隻（剛召喚的）直接放到定位
func _relayout_board(seat: int, incoming = null) -> void:
	var nodes := units_of_seat(seat, false)
	var order := []
	for p in state.get("players", []):
		if int(p["seat"]) == seat:
			for u in p["board"]:
				order.append(int(u["uid"]))
	nodes.sort_custom(func(a, b):
		var ia := order.find(a.uid)
		var ib := order.find(b.uid)
		if ia < 0:
			ia = 100 + a.uid
		if ib < 0:
			ib = 100 + b.uid
		return ia < ib)
	var row := _row(seat, nodes)
	for i in nodes.size():
		if nodes[i] == incoming:
			incoming.global_position = row[i]
		else:
			nodes[i].move_to(row[i], vfx.speed)


# ---------------------------------------------------------------- 各事件的演出

func _ev_turn(ev: Dictionary) -> void:
	var seat := int(ev["seat"])
	_chain = 0
	var mine := seat == local_seat
	Sfx.play("turn")
	hud.turn_banner("你的回合" if mine else ("隊友 %s 的回合" if is_mate(seat) else "%s 的回合") % player_name(seat), UiTheme.HEAD if mine else seat_color(seat))
	var h = units.get(hero_uid(seat))
	if h != null:
		vfx.magic_circle(h.global_position, seat_palette(seat), 1.7, 1.0)
	await vfx.wait(0.75 if mine else 0.55)


func _ev_play(ev: Dictionary) -> void:
	_chain += 1
	var c: Dictionary = ev["card"]
	var cid := str(c["id"])
	var seat := int(ev["seat"])
	var ctype := str(CardDB.card(cid).get("type", ""))
	Sfx.play("card_play")
	var who := "%s%s" % [player_name(seat), "（古書）" if ev.get("recast", false) else ""]
	var dur := 0.75 if ctype == "spell" else 0.45
	hud.reveal_card(cid, who, dur / vfx.speed)
	hud.add_log("%s 打出「%s」" % [player_name(seat), CardDB.card_name(cid)], seat_color(seat))
	await vfx.wait(maxf(dur * 0.8 - 0.28, 0.05))
	var h = units.get(hero_uid(seat))
	if h != null and not h.dying:
		h.cast(vfx.speed)
	await vfx.wait(0.28)


func _pal(cid: String) -> String:
	return UnitNode.palette_for(cid)


func _ev_summon(ev: Dictionary) -> void:
	var u: Dictionary = ev["unit"]
	var seat := int(u["owner"])
	var uid := int(u["uid"])
	if units.has(uid):
		units[uid].update_info(u)
		return
	var node = _spawn_unit(u)
	node.visible = false
	_relayout_board(seat, node)
	var pos: Vector3 = node.global_position
	var pal := _pal(str(u["id"]))
	vfx.magic_circle(pos, pal, 1.25, 1.2)
	Sfx.play("summon")
	await vfx.wait(0.3)
	node.visible = true
	node.appear(vfx.speed)
	vfx.burst(pos + Vector3(0, 0.2, 0), pal, 22, 3.0, 0.22, 1.0, Vector3(0, 1.6, 0), 40.0, Vector3.UP, 0.4)
	var big: bool = int(u.get("atk", 0)) >= 5 or node.height > 1.9
	if big:
		vfx.pillar(pos, pal, 0.6, 0.8, 6.0)
		vfx.shake(0.12)
		arena.cheer(8)
	await vfx.wait(0.55)


func _ev_attack(ev: Dictionary) -> void:
	_chain += 1
	var a = units.get(int(ev["src"]))
	var d = units.get(int(ev["dst"]))
	if a == null or d == null:
		return
	Sfx.play("attack")
	var from: Vector3 = a.center_position()
	if a.shoots():
		await a.shoot(d.global_position, solids(), vfx.speed)
		from = await vfx.projectile(a.muzzle(d.center_position()), d.center_position(), _pal(a.card_id), 0.19, 0.35, 0.3)
	else:
		var path: Dictionary = a.plan_strike(d, solids(), arena.radius - 0.8)
		path["stop_for"] = a.hit_stop(int(a.info.get("atk", 1)))
		await a.lunge(path, vfx.speed)
		from = path["to"] + Vector3(0, a.height * 0.5 * a.scale.y, 0)
	if not is_instance_valid(d):
		return
	var hit: Vector3 = d.surface_from(from)
	vfx.burst(hit, "paper", 9, 5.0, 0.14, 0.35, Vector3.ZERO, 180.0, Vector3.UP, 0.1, VFX.STREAK)
	vfx.burst(hit, _pal(a.card_id), 12, 3.6, 0.2, 0.45, Vector3(0, -5, 0))
	arena.ripple(d.global_position)


func _ev_damage(ev: Dictionary) -> void:
	var uid := int(ev["dst"])
	var n = units.get(uid)
	if n == null:
		return
	var amount := int(ev["amount"])
	var absorbed := int(ev.get("absorbed", 0))
	n.update_info({"hp": int(ev.get("hp", n.info.get("hp", 0))), "shield": int(ev.get("shield", 0))})
	n.hit_react(vfx.speed, Color(0.95, 0.16, 0.08), amount)
	var top: Vector3 = n.top_position()
	if amount > 0:
		vfx.floating_text(top, "-%d" % amount, Color(1.0, 0.42, 0.32), 80 if amount >= 5 else 66)
		Sfx.play("hit_heavy" if amount >= 5 else "hit")
		vfx.shake(0.05 + minf(amount, 10) * 0.02)
		if amount >= 5:
			arena.cheer(4 + amount)
	if absorbed > 0:
		vfx.floating_text(top + Vector3(0.6, -0.3, 0), "護盾 -%d" % absorbed, Color(0.62, 0.84, 1.0), 50)
		vfx.bubble(n.center_position(), "arcane", maxf(0.8, n.height * 0.7), 0.5)
	await vfx.wait(0.22)


func _ev_lose_hp(ev: Dictionary) -> void:
	var n = units.get(int(ev["dst"]))
	if n == null:
		return
	var amount := int(ev["amount"])
	n.update_info({"hp": int(ev.get("hp", n.info.get("hp", 0)))})
	if amount <= 0:
		return
	var reason := str(ev.get("reason", ""))
	var col := Color(0.66, 0.92, 0.28) if reason == "plague" else Color(0.80, 0.55, 1.0)
	if reason == "late":                           # 決鬥拖太久：學院的鐘聲
		col = Color(1.0, 0.78, 0.36)
		hud.popup_center("鐘聲響起：損失 %d 點血量" % amount, col, 34, 0.52)      # 排在「誰的回合」下面
		Sfx.play("turn", 0.0, 0.6)
	n.hit_react(vfx.speed, col)
	vfx.floating_text(n.top_position(), "-%d" % amount, col, 66)
	Sfx.play("hit", -4.0, 0.8)
	await vfx.wait(0.15)


func _ev_heal(ev: Dictionary) -> void:
	var n = units.get(int(ev["dst"]))
	if n == null:
		return
	var amount := int(ev["amount"])
	n.update_info({"hp": int(ev.get("hp", n.info.get("hp", 0)))})
	if amount <= 0:
		return
	vfx.floating_text(n.top_position(), "+%d" % amount, Color(0.62, 1.0, 0.50), 66)
	vfx.burst(n.global_position + Vector3(0, 0.3, 0), "wood", 14, 1.6, 0.17, 1.0, Vector3(0, 1.6, 0), 30.0, Vector3.UP, 0.4)
	Sfx.play("heal", -6.0)
	await vfx.wait(0.18)


func _ev_shield(ev: Dictionary) -> void:
	var n = units.get(int(ev["dst"]))
	if n == null:
		return
	var amount := int(ev["amount"])
	n.update_info({"shield": int(ev["total"])})
	if amount <= 0:
		return
	vfx.floating_text(n.top_position(), "護盾 +%d" % amount, Color(0.62, 0.84, 1.0), 56)
	vfx.bubble(n.center_position(), "arcane", maxf(0.9, n.height * 0.72), 0.7)
	Sfx.play("shield", -6.0)


func _ev_buff(ev: Dictionary) -> void:
	var n = units.get(int(ev["uid"]))
	if n == null:
		return
	var a := int(ev.get("atk", 0))
	var h := int(ev.get("hp", 0))
	if a == 0 and h == 0:
		return
	vfx.floating_text(n.top_position(), "%+d/%+d" % [a, h], Color(1.0, 0.85, 0.35), 54)
	vfx.burst(n.center_position(), "holy", 12, 1.8, 0.2, 0.8, Vector3(0, 1.0, 0))


func _ev_blocked(ev: Dictionary) -> void:
	var n = units.get(int(ev["dst"]))
	if n == null:
		return
	vfx.floating_text(n.top_position(), str(ev.get("reason", "免疫")), Color(1.0, 0.95, 0.7), 50)
	if ev.get("reason", "") == DODGED:
		return
	vfx.bubble(n.center_position(), "holy", maxf(0.9, n.height * 0.72), 0.6)
	Sfx.play("shield", -8.0, 1.3)


## 接下來的法術會被閃開：法術飛出去的同時就跳開，不等打到才動
func _dodge_ahead() -> void:
	for item in queue.slice(0, 4):
		var ev: Dictionary = item.get("ev", {})
		if ev.get("t", "") == "blocked" and ev.get("reason", "") == DODGED and units.has(int(ev["dst"])):
			var n = units[int(ev["dst"])]
			var others: Array = solids().filter(func(s): return not (s["who"] is int and s["who"] == n.uid))
			n.dodge(Space.free_spot(n.global_position + Vector3(-2.0, 0, 0.3), n.half_width(), others, arena.radius - 0.8), vfx.speed)
			return


# ---------------------------------------------------------------- 故事

const DODGED := "閃避"

## 對戰中的過場：播一段故事，看完再繼續
func _ev_story(beat: int) -> void:
	if not callbacks.has("story"):
		return
	var st: Dictionary = callbacks["story"]
	await vfx.wait(0.5)
	if not is_inside_tree():
		return
	var p: Dictionary = st["page"].call(beat)
	var panel = StoryPanel.new()
	hud.util_layer.add_child(panel)
	panel.setup(str(st["chapter"]), true)
	panel.show_text(str(p["text"]))
	if autoplay:
		get_tree().create_timer(0.3).timeout.connect(func(): panel.advance.emit())
	_reading = true
	_beat_panel = panel
	await panel.advance
	_reading = false
	panel.queue_free()


## 故事的對戰結束：照劇本收場的直接接著讀，其他的停下來讓玩家選
func _story_over(won: bool, scripted: bool) -> void:
	var st: Dictionary = callbacks["story"]
	if won or scripted:
		st["won"].call()
	if scripted and int(st["beats"]) > 0:
		st["next"].call()
		return
	Sfx.play_music("")
	Sfx.play("victory" if won else "defeat")
	var buttons := [["繼續故事", st["next"]]]
	if not won:
		buttons.push_front(["再試一次", st["retry"]])
	buttons.append([str(callbacks["leave_text"]), func(): ui_leave()])
	hud.show_game_over("勝利！" if won else "敗北", str(st["goal"]) if won else "", UiTheme.HEAD if won else UiTheme.DANGER, buttons)


func _ev_death(ev: Dictionary) -> void:
	var uid := int(ev["uid"])
	var n = units.get(uid)
	if n == null:
		return
	units.erase(uid)
	Sfx.play("death")
	vfx.burst(n.center_position(), _pal(n.card_id), 26, 2.6, 0.26, 1.1, Vector3(0, 0.9, 0), 180.0, Vector3.UP, 0.4)
	vfx.burst(n.center_position(), "ink", 16, 2.0, 0.18, 1.2, Vector3(0, -2.5, 0), 180.0, Vector3.UP, 0.4)
	vfx.stain(n.global_position, "ink", 0.8, 2.6)
	arena.cheer(4)
	await n.die(vfx.speed)
	if is_instance_valid(n):
		n.queue_free()


func _ev_vanish(uid: int) -> void:
	var n = units.get(uid)
	if n == null:
		return
	units.erase(uid)
	vfx.burst(n.center_position(), _pal(n.card_id), 18, 2.2, 0.22, 0.8, Vector3(0, 1.5, 0), 180.0, Vector3.UP, 0.4)
	await n.vanish(vfx.speed)
	if is_instance_valid(n):
		n.queue_free()


func _ev_sacrifice(ev: Dictionary) -> void:
	var uid := int(ev["uid"])
	var seat := int(ev["seat"])
	Sfx.play("sacrifice")
	var n = units.get(uid)
	if n == null:
		n = devices.get(uid)
		if n != null:
			devices.erase(uid)
	else:
		units.erase(uid)
	var pos: Vector3 = n.center_position() if n != null else hero_ground(seat) + Vector3(0, 1.5, 0)
	var gp: Vector3 = n.global_position if n != null else hero_ground(seat)
	vfx.shadow_hand(gp, "warlock", 0.9)
	vfx.spiral(gp, "warlock", 2.5, 0.9, 0.5)
	vfx.burst(pos, "blood", 10, 2.4, 0.18, 0.8, Vector3(0, -6, 0))
	_popup_seat(seat, "獻祭「%s」" % CardDB.card_name(str(ev["id"])), Color(0.8, 0.55, 1.0))
	if n != null:
		await n.vanish(vfx.speed)
		if is_instance_valid(n):
			n.queue_free()
	else:
		await vfx.wait(0.35)


func _ev_to_hand(ev: Dictionary) -> void:
	var uid := int(ev["uid"])
	var n = units.get(uid)
	if n == null:
		return
	units.erase(uid)
	vfx.burst(n.center_position(), "paper", 16, 2.5, 0.22, 0.7, Vector3(0, 2.0, 0))
	var tw: Tween = n.create_tween().set_parallel(true)
	tw.tween_property(n, "global_position", n.global_position + Vector3(0, 3.5, 0), 0.45 / vfx.speed).set_ease(Tween.EASE_IN)
	tw.tween_property(n, "scale", Vector3(0.05, 0.05, 0.05), 0.45 / vfx.speed)
	await tw.finished
	if is_instance_valid(n):
		n.queue_free()


func _ev_draw(ev: Dictionary) -> void:
	var seat := int(ev["seat"])
	var count := int(ev.get("count", 0))
	if count <= 0:
		return
	Sfx.play("card_draw", -4.0)
	if seat != local_seat:
		_popup_seat(seat, "抽 %d 張" % count, Color(0.85, 0.85, 1.0))


func _ev_discard(ev: Dictionary) -> void:
	var seat := int(ev["seat"])
	_popup_seat(seat, "棄置「%s」" % CardDB.card_name(str(ev["id"])), Color(0.9, 0.8, 0.7))


func _ev_reveal(ev: Dictionary) -> void:
	if not ev.has("cards"):
		_popup_seat(int(ev["seat"]), "翻開 %d 張牌" % int(ev.get("count", 0)), Color(0.8, 0.85, 1.0))


func _ev_plague(ev: Dictionary) -> void:
	var seat := int(ev["seat"])
	var delta := int(ev.get("delta", 0))
	if delta == 0:
		return
	var h = units.get(hero_uid(seat))
	if h == null:
		return
	if delta > 0:
		vfx.floating_text(h.top_position() + Vector3(0, 0.4, 0), "瘟疫 +%d" % delta, Color(0.72, 0.95, 0.32), 52)
		vfx.cloud(h.global_position, "plague", 0.9, 1.0)
		Sfx.play("plague", -8.0)
	else:
		vfx.floating_text(h.top_position() + Vector3(0, 0.4, 0), "瘟疫 %d" % delta, Color(0.8, 1.0, 0.8), 44)


func _ev_plague_pass(ev: Dictionary) -> void:
	var from := int(ev["from"])
	var to := int(ev["to"])
	var amount := int(ev["amount"])
	Sfx.play("plague_pass")
	var a := hero_ground(from) + Vector3(0, 1.2, 0)
	vfx.cloud(zone_center(from), "plague", 1.8, 1.0)
	hud.add_log("%s 傳遞了 %d 層瘟疫" % [player_name(from), amount], Color(0.6, 1.0, 0.4))
	if to >= 0:
		var b := hero_ground(to) + Vector3(0, 1.2, 0)
		await vfx.projectile(a, b, "plague", 0.42, 0.8, 2.6)
		vfx.cloud(hero_ground(to), "plague", 1.2, 1.4, true)
	else:
		await vfx.wait(0.4)


func _ev_device_placed(ev: Dictionary) -> void:
	var d: Dictionary = ev["device"]
	var uid := int(d["uid"])
	if devices.has(uid):
		return
	Sfx.play("device")
	var node = _spawn_device(d, true)
	vfx.magic_circle(node.global_position, _pal(str(d["id"])), 0.85, 0.9)
	await vfx.wait(0.35)


func _ev_device(ev: Dictionary) -> void:
	var n = devices.get(int(ev["uid"]))
	Sfx.play("device")
	if n != null:
		n.glow_pulse(Ink.PALETTES[_pal(n.card_id)][2], vfx.speed)
		vfx.burst(n.center_position(), _pal(n.card_id), 14, 2.2, 0.18, 0.6, Vector3(0, 1.0, 0))
	hud.add_log("%s 使用「%s」" % [player_name(int(ev["seat"])), CardDB.card_name(str(ev["id"]))], seat_color(int(ev["seat"])))
	await vfx.wait(0.3)


func _ev_device_removed(ev: Dictionary) -> void:
	var uid := int(ev["uid"])
	var n = devices.get(uid)
	if n == null:
		return
	devices.erase(uid)
	vfx.burst(n.center_position(), "ink", 12, 2.0, 0.18, 0.7)
	await n.vanish(vfx.speed)
	if is_instance_valid(n):
		n.queue_free()


func _ev_quest(ev: Dictionary) -> void:
	var q: Dictionary = ev["quest"]
	var stage := int(ev.get("stage", 0))
	var seat := int(ev["seat"])
	if stage <= 0:
		_popup_seat(seat, "布置任務「%s」" % CardDB.card_name(str(q["id"])), Color(1.0, 0.9, 0.5))
		return
	Sfx.play("quest")
	hud.popup_center("%s：任務「%s」第 %d 階段完成！" % [player_name(seat), CardDB.card_name(str(q["id"])), stage], Color(1.0, 0.88, 0.45), 34)
	var h = units.get(hero_uid(seat))
	if h != null:
		vfx.pillar(h.global_position, "holy", 0.8, 1.0, 9.0)
		arena.cheer(12)


func _ev_hero_power(ev: Dictionary) -> void:
	var seat := int(ev["seat"])
	var hid := str(ev["hero"])
	var h = units.get(hero_uid(seat))
	if h != null:
		var hp := UnitNode.palette_for(hid, "hero")
		h.glow_pulse(Ink.PALETTES[hp][2], vfx.speed)
		vfx.magic_circle(h.global_position, hp, 1.5, 0.9)
	_popup_seat(seat, "靈能轉換" if hid == "fallen_warrior" else "英雄能力：%s" % CardDB.hero_name(hid), Color(1.0, 0.85, 0.45))


func _ev_countered(ev: Dictionary) -> void:
	Sfx.play("counter")
	hud.popup_center("「%s」被亂魔抵銷！" % CardDB.card_name(str(ev["card"])), Color(0.9, 0.5, 1.0), 40)
	var h = units.get(hero_uid(int(ev["seat"])))
	if h != null:
		vfx.explosion(h.cast_position(), "arcane", 0.8)
		vfx.burst(h.cast_position(), "ink", 20, 3.5, 0.2, 0.8)
		h.hit_react(vfx.speed, Color(0.45, 0.2, 0.7))
	await vfx.wait(0.6)


func _ev_rescued(ev: Dictionary) -> void:
	var seat := int(ev["seat"])
	Sfx.play("holy")
	hud.popup_center("%s 被醫者特溫救活了！" % player_name(seat), Color(1.0, 0.95, 0.6), 40)
	vfx.pillar(hero_ground(seat), "holy", 1.0, 1.3, 11.0)
	vfx.wings(hero_ground(seat), "holy", hero_yaw(seat), 1.2, 1.3)
	await vfx.wait(0.8)


func _ev_eliminated(ev: Dictionary) -> void:
	var seat := int(ev["seat"])
	var h = units.get(hero_uid(seat))
	Sfx.play("death", 0.0, 0.7)
	if h != null:
		vfx.explosion(h.surface_from(h.center_position() + h.facing * 3.0), "ink", 1.2)
		arena.cheer(14)
		_fall_hero(h)
	var gave_up := str(ev.get("why", "")) == "concede"
	hud.popup_center(("%s 投降了" if gave_up else "%s 被淘汰了！") % player_name(seat), Color(1.0, 0.5, 0.45), 44)
	await vfx.wait(0.3 if gave_up and seat == local_seat else 0.9)
	if seat == local_seat and not finished:
		var left := {}
		for s in alive_seats():
			if s != seat:
				left[team_of(s)] = true
		if left.size() > 1:
			hud.show_game_over("你投降了" if gave_up else "你被淘汰了", "隊友還在場上，打贏了你也算贏" if left.has(team_of(seat)) else "可以繼續觀看其他玩家對戰", Color(1.0, 0.5, 0.45),
				[["繼續觀戰", func(): hud.overlay.queue_free()], ["離開", func(): ui_leave()]])


func _ev_game_over(ev: Dictionary) -> void:
	if finished:
		return
	finished = true
	var winner := int(ev.get("winner", -1))
	await vfx.wait(0.1 if _conceding else 0.6)
	var winners: Array = ev.get("winners", [winner] if winner >= 0 else []).map(func(x): return int(x))
	var won := local_seat in winners
	if callbacks.has("story"):
		_story_over(won, str(ev.get("reason", "")) == "story")
		return
	var reward := 0
	if local_seat >= 0 and callbacks.has("record") and (callbacks["record"] as Callable).is_valid():
		reward = int(callbacks["record"].call(won))
	Sfx.play_music("")
	Sfx.play("victory" if won else "defeat")
	for w in winners:
		var h = units.get(hero_uid(w))
		if h != null and not h.dying:
			vfx.magic_circle(h.global_position, seat_palette(w), 2.2, 2.4)
			h.anim.play("cheer", 2.2)
			arena.cheer(40)
			for i in 3:
				vfx.burst(h.center_position() + Vector3(randf_range(-1, 1), 1.5, randf_range(-1, 1)), ["holy", seat_palette(w), "paper"][i], 40, 6.0, 0.24, 1.8, Vector3(0, -4, 0), 180.0, Vector3.UP, 0.3, VFX.STAR if i == 0 else VFX.LEAF)
	var title := "勝利！" if won else ("平手" if winner < 0 else "敗北")
	var sub := ""
	if teams_on() and winner >= 0:
		sub = "%s獲勝：%s" % [Arena.TEAM_NAMES[team_of(winner)], "、".join(winners.map(func(w): return player_name(w)))]
	elif winner >= 0 and not won:
		sub = "%s（%s）獲勝" % [player_name(winner), CardDB.hero_name(_hero_of(winner))]
	if str(ev.get("reason", "")) == "cap":
		sub += "（達到回合上限，以血量判定）"
	if reward > 0:
		sub += "\n獲得 %d 金幣" % reward
	var buttons := []
	if callbacks.has("rematch") and (callbacks["rematch"] as Callable).is_valid():
		buttons.append(["再來一局", callbacks["rematch"]])
	buttons.append([str(callbacks.get("leave_text", "返回主選單")), func(): ui_leave()])
	hud.show_game_over(title, sub, UiTheme.HEAD if won else UiTheme.DANGER, buttons, recap_rows(ev, winners))


## 結算畫面的戰績：一人一列，同隊排在一起（主機是舊版時沒有資料，就不顯示）
func recap_rows(ev: Dictionary, winners: Array) -> Array:
	var rows := []
	var stats: Array = ev.get("stats", [])
	for seat in stats.size():
		rows.append({"seat": seat, "team": team_of(seat), "name": player_name(seat), "hero": CardDB.hero_name(_hero_of(seat)),
			"won": seat in winners, "me": seat == local_seat, "stats": stats[seat]})
	rows.sort_custom(func(a, b): return [a["team"], a["seat"]] < [b["team"], b["seat"]])
	return rows


# ---------------------------------------------------------------- 詐術與夢境

const STEAL_COLOR := Color(1.0, 0.62, 0.55)
const SOUL_COLOR := Color(0.62, 1.0, 0.88)


## 一張牌從對方身邊飛到自己手裡；看得到內容的人會知道偷了什麼
func _ev_steal(ev: Dictionary) -> void:
	var seat := int(ev["seat"])
	var from := int(ev["from"])
	var a := hero_ground(from) + Vector3(0, 1.5, 0)
	if str(ev["src"]) != "hand":
		a = zone_center(from).lerp(hero_ground(from), 0.5) + Vector3(0, 0.5, 0)
	var h = units.get(hero_uid(from))
	if h != null and not h.dying:
		h.hit_react(vfx.speed, Color(0.75, 0.15, 0.25))
	Sfx.play("steal")
	await vfx.card_fly(a, cast_point(seat, -1), "trickster", 0.55)
	var known: bool = ev.has("card")
	var text := "偷到「%s」" % CardDB.card_name(str(ev["card"]["id"])) if known else "偷走一張牌"
	_popup_seat(seat, text, STEAL_COLOR)
	if known and (seat == local_seat or from == local_seat):
		hud.reveal_card(str(ev["card"]["id"]), "%s 偷走" % player_name(seat), 0.5 / vfx.speed)
	await vfx.wait(0.25)


func _ev_bluff(ev: Dictionary) -> void:
	var seat := int(ev["seat"])
	Sfx.play("bluff")
	hud.show_bluff(str(ev["claim"]), "" if seat == local_seat else player_name(seat))
	var h = units.get(hero_uid(seat))
	if h != null and not h.dying:
		h.cast(vfx.speed)
		vfx.magic_circle(h.global_position, "trickster", 1.5, 0.9)
	await vfx.wait(0.8)


func _ev_bluff_called(ev: Dictionary) -> void:
	var caught: bool = ev["caught"]
	var by := int(ev["by"])
	var h = units.get(hero_uid(by))
	if h != null and not h.dying:
		h.cast(vfx.speed)
	Sfx.play("counter" if caught else "bluff", 0.0, 1.0 if caught else 0.8)
	hud.flip_bluff(str(ev["real"]), "%s抓到了！其實是「%s」" % [player_name(by), CardDB.card_name(str(ev["real"]))] if caught
		else "%s抓錯了，真的是「%s」" % [player_name(by), CardDB.card_name(str(ev["real"]))], UiTheme.DANGER if caught else UiTheme.GOOD, 1.3 / vfx.speed)
	await vfx.wait(1.4)


func _ev_bluff_reveal(ev: Dictionary) -> void:
	Sfx.play("bluff", 0.0, 1.2)
	hud.flip_bluff(str(ev["real"]), "騙到了！其實是「%s」" % CardDB.card_name(str(ev["real"])), UiTheme.HEAD, 1.0 / vfx.speed)
	await vfx.wait(1.1)


## 靈能增減：魂火飄進或離開英雄的身體
func _ev_soul(ev: Dictionary) -> void:
	var seat := int(ev["seat"])
	var h = units.get(hero_uid(seat))
	if h == null:
		return
	var n := int(ev["delta"])
	h.update_info({"soul": int(ev["total"])})
	_popup_seat(seat, "靈能 %+d" % n, SOUL_COLOR if n > 0 else SOUL_COLOR.darkened(0.25))
	if n > 0:
		vfx.spiral(h.global_position, "fallen", 1.8, 0.7, 0.6)
		h.glow_pulse(Ink.PALETTES["fallen"][2], vfx.speed)
		Sfx.play("soul", -5.0, 1.0 + minf(n, 8) * 0.02)
	else:
		vfx.burst(h.center_position(), "fallen", 12 + mini(-n, 8) * 2, 2.4, 0.2, 0.7, Vector3(0, 1.6, 0))


## 破綻：護甲裂開一道口子
func _ev_expose(ev: Dictionary) -> void:
	var n = units.get(int(ev["uid"]))
	if n == null:
		return
	n.update_info({"exposed": true})
	vfx.floating_text(n.top_position(), "破綻", SOUL_COLOR, 60)
	vfx.burst(n.center_position(), "fallen", 14, 3.4, 0.16, 0.5, Vector3(0, -4, 0), 180.0, Vector3.UP, 0.2, VFX.STREAK)
	Sfx.play("crack", -4.0, 1.3)


## 半血保險：這一下本來會打死，撐住剩 1 點血
func _ev_saved(ev: Dictionary) -> void:
	var seat := int(ev["seat"])
	var h = units.get(hero_uid(seat))
	Sfx.play("shield", 0.0, 0.8)
	if h != null:
		vfx.bubble(h.center_position(), "holy", maxf(1.2, h.height * 0.8), 1.1)
		h.glow_pulse(Color(1.0, 0.86, 0.45), vfx.speed)
	hud.popup_center("半血保險：%s 撐住了！" % player_name(seat), Color(1.0, 0.86, 0.45), 40)
	await vfx.wait(0.7)


func _ev_dream_down(ev: Dictionary) -> void:
	var seat := int(ev["seat"])
	var h = units.get(hero_uid(seat))
	Sfx.play("dream", 0.0, 0.7)
	if h != null:
		vfx.cloud(h.global_position, "dream", 1.3, 1.6)
		h.set_down(true, vfx.speed)
	hud.popup_center("%s 見證了自己的死亡……" % player_name(seat), Color(0.75, 0.78, 1.0), 38)
	await vfx.wait(0.9)


func _ev_dream_return(ev: Dictionary) -> void:
	var seat := int(ev["seat"])
	var h = units.get(hero_uid(seat))
	Sfx.play("dream")
	if h != null:
		h.set_down(false, vfx.speed)
		h.update_info({"hp": int(ev["hp"])})
		vfx.pillar(h.global_position, "dream", 0.8, 1.0, 8.0)
		vfx.spiral(h.global_position, "dream", 2.4, 1.0)
	hud.popup_center("%s 從夢裡醒來" % player_name(seat), Color(0.75, 0.78, 1.0), 38)
	await vfx.wait(0.8)


func _hero_of(seat: int) -> String:
	for p in players:
		if int(p["seat"]) == seat:
			return str(p["hero"])
	return ""


func _ev_rps(ev: Dictionary) -> void:
	Sfx.play("rps")
	var names := ["石頭", "布", "剪刀"]
	var res := int(ev["result"])
	var text := "%s 出%s，%s 出%s　→　%s" % [player_name(int(ev["a"])), names[int(ev["ca"])], player_name(int(ev["b"])), names[int(ev["cb"])],
		"平手" if res == 0 else ("%s 獲勝" % player_name(int(ev["a"])) if res == 1 else "%s 獲勝" % player_name(int(ev["b"])))]
	hud.popup_center(text, Color(1.0, 0.9, 0.6), 30)
	hud.add_log(text)


func _popup_seat(seat: int, text: String, color: Color) -> void:
	var h = units.get(hero_uid(seat))
	if h == null:
		return
	vfx.floating_text(h.top_position() + Vector3(0, 0.7, 0), text, color, 40, 1.0, 1.4)


# ---------------------------------------------------------------- 決策

func _show_request(req: Dictionary) -> void:
	pending_req = req
	mode = ""
	attack_src = -1
	dist_picks.clear()
	var kind := str(req.get("kind", ""))
	var prompt := str(req.get("prompt", ""))
	var cancellable := bool(req.get("cancellable", false))
	if autoplay:
		var ans = _auto_answer(req)
		get_tree().create_timer(0.05).timeout.connect(func():
			if int(pending_req.get("id", -1)) == int(req["id"]):
				_answer(ans))
		return
	match kind:
		"action":
			mode = "action"
			hud.set_playable(req["legal"].get("play", []))
			hud.set_action_buttons(req["legal"])
			hud.clear_prompt()
		"unit":
			mode = "unit"
			hud.show_prompt(prompt, cancellable)
		"player":
			mode = "player"
			hud.show_prompt(prompt + "（點選英雄或玩家資訊框）", cancellable)
		"distribute":
			mode = "distribute"
			hud.show_prompt("%s　已分配 0/%d" % [prompt, int(req["total"])], true)
			hud.prompt_cancel.text = "取消" if cancellable else "重選"
		"option":
			hud.show_options(prompt, req.get("options", []), cancellable)
		"number":
			var dv := int(req.get("min", 0))
			if str(req.get("intent", "")) == "plague_pass":
				dv = int(req.get("max", 0))
			hud.show_number(prompt, int(req.get("min", 0)), int(req.get("max", 0)), dv)
		"cards":
			hud.show_cards(prompt, req.get("cards", []), int(req.get("min", 0)), int(req.get("max", 1)), cancellable)
		"claim":
			hud.show_claim(prompt, req.get("ids", []), str(req.get("card", "")))
		"yesno":
			hud.show_yesno(prompt, req)
		"rps":
			hud.show_rps(prompt)
		_:
			_answer(null)
			return
	hud.set_tucked(mode in ["unit", "player", "distribute"])
	if kind == "unit" or kind == "player" or kind == "distribute":
		Sfx.play("ui_hover", -2.0, 0.7)
	_refresh_highlights()


func _answer(ans) -> void:
	if pending_req.is_empty():
		return
	var id := int(pending_req["id"])
	_clear_request()
	if sender.is_valid():
		sender.call(id, ans)
	_schedule_kick()


## 收掉正在問的題目：提示、對話框、可以點的標記
func _clear_request() -> void:
	pending_req = {}
	mode = ""
	attack_src = -1
	dist_picks.clear()
	hud.clear_prompt()
	hud.set_tucked(false)
	hud.close_dialog()
	hud.set_playable([])
	hud.set_action_buttons({})
	hud.prompt_cancel.text = "取消"
	arrow.visible = false
	_refresh_highlights()


func _friendly_intent(intent: String) -> bool:
	for k in FRIENDLY_INTENTS:
		if intent.find(k) >= 0:
			return true
	return false


func _refresh_highlights() -> void:
	for uid in units:
		units[uid].set_highlight("")
	for uid in devices:
		devices[uid].set_highlight("")
	var marked := []
	if not pending_req.is_empty() and mode in ["attack_select", "unit", "distribute", "player"]:
		for p in players:
			var h = units.get(hero_uid(int(p["seat"])))
			if h != null and _clickable(h):
				marked.append(int(p["seat"]))
	hud.mark_frames(marked, _friendly_intent(str(pending_req.get("intent", ""))))
	if pending_req.is_empty():
		return
	match mode:
		"action":
			var legal: Dictionary = pending_req["legal"]
			for uid in legal.get("attack", {}):
				if units.has(int(uid)):
					units[int(uid)].set_highlight("act")
			for uid in legal.get("ability", []):
				if units.has(int(uid)):
					units[int(uid)].set_highlight("act")
			for uid in legal.get("device", []):
				if devices.has(int(uid)):
					devices[int(uid)].set_highlight("act")
		"attack_select":
			var legal2: Dictionary = pending_req["legal"]
			if units.has(attack_src):
				units[attack_src].set_highlight("selected")
			for uid in legal2["attack"].get(attack_src, []):
				if units.has(int(uid)):
					units[int(uid)].set_highlight("target")
		"unit", "distribute":
			var col := "friendly" if _friendly_intent(str(pending_req.get("intent", ""))) else "target"
			for uid in pending_req.get("targets", []):
				if units.has(int(uid)):
					units[int(uid)].set_highlight(col)
				elif devices.has(int(uid)):
					devices[int(uid)].set_highlight(col)
		"player":
			var col2 := "friendly" if _friendly_intent(str(pending_req.get("intent", ""))) else "target"
			for s in pending_req.get("seats", []):
				var hu := hero_uid(int(s))
				if units.has(hu):
					units[hu].set_highlight(col2)


## 這個單位在目前的決策中點了有沒有作用
func _clickable(node) -> bool:
	var uid: int = node.uid
	match mode:
		"action", "attack_select":
			var legal: Dictionary = pending_req["legal"]
			return (mode == "attack_select" and uid in legal["attack"].get(attack_src, [])) or legal["attack"].has(uid) \
				or uid in legal.get("device", []) or uid in legal.get("ability", [])
		"unit", "distribute":
			return uid in pending_req.get("targets", [])
		"player":
			return node.kind == "hero" and node.owner_seat in pending_req.get("seats", [])
	return false


## 滑鼠位置指到哪個單位。滑過時亮起來的，就是點下去會選到的
func pick_unit(mouse: Vector2):
	return Picker.pick(camera, units.values() + devices.values(), mouse, func(n): return not pending_req.is_empty() and _clickable(n))


## 數字永遠看得到，但彼此要分前後：由遠到近排好，近的整組蓋住遠的，不會互相穿插
func _order_plates() -> void:
	var nodes := units.values() + devices.values()
	var eye := camera.global_position
	nodes.sort_custom(func(a, b): return a.global_position.distance_squared_to(eye) > b.global_position.distance_squared_to(eye))
	for i in nodes.size():
		nodes[i].set_plate_order(i)


func _update_hover(delta: float) -> void:
	_hover_wait -= delta
	if _hover_wait > 0.0:                 # 滑鼠沒動也要偶爾重看，單位自己會移動
		return
	_hover_wait = 0.12
	var node = pick_unit(mouse_pos) if not _reading and get_viewport().gui_get_hovered_control() == null else null
	var uid: int = node.uid if node != null else -1
	if uid != hovered_uid:
		var old = units.get(hovered_uid, devices.get(hovered_uid))
		if old != null:
			old.set_hover(false)
		hovered_uid = uid
		if node != null:
			node.set_hover(true)
			hud.show_preview(node.card_id, node.info)
		else:
			hud.hide_preview()
	var hand := node != null and not pending_req.is_empty() and _clickable(node)
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if hand else Input.CURSOR_ARROW)


func _on_unit_clicked(node) -> void:
	if pending_req.is_empty():
		hud.show_preview(node.card_id, node.info)
		return
	var uid: int = node.uid
	match mode:
		"action", "attack_select":
			var legal: Dictionary = pending_req["legal"]
			if mode == "attack_select" and uid in legal["attack"].get(attack_src, []):
				_answer({"type": "attack", "attacker": attack_src, "target": uid})
				return
			if legal["attack"].has(uid):
				if mode == "attack_select" and attack_src == uid:
					mode = "action"
					attack_src = -1
					arrow.visible = false
				else:
					mode = "attack_select"
					attack_src = uid
					Sfx.play("ui_click", -2.0, 0.8)
				_refresh_highlights()
				return
			if uid in legal.get("device", []):
				_answer({"type": "device", "uid": uid})
				return
			if uid in legal.get("ability", []):
				_answer({"type": "ability", "uid": uid})
				return
			hud.show_preview(node.card_id, node.info)
		"unit":
			if uid in pending_req.get("targets", []):
				_answer(uid)
		"player":
			if node.kind == "hero" and node.owner_seat in pending_req.get("seats", []):
				_answer(node.owner_seat)
		"distribute":
			if uid in pending_req.get("targets", []):
				dist_picks.append(uid)
				vfx.floating_text(node.top_position(), "+1", Color(1.0, 0.6, 0.3), 54, 0.8, 0.7)
				Sfx.play("ui_click", -2.0, 1.2)
				var total := int(pending_req["total"])
				if dist_picks.size() >= total:
					_answer(dist_picks.duplicate())
				else:
					hud.show_prompt("%s　已分配 %d/%d" % [str(pending_req.get("prompt", "")), dist_picks.size(), total], true)
					hud.prompt_cancel.text = "取消" if pending_req.get("cancellable", false) else "重選"


# ---------------------------------------------------------------- HUD 回呼

func ui_hand_clicked(uid: int) -> void:
	if mode in ["action", "attack_select"] and uid in pending_req["legal"].get("play", []):
		_answer({"type": "play", "uid": uid})
	else:
		Sfx.play("error", -6.0)
		if mode in ["action", "attack_select"]:
			var why := _why_not(uid)
			if why != "":
				hud.popup_center(why, Color(1.0, 0.85, 0.6), 30)


## 這張手牌現在為什麼打不出去；說不準的就不說
func _why_not(uid: int) -> String:
	var me: Dictionary = hud._me(state)
	for c in me.get("hand", []):
		if int(c["uid"]) != uid:
			continue
		var d: Dictionary = CardDB.card(str(c["id"]))
		var kind := str(d.get("dream", ""))
		if me.get("silenced", false) and str(d.get("type", "")) == "spell":
			return "這回合不能施放法術"
		if kind != "" and kind == str(me.get("dream_last", "")):
			return "上一張是%s，接下來要用%s" % (["惡夢", "美夢"] if kind == "nightmare" else ["美夢", "惡夢"])
		if (me.get("board", []) as Array).size() >= 5 and (str(d.get("type", "")) == "summon" or str(c["id"]) in ["sd_flowers", "nm_scorned"]):
			return "場上已經滿了"
		if kind == "nightmare":
			return "血量不夠付代價"
	return ""


func ui_end_turn() -> void:
	if mode in ["action", "attack_select"]:
		_answer({"type": "end_turn"})


func ui_hero_power() -> void:
	if mode in ["action", "attack_select"] and pending_req["legal"].get("hero_power", false):
		_answer({"type": "hero_power"})


## 百夫長的指揮：牠自己還能攻擊時，點牠是攻擊，指揮用側邊的按鈕
func ui_ability(uid: int) -> void:
	if mode in ["action", "attack_select"] and uid in pending_req["legal"].get("ability", []):
		_answer({"type": "ability", "uid": uid})


func ui_revive(uid: int) -> void:
	if mode in ["action", "attack_select"]:
		_answer({"type": "revive", "uid": uid})


func ui_cancel() -> void:
	match mode:
		"attack_select":
			mode = "action"
			attack_src = -1
			arrow.visible = false
			_refresh_highlights()
		"unit", "player":
			if pending_req.get("cancellable", false):
				_answer(-1)
		"distribute":
			if pending_req.get("cancellable", false):
				_answer(null)
			else:
				dist_picks.clear()
				hud.show_prompt("%s　已分配 0/%d" % [str(pending_req.get("prompt", "")), int(pending_req["total"])], true)
				hud.prompt_cancel.text = "重選"


func ui_confirm() -> void:
	pass


func ui_answer(ans) -> void:
	_answer(ans)


## 點玩家資訊框等於點該玩家的英雄
func ui_frame_clicked(seat: int) -> void:
	var h = units.get(hero_uid(seat))
	if h != null and not pending_req.is_empty() and mode != "action" and _clickable(h):
		_on_unit_clicked(h)
	elif mode == "unit":
		var hu2 := hero_uid(seat)
		if hu2 in pending_req.get("targets", []):
			_answer(hu2)


func on_chat(who: String, text: String) -> void:
	hud.add_log("%s：%s" % [who, text], Color(0.6, 0.9, 1.0))
	hud.popup_chat(who, text)


func ui_chat(text: String) -> void:
	if callbacks.has("chat"):
		callbacks["chat"].call(text)


func ui_speed(v: float) -> void:
	base_speed = v


## 勝負已分（結果可能還在排隊等著演）
func is_over() -> bool:
	return finished or queue.any(func(it): return it.has("ev") and str(it["ev"].get("t", "")) == "game_over")


func can_concede() -> bool:
	return local_seat in alive_seats() and not finished and not _conceding and callbacks.has("concede") and (callbacks["concede"] as Callable).is_valid()


## 按下去就投降：收掉正在問的題目，還沒演的動作直接略過，正在演的快轉過去
func ui_concede() -> void:
	if not can_concede():
		return
	_conceding = true
	_clear_request()
	queue = queue.filter(func(it): return it.has("ev") and str(it["ev"].get("t", "")) in ["sync", "log", "eliminated", "game_over"])
	if pumping:
		Engine.time_scale = 12.0
	if _reading:
		_beat_panel.advance.emit()
	callbacks["concede"].call()
	_schedule_kick()


func ui_leave() -> void:
	if callbacks.has("leave") and (callbacks["leave"] as Callable).is_valid():
		callbacks["leave"].call()


func _exit_tree() -> void:
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	Engine.time_scale = 1.0


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		mouse_pos = event.position
		_hover_wait = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var node = pick_unit(event.position)
		if node != null:
			_on_unit_clicked(node)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		ui_cancel()
		hud.hide_preview()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		ui_cancel()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_SPACE and mode in ["action", "attack_select"]:
		ui_end_turn()


# ---------------------------------------------------------------- 每幀

func _process(delta: float) -> void:
	t += delta
	if camera == null:
		return
	shake = maxf(shake, vfx.shake_request)
	vfx.shake_request = 0.0
	var sway := Vector3(sin(t * 0.21) * 0.08, sin(t * 0.17) * 0.05, 0)
	var off := Vector3.ZERO
	if shake > 0.001:
		off = Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * shake
		shake = move_toward(shake, 0.0, delta * 1.2)
	camera.transform = cam_base.translated_local(sway + off)
	var frames_pos := {}
	for p in players:
		var seat: int = p["seat"]
		var hp := hero_ground(seat) + Vector3(0, 2.8, 0)
		if not camera.is_position_behind(hp):
			frames_pos[seat] = camera.unproject_position(hp)
	hud.position_frames(frames_pos)
	hud.update_hand_hover(mouse_pos)
	_update_hover(delta)
	_order_wait -= delta
	if _order_wait <= 0.0:
		_order_wait = 0.25
		_order_plates()
	if mode == "attack_select" and units.has(attack_src):
		var a: Vector3 = units[attack_src].center_position()
		var from := camera.unproject_position(a)
		var to := get_viewport().get_mouse_position()
		var pts := PackedVector2Array()
		for i in 13:
			var f := i / 12.0
			var p2 := from.lerp(to, f) + Vector2(0, -sin(f * PI) * 60.0)
			pts.append(p2)
		arrow.points = pts
		arrow.visible = true
	elif arrow.visible:
		arrow.visible = false


# ---------------------------------------------------------------- 自動出牌（測試用）

func _auto_answer(req: Dictionary):
	match str(req.get("kind", "")):
		"action":
			var legal: Dictionary = req["legal"]
			var plays: Array = legal.get("play", [])
			if not plays.is_empty() and _rng.randf() < 0.85:
				return {"type": "play", "uid": plays[_rng.randi_range(0, plays.size() - 1)]}
			var atk: Dictionary = legal.get("attack", {})
			if not atk.is_empty():
				var a = atk.keys()[0]
				var ts: Array = atk[a]
				return {"type": "attack", "attacker": int(a), "target": int(ts[_rng.randi_range(0, ts.size() - 1)])}
			var abl: Array = legal.get("ability", [])
			if not abl.is_empty() and _rng.randf() < 0.6:
				return {"type": "ability", "uid": abl[0]}
			if legal.get("hero_power", false) and _rng.randf() < 0.5:
				return {"type": "hero_power"}
			var dev: Array = legal.get("device", [])
			if not dev.is_empty() and _rng.randf() < 0.5:
				return {"type": "device", "uid": dev[0]}
			return {"type": "end_turn"}
		"unit":
			var ts2: Array = req.get("targets", [])
			return ts2[_rng.randi_range(0, ts2.size() - 1)] if not ts2.is_empty() else -1
		"player":
			var ss: Array = req.get("seats", [])
			return ss[_rng.randi_range(0, ss.size() - 1)] if not ss.is_empty() else -1
		"claim":
			var cl: Array = req["ids"]
			return cl[_rng.randi_range(0, cl.size() - 1)]
		"option":
			return _rng.randi_range(0, maxi((req.get("options", []) as Array).size() - 1, 0))
		"number":
			return int(req.get("max", 0))
		"cards":
			var out := []
			for c in req.get("cards", []):
				if out.size() < int(req.get("min", 0)):
					out.append(int(c["uid"]))
			return out
		"distribute":
			var out2 := []
			var ts3: Array = req.get("targets", [])
			for i in int(req.get("total", 0)):
				out2.append(ts3[_rng.randi_range(0, ts3.size() - 1)])
			return out2
		"yesno":
			return _rng.randf() < 0.5
		"rps":
			return _rng.randi_range(0, 2)
	return null

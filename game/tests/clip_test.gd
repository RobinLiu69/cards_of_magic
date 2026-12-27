extends Node
## 穿模檢查：在真的戰場上播攻擊與法術，逐格把會動的模型頂點拿去比對別人的身體，量出陷進去多深。
## godot --headless --fixed-fps 40 --path game tests/clip_test.tscn -- --players=2 --what=attack [--ids=a,b] [--part=0/3] [--why] [--seed=1]
##   attack  每種召喚物輪流撲擊正面、斜對面、角落、英雄與鄰座的目標
##   spell   播每一張法術與裝置的演出，量投射物與憑空出現的東西（輪廓是從中軸往外填滿的，盾牌與身體間的縫也算進去，所以門檻放寬到 0.3）
##           劈進、刺進目標的招式（特效帶著 through）可以穿過目標本人，但那段時間目標身上一定要有發光的切口撐著；穿過別人還是算穿模
##   加 --why 會列出每一處穿模：哪一格、哪個位置、陷進誰
##   still   五隻站滿一排時，待機中的鄰居有沒有互相穿過；倒下、受擊時腳有沒有陷進地板
const MatchScript := preload("res://scripts/core/match.gd")
const BattleView := preload("res://scripts/battle/battle_view.gd")
const SpellFx := preload("res://scripts/battle/spell_fx.gd")
const DeckRules := preload("res://scripts/core/deck_rules.gd")
const Body := preload("res://scripts/battle/body.gd")
const Space := preload("res://scripts/battle/space.gd")
const ModelLib := preload("res://scripts/battle/model_lib.gd")
const FILL := ["arcane_bison", "wood_spirit", "arcane_jackal", "soul_footman", "arcane_bear"]
const DEVS := ["flame_totem", "old_tome", "refractor", "arcane_staff"]
## 會對自己人放的法術
const KIND := ["heal", "hope", "manna", "absorb", "flourish", "sanctuary", "moss_totem", "cleanse", "light_wisp", "guardian", "gate_of_light", "mystic_flower",
	"sd_flowers", "sd_haven", "wood_spirit", "plague_reversal", "soul_songstress", "centurion", "devourer", "rockslide_totem", "bestow", "sd_feast", "stone_skin"]
const FACTIONS := ["fallen", "arcane", "dream", "holy"]
## 本來就該蓋住身體的東西：護罩、藤蔓、龍捲風、光柱……
const WRAPS := ["fx_vine", "fx_pillar", "fx_tornado", "fx_wave", "pl_chain", "pl_flaw"]

var o := {"players": "2", "what": "attack", "part": "0/1", "ids": "", "limit": "0.22"}
var view
var uid := 9000
var rows := {}                 # seat -> [uid]
var devs := {}                 # seat -> [uid]
var bad := 0
var worst := {}
var cuts := {}                 # 切進目標的招式 -> 最深多少（有切口撐著的）


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			o[a.substr(2).get_slice("=", 0)] = a.get_slice("=", 1) if a.contains("=") else "1"
	seed(int(o.get("seed", "1")))              # 每次量出來要一樣
	var n := int(o["players"])
	var seats := []
	for i in n:
		var f: String = FACTIONS[i]
		seats.append({"kind": "local", "name": "玩家", "hero": CardDB.heroes_of(f)[0], "deck": DeckRules.expand(DeckRules.starter(CardDB, f))})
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
	while view.pending_req.is_empty():
		await get_tree().process_frame
	view.vfx.speed = 1.0
	view.hud.root.visible = false
	for s in n:
		rows[s] = []
		for k in 5:
			rows[s].append(_put(s, k, FILL[(k + s) % FILL.size()]))
		for k in 2:
			uid += 1
			var d = view._spawn_device({"uid": uid, "id": DEVS[(k + s) % DEVS.size()], "owner": s, "uses": 2}, false)
			d.global_position = view._device_slot(view.arena.zone_of(s), k)
			devs[s] = devs.get(s, []) + [uid]
	for i in 4:
		await get_tree().process_frame
	if o["what"] == "spell":
		o["limit"] = str(maxf(float(o["limit"]), 0.3))
	match str(o["what"]):
		"attack":
			await _attacks()
		"spell":
			await _spells()
		"still":
			await _still()
	for k in worst:
		print("%s  最深 %.2f  %s" % [k, worst[k][0], worst[k][1]])
	if not cuts.is_empty():
		print("有切口撐著、穿進目標的招式：" + "、".join(cuts.keys().map(func(k): return "%s %.2f" % [k, cuts[k]])))
	print("CLIP %s %s bad=%d" % [o["what"], o["players"], bad])
	get_tree().quit(0)


func _put(seat: int, k: int, id: String, count := 5) -> int:
	uid += 1
	var c: Dictionary = CardDB.card(id)
	var n = view._spawn_unit({"uid": uid, "id": id, "owner": seat, "atk": int(c.get("attack", 1)), "hp": 9, "max_hp": 9})
	n.global_position = view.arena.slot_position(seat, k, count)
	n.anim.look_wait = 1000.0
	return uid


func _swap(seat: int, k: int, id: String) -> int:
	var old: int = rows[seat][k]
	view.units[old].free()
	view.units.erase(old)
	rows[seat][k] = _put(seat, k, id)
	return rows[seat][k]


## 依體型把一排重新站好
func _line(seat: int) -> void:
	var nodes: Array = rows[seat].map(func(u): return view.units[u])
	var at: Array = view._row(seat, nodes)
	for i in nodes.size():
		nodes[i].global_position = at[i]


func _pick(all: Array) -> Array:
	if o["ids"] != "":
		return Array(str(o["ids"]).split(","))
	var i := int(str(o["part"]).get_slice("/", 0))
	var n := int(str(o["part"]).get_slice("/", 1))
	var out := []
	for k in all.size():
		if k % n == i:
			out.append(all[k])
	return out


func _note(kind: String, amount: float, what: String) -> void:
	if not worst.has(kind) or amount > worst[kind][0]:
		worst[kind] = [amount, what]


## 模型現在的頂點（世界座標）
func _points(d_mesh: MeshInstance3D, skel: Skeleton3D, root: Node3D, limit: int) -> PackedVector3Array:
	var out := Body.points(d_mesh, skel, root, limit)
	var xf := root.global_transform
	for i in out.size():
		out[i] = xf * out[i]
	return out


func _attacks() -> void:
	var ids: Array = CardDB.card_ids.filter(func(c): return str(CardDB.card(c).get("type", "")) == "summon" and ModelLib.has(c))
	var n := int(o["players"])
	var foe := 1 if n == 2 else 2
	# 攻擊者座位、格子、目標座位、目標格子（-1 是英雄）
	var plans := [[0, 2, foe, 2], [0, 0, foe, 4], [0, 4, foe, 3], [0, 2, foe, -1], [0, 4, foe, -1], [foe, 1, 0, -1]]
	if n > 2:
		plans = [[0, 2, foe, 2], [0, 0, 1, 4], [0, 0, 1, 2], [0, 4, 3, 0], [0, 2, 1, -1], [1, 2, 0, -1], [0, 2, foe, -1]]
	plans = plans.filter(func(p): return p[0] < n and p[2] < n)
	for id in _pick(ids):
		var line := "%-18s" % id
		for p in plans:
			var au := _swap(p[0], p[1], id)
			_line(p[0])
			_line(p[2])
			var tu: int = view.hero_uid(p[2]) if p[3] < 0 else rows[p[2]][p[3]]
			await get_tree().process_frame
			var a = view.units[au]
			var t = view.units[tu]
			var most := {"foe": 0.0, "mid": 0.0, "prop": 0.0, "floor": 0.0, "shot": 0.0}
			var solids: Array = view.solids()
			view._ev_attack({"src": au, "dst": tu})
			var t0 := Time.get_ticks_usec()
			if o.has("plan") and not a.shoots():
				var path: Dictionary = a.plan_strike(t, solids, view.arena.radius - 0.8)
				print("    %s 路線 %s→%s 弧 %.2f（%.0f） 長 %.1f  %.1fms" % [id, path["from"], path["to"], path["rise"], path["power"], path["length"], (Time.get_ticks_usec() - t0) / 1000.0])
			var skel: Skeleton3D = a.anim.skel
			var peak := 0.0
			for f in 48:
				await get_tree().process_frame
				for q in _points(a.mesh_node, skel, a.model, 260):
					peak = maxf(peak, q.y)
					most["floor"] = maxf(most["floor"], -q.y - 0.05)
					for s in solids:
						if s["who"] is int and s["who"] == au:
							continue
						var d := Space.depth(s, q)
						if d > 0.0:
							var key := "prop" if not s["who"] is int else ("foe" if s["who"] == tu else "mid")
							if d > most[key]:
								most[key] = d
								most[key + "_f"] = "第 %d 格 %.1v 陷進 %s@%.1v 頂 %.1f" % [f, q, view.units[s["who"]].card_id if s["who"] is int and view.units.has(s["who"]) else "場地", s["at"], s["top"]]
				for q in _flying():
					for s in solids:
						var d := Space.depth(s, q)
						if d > most["shot"] and not (s["who"] is int and s["who"] == au and f < 14):
							most["shot"] = d
							most["shot_f"] = "第 %d 格 %.1v 陷進 %s@%.1v 頂 %.1f" % [f, q, s["who"], s["at"], s["top"]]
			_swap(p[0], p[1], FILL[(p[1] + p[0]) % FILL.size()])
			var tag := "%s→%s%s" % [id, p[2], "英雄" if p[3] < 0 else str(p[3])]
			for k in ["foe", "mid", "prop", "floor", "shot"]:
				_note(k, most[k], tag)
				if most[k] > float(o["limit"]) + (0.1 if k == "foe" else 0.0):
					bad += 1
					if o.has("why"):
						print("  %-22s %-5s %.2f  %s" % [tag, k, most[k], most.get(k + "_f", "")])
			line += " | %.2f %.2f %.2f %.2f %.2f ^%.1f" % [most["foe"], most["mid"], most["prop"], most["floor"], most["shot"], peak]
		print(line)


## 正在飛的投射物中心
func _flying() -> Array:
	var out := []
	for c in view.get_children():
		if c.has_meta("fx") and str(c.get_meta("fx")) in ["fx_comet", "fx_dart"] and (c.get_meta("mesh", c) as Node3D).visible:
			out.append(c.global_position)
	return out


## 場上所有特效物件（含包在橢圓框裡的）
func _things(from: Node, out: Array, level := 0) -> Array:
	for c in from.get_children():
		if c.has_meta("fx"):
			out.append(c)
		elif level < 3 and c is Node3D and not c.has_method("solid"):
			_things(c, out, level + 1)
	return out


## 特效物件現在的頂點
func _fx_points(c: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	if str(c.get_meta("fx")) in ["beam", "chain"]:
		for m in c.get_children():
			if m is MeshInstance3D:
				out.append(m.global_position)
		return out
	var mi = c.get_meta("mesh")
	if mi == null or not is_instance_valid(mi) or not mi.is_visible_in_tree() or c.global_transform.basis.get_scale().length() < 0.12:
		return out
	var form = null
	for i in mi.mesh.get_surface_count():
		var mat = mi.get_active_material(i)
		if mat is ShaderMaterial and mat.get_shader_parameter("form") != null:
			form = mat.get_shader_parameter("form")
	if form != null and float(form) < 0.25:
		return out
	var skel = mi.get_parent() if mi.get_parent() is Skeleton3D else null
	return _points(mi, skel, c, 160)


func _spells() -> void:
	var kinds := []
	var re := RegEx.create_from_string("(?m)^\\t\\t(\"[a-z_\", ]+\"):$")
	for m in re.search_all(FileAccess.get_file_as_string("res://scripts/battle/spell_fx.gd")):
		for k in m.get_string(1).split(","):
			kinds.append(k.strip_edges().trim_prefix("\"").trim_suffix("\""))
	var n := int(o["players"])
	var foe := 1 if n == 2 else 2
	for kind in _pick(kinds):
		var line := "%-18s" % kind
		var type := str(CardDB.card(kind).get("type", ""))
		for p in [[0, foe, [1, 4]], [foe, 0, [3]], [0, foe, [-1]], [0, 0, [0, 3]], [0, 0, [-1]]]:
			if p[0] == p[1] and (not kind in KIND or (p[2][0] < 0 and kind in ["devourer", "centurion"])):
				continue
			var tg: Array = p[2].map(func(k): return view.hero_uid(p[1]) if k < 0 else rows[p[1]][k])
			var solids: Array = view.solids()
			var most := {"body": 0.0, "dais": 0.0, "bare": 0.0, "cut": 0.0}
			SpellFx.play(view, {"kind": kind, "seat": p[0], "src": rows[p[0]][2] if type == "summon" else (devs[p[0]][0] if type == "device" else -1), "targets": tg})
			for f in 76:
				await get_tree().process_frame
				for c in _things(view, []):
					var id := str(c.get_meta("fx"))
					var pts := _fx_points(c)
					var inside = null
					var through: int = c.get_meta("through", -1)
					var hurt := 1.0
					if through >= 0 and (view.units.has(through) or view.devices.has(through)):
						hurt = view.units.get(through, view.devices.get(through)).wounded()
					if id in WRAPS:
						inside = Space.standing(solids, (c.get_parent() if c.get_parent() is Node3D and c.get_parent() != view else c).global_position)
						if inside == null:
							for s in solids:
								if s["who"] is int and Vector2(c.global_position.x - s["at"].x, c.global_position.z - s["at"].z).length() < 0.6:
									inside = s
					var box := AABB(pts[0], Vector3.ZERO) if not pts.is_empty() else AABB()
					for q in pts:
						box = box.expand(q)
					for s in solids:
						if pts.is_empty() or not box.grow(0.01).intersects(AABB(s["at"] - Vector3(s["r"], 0, s["r"]), Vector3(s["r"] * 2.0, s["top"] - s["at"].y, s["r"] * 2.0))):
							continue                                    # 離得遠，不必一點一點量
						if s == inside or (id in WRAPS and not s["who"] is int):
							continue
						for q in pts:
							var d := Space.depth(s, q)
							var key := "body" if s["who"] is int else "dais"
							if s["who"] is int and s["who"] == through:        # 切進目標：量有沒有切口撐著
								most["cut"] = maxf(most["cut"], d)
								key = "cut" if hurt > 0.15 else "bare"
							if key == "dais" and id == "fx_hand":              # 本來就是從地裡伸出來的
								continue
							if d > most[key]:
								most[key] = d
								most[key + "_f"] = ("@%.2v 大小 %.2v " % [c.global_position, c.global_transform.basis.get_scale()] if o.has("where") else "") + "第 %d 格 %s %.1v 陷進 %s@%.1v 頂 %.1f" % [f, id, q, (view.units.get(s["who"], view.devices.get(s["who"]))).card_id if s["who"] is int else "場地", s["at"], s["top"]]
			for i in 20:                                       # 等特效散掉
				await get_tree().process_frame
			var tag := "%s %s→%s%s" % [kind, p[0], p[1], "英雄" if p[2][0] < 0 else str(p[2])]
			if most["cut"] > 0.0:
				cuts[kind] = maxf(cuts.get(kind, 0.0), most["cut"])
			for k in ["body", "dais", "bare"]:
				_note(k, most[k], tag)
				if most[k] > float(o["limit"]):
					bad += 1
					if o.has("why"):
						print("  %-30s %-5s %.2f  %s" % [tag, k, most[k], most.get(k + "_f", "")])
			line += " | %.2f %.2f" % [most["body"], most["dais"]]
		print(line)


func _still() -> void:
	var ids: Array = CardDB.card_ids.filter(func(c): return str(CardDB.card(c).get("type", "")) == "summon" and ModelLib.has(c))
	for id in _pick(ids):
		var line := "%-18s" % id
		for seat in [0, 1]:
			var au := _swap(seat, 2, id)
			_line(seat)
			await get_tree().process_frame
			var a = view.units[au]
			var solids: Array = view.solids().filter(func(s): return not (s["who"] is int and s["who"] == au))
			for stage in ["站著", "被打", "倒下"]:
				if stage == "被打":
					a.hit_react(1.0)
				elif stage == "倒下":
					a.die(1.0)
				var most := 0.0
				var low := 0.0
				var who := ""
				for f in ([40, 24, 30][["站著", "被打", "倒下"].find(stage)] as int):
					await get_tree().process_frame
					for q in _points(a.mesh_node, a.anim.skel, a.model, 260):
						low = maxf(low, -q.y)
						for s in solids:
							var d := Space.depth(s, q)
							if d > most:
								most = d
								who = "%.1v 陷進 %s@%.1v" % [q, view.units[s["who"]].card_id if s["who"] is int and view.units.has(s["who"]) else "場地", s["at"]]
				_note(stage + "碰到鄰居", most, id)
				_note(stage + "陷進地面", low, id)
				line += " | %.2f %.2f" % [most, low]
				if maxf(most, low) > float(o["limit"]):
					bad += 1
					if o.has("why"):
						print("  %-24s %s %.2f %.2f %s" % [id, stage, most, low, who])
			await get_tree().process_frame
			_swap(seat, 2, FILL[(2 + seat) % FILL.size()])
		print(line)

extends SceneTree
## 無頭模擬測試：所有座位都是 AI，跑很多局檢查不會當掉、狀態合法。
## 用法：godot --headless --path game -s tests/sim_test.gd -- [局數] [起始種子] [第一席固定的派系，any 為不固定] [人數]

const CardDBScript := preload("res://scripts/core/card_db.gd")
const EngineScript := preload("res://scripts/core/engine.gd")
const AIScript := preload("res://scripts/core/ai.gd")
const DeckRules := preload("res://scripts/core/deck_rules.gd")

var db
var problems := []
var current_game := 0
var total := 0
var total_ok := 0
var known := {}
var mate_dmg := 0          # 2v2：打到隊友的傷害
var foe_dmg := 0
var mate_by := {}
var last_play := ""
var side := {}             # uid → 在場上時的主人（偷來的牌離場會歸還原主，不能事後再查）


func _init() -> void:
	db = CardDBScript.new()
	var args := OS.get_cmdline_user_args()
	var games := int(args[0]) if args.size() > 0 else 200
	var seed0 := int(args[1]) if args.size() > 1 else 1
	var wins := {}
	var turns_total := 0
	var capped := 0
	var started := Time.get_ticks_msec()
	var played_ids := {}
	for g in games:
		current_game = g
		total = 0
		side = {}
		var rng := RandomNumberGenerator.new()
		rng.seed = seed0 + g * 7919
		var n := rng.randi_range(2, 4)
		if args.size() > 3:
			n = int(args[3])
		var cfg := {"seed": seed0 + g, "players": [], "teams": g % 2 == 0}      # 四人：一半 2 對 2，一半各自為戰
		for i in n:
			var faction: String = db.faction_ids[rng.randi_range(0, db.faction_ids.size() - 1)]
			if i == 0 and args.size() > 2 and args[2] != "any":
				faction = args[2]
			var deck: Dictionary
			if rng.randf() < 0.5:
				deck = DeckRules.starter(db, faction)
				var hs: Array = db.heroes_of(faction)
				deck["hero"] = hs[rng.randi_range(0, hs.size() - 1)]
			else:
				deck = DeckRules.random_deck(db, faction, rng)
			var errs := DeckRules.validate(db, deck)
			if not errs.is_empty():
				problems.append("game %d: invalid deck %s" % [g, str(errs)])
			cfg["players"].append({"name": "AI%d" % i, "hero": deck["hero"], "deck": DeckRules.expand(deck)})
		var E = EngineScript.new()
		E.setup(db, cfg)
		for i in n:
			E.set_controller(i, AIScript.new(seed0 * 31 + g * 13 + i, 1 if (g + i) % 3 else 0))
		E.flushed.connect(func(batch): _check(E, batch, played_ids))
		E.run()
		if not E.game_over:
			problems.append("game %d: engine suspended (coroutine waiting)" % g)
			continue
		var w: int = E.winner
		var key: String = "draw" if w < 0 else E.players[w].hero_id
		wins[key] = wins.get(key, 0) + 1
		turns_total += E.turn_number
		if E.turn_number >= E.TURN_CAP:
			capped += 1
			var desc := []
			for pl in E.players:
				desc.append("%s hp%d sh%d pl%d b%d h%d d%d %s" % [pl.hero_id, pl.hero.hp, pl.hero.shield, pl.plague, pl.board.size(), pl.hand.size(), pl.deck.size() + pl.discard.size(), "alive" if pl.alive else "dead"])
			print("capped game %d: %s" % [g, ", ".join(desc)])
	var ms := Time.get_ticks_msec() - started
	print("games=%d avg_turns=%.1f capped=%d time=%dms" % [games, float(turns_total) / maxi(games, 1), capped, ms])
	var keys := wins.keys()
	keys.sort()
	for k in keys:
		print("  win %s: %d" % [k, wins[k]])
	if mate_dmg > 0:
		print("damage to allies %d / foes %d  %s" % [mate_dmg, foe_dmg, str(mate_by)])
	var never := []
	for cid in db.card_ids:
		if not played_ids.has(cid):
			never.append(cid)
	print("cards never used: ", never)
	if problems.is_empty():
		print("SIM OK")
		quit(0)
	else:
		for p in problems.slice(0, 30):
			print("PROBLEM: ", p)
		print("SIM FAILED (%d problems)" % problems.size())
		quit(1)


func _check(E, batch: Array, played_ids: Dictionary) -> void:
	for ev in batch:
		match ev["t"]:
			"attack":
				if E.allied(_owner(E, ev["src"]), _owner(E, ev["dst"])):
					problems.append("game %d: attacked an ally" % current_game)
			"damage":
				if int(ev["src"]) >= 0 and _owner(E, ev["src"]) != _owner(E, ev["dst"]):
					if E.allied(_owner(E, ev["src"]), _owner(E, ev["dst"])):
						mate_dmg += int(ev["amount"])
						mate_by[last_play] = int(mate_by.get(last_play, 0)) + int(ev["amount"])
					else:
						foe_dmg += int(ev["amount"])
			"game_over":
				for q in E.players:
					if q.alive and ev["reason"] == "last" and not (q.seat in ev["winners"]):
						problems.append("game %d: a survivor is not among the winners" % current_game)
			"play":
				last_play = ev["card"]["id"]
				played_ids[ev["card"]["id"]] = true
			"device":
				last_play = ev["id"]
				played_ids[ev["id"]] = true
			"summon":
				side[ev["unit"]["uid"]] = int(ev["unit"]["owner"])
				played_ids[ev["unit"]["id"]] = true
			"quest":
				played_ids[ev["quest"]["id"]] = true
			"sync":
				_invariants(E)
	# 過濾快照必須可以建立，且不洩漏他人手牌
	var fb: Array = E.filter_batch(batch, 0)
	for ev in fb:
		if ev["t"] == "sync":
			for pd in ev["state"]["players"]:
				if pd["seat"] != 0 and (pd.has("hand") or pd.has("stolen")):
					problems.append("game %d: hand or stolen zone leaked" % current_game)
		if ev["t"] == "draw" and ev["seat"] != 0 and ev.has("cards"):
			problems.append("game %d: draw leaked" % current_game)
		if ev["t"] == "steal" and ev["seat"] != 0 and ev.has("card") and not (ev["src"] == "discard" or (ev["src"] == "hand" and ev["from"] == 0)):
			problems.append("game %d: stolen card leaked" % current_game)
		if ev["t"] == "bluff" and ev.size() > 3:
			problems.append("game %d: bluff leaked %s" % [current_game, str(ev)])


func _owner(E, uid: int) -> int:
	return int(side.get(uid, E.units[uid].owner))


func _invariants(E) -> void:
	var seen := {}
	var real := {}
	for p in E.players:
		var zones := {"hand": p.hand, "deck": p.deck, "discard": p.discard, "sacrificed": p.sacrificed,
			"board": p.board, "device": p.devices, "quest": p.quests, "stolen": p.stolen}
		if p.board.size() > E.MAX_BOARD:
			problems.append("game %d: board overflow" % current_game)
		if p.soul < 0:
			problems.append("game %d: negative soul" % current_game)
		if p.hero.hp > p.hero.max_hp:
			problems.append("game %d: hp over max" % current_game)
		if p.plague < 0:
			problems.append("game %d: negative plague" % current_game)
		if p.hero.shield > p.hero.max_hp:
			problems.append("game %d: shield over max" % current_game)
		for z in zones:
			for c in zones[z]:
				if seen.has(c.uid):
					problems.append("game %d: card %s in two zones" % [current_game, c.id])
				seen[c.uid] = true
				if c.zone != z:
					problems.append("game %d: zone mismatch %s %s!=%s" % [current_game, c.id, c.zone, z])
				if c.owner != p.seat:
					problems.append("game %d: owner mismatch %s" % [current_game, c.id])
				if z in ["hand", "deck", "discard"] and c.origin != p.seat:
					problems.append("game %d: %s of seat %d ended in %s of seat %d" % [current_game, c.id, c.origin, z, p.seat])
				if not c.token:
					real[c.uid] = c
		for d in p.devices:
			if d.stored != null:
				real[d.stored.uid] = d.stored
	for uid in E.units:                       # 用盡的裝置離開對戰，其他牌都不該消失
		var c = E.units[uid]
		if c.zone == "gone" and not c.token:
			real[uid] = c
			if E.ctype(c) != "device" and c.id != "sd_tech":
				problems.append("game %d: %s left the game" % [current_game, c.id])
	# 牌不會憑空消失或增加。正在結算的那一張會暫時不在任何區域，所以數量不對超過兩個回合才算問題
	if total == 0 or real.size() == total or E.game_over:
		total = maxi(total, real.size())
		total_ok = E.turn_number
		known = real
	elif real.size() > total or E.turn_number > total_ok + 2:
		var extra := []
		for uid in real:
			if not known.has(uid):
				extra.append(real[uid].id)
		problems.append("game %d turn %d: %d cards, expected %d, new: %s" % [current_game, E.turn_number, real.size(), total, str(extra)])
		total = real.size()
		total_ok = E.turn_number

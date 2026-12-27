extends SceneTree
## 投降測試：每一席都像真人一樣要等回答，隨機在任何一題、由任何人投降，檢查馬上生效、不會卡住。
## 用法：godot --headless --path game -s tests/concede_test.gd -- [局數] [起始種子]

const CardDBScript := preload("res://scripts/core/card_db.gd")
const EngineScript := preload("res://scripts/core/engine.gd")
const AIScript := preload("res://scripts/core/ai.gd")
const DeckRules := preload("res://scripts/core/deck_rules.gd")
const LocalController := preload("res://scripts/core/local_controller.gd")

var fails := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		if fails < 20:
			print("FAIL ", what)


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var games := int(args[0]) if args.size() > 0 else 300
	var seed0 := int(args[1]) if args.size() > 1 else 1
	var db = CardDBScript.new()
	var seen := {"自己的回合": 0, "別人選行動": 0, "別人牌打到一半": 0, "自己牌打到一半": 0, "當場分出勝負": 0, "剩下的人打完": 0}
	for g in games:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed0 + g * 7919
		var n := rng.randi_range(2, 4)
		var cfg := {"seed": seed0 + g, "players": [], "teams": g % 2 == 0}
		for i in n:
			var deck := DeckRules.random_deck(db, db.faction_ids[rng.randi_range(0, db.faction_ids.size() - 1)], rng)
			cfg["players"].append({"name": "P%d" % i, "hero": deck["hero"], "deck": DeckRules.expand(deck)})
		var E = EngineScript.new()
		E.setup(db, cfg)
		var box := {"req": {}, "ctl": null, "events": [], "done": false}
		var brains := []
		for i in n:
			var ctl = LocalController.new()
			ctl.requested.connect(func(r):
				box["req"] = r
				box["ctl"] = ctl)
			E.set_controller(i, ctl)
			brains.append(AIScript.new(seed0 + g * 10 + i, 1))
		E.flushed.connect(func(b): box["events"].append_array(b))
		var run := func():
			await E.run()
			box["done"] = true
		run.call()
		var at := rng.randi_range(0, 60)                  # 第幾題的時候投降
		var steps := 0
		while not box["done"] and steps < 6000:
			steps += 1
			var req: Dictionary = box["req"]
			var asked := int(req["seat"])
			if steps == at or (steps > at and rng.randf() < 0.01):
				var alive: Array = E.players.filter(func(p): return p.alive and not (p.seat in E.conceded)).map(func(p): return p.seat)
				var who: int = alive[rng.randi_range(0, alive.size() - 1)]
				var action := str(req["kind"]) == "action"
				var teams := {}
				for s in alive:
					if s != who and not (s in E.conceded):
						teams[E.players[s].team] = true
				seen[("自己的回合" if action else "自己牌打到一半") if asked == who else ("別人選行動" if action else "別人牌打到一半")] += 1
				box["events"].clear()
				E.concede(who)
				var ts: Array = box["events"].map(func(e): return e["t"])
				var tag := "局%d 第%d題 %s（%d人，P%d 投降，正在問 P%d）" % [g, steps, req["kind"], n, who, asked]
				if teams.size() <= 1:
					seen["當場分出勝負"] += 1
					check(E.game_over and box["done"], tag + " 應該馬上結束")
					check(ts.count("game_over") == 1 and ts.count("eliminated") >= 1, tag + " 事件 %s" % str(ts))
					check(ts.is_empty() or ts[-1] == "sync", tag + " 收尾還在送事件 %s" % str(ts))
					check(not (who in E.winners) or E.teams_on(), tag + " 投降的人不該贏")
				elif action or asked == who:                 # 牌打到一半又輪到別人選東西：等他選完才退場
					check(not E.players[who].alive or (not action and int(E.asking.get("seat", who)) != who), tag + " 應該已經退場")
					check(box["done"] or box["req"]["id"] != req["id"], tag + " 應該重新問")
				continue
			var ans = brains[asked].decide(E, req)
			box["ctl"].answer(int(req["id"]), ans)
		check(box["done"], "局%d 沒有結束（%d 題）" % [g, steps])
		if box["done"] and E.conceded.size() < n - 1:
			seen["剩下的人打完"] += 1
		check(E.winners.is_empty() or E.players.any(func(p): return p.alive and p.seat in E.winners), "局%d 贏家不在場上" % g)
		for p in E.players:
			if p.seat in E.conceded:
				check(not p.alive, "局%d P%d 投降了卻還活著" % [g, p.seat])
	print("CONCEDE 局數=%d fails=%d %s" % [games, fails, str(seen)])
	quit(1 if fails > 0 else 0)

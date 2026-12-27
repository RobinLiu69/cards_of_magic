extends SceneTree
## 對著不會動的木樁打：每副牌平均第幾個自己的回合能打光 20 點血，以及第一、二、三回合就贏的機率。
## 用來找「來不及反應」的爆發連招。godot --headless --path game -s tests/burst_test.gd -- [--decks=檔案] [--names=甲,乙] [--games=30] [--width=16]
const CardDBScript := preload("res://scripts/core/card_db.gd")
const EngineScript := preload("res://scripts/core/engine.gd")
const DeckRules := preload("res://scripts/core/deck_rules.gd")
const Planner := preload("res://tests/planner.gd")


class Dummy extends RefCounted:
	func decide(_E, req: Dictionary):
		return {"type": "end_turn"} if str(req.get("kind", "")) == "action" else null


## 只在乎打得快不快
class Racer extends "res://tests/planner.gd":
	func _init(s := 0, l := 1) -> void:
		super(s, l)
		depth = 0

	func judge(C, seat: int) -> float:
		var foe = C.players[1 - seat]
		if not foe.alive:
			return 1000.0
		return side_value(C, C.players[seat]) * 0.5 - (foe.hero.hp + foe.hero.shield) * 4.0


func _init() -> void:
	var opts := {"games": "30", "width": "16"}
	for a in OS.get_cmdline_user_args():
		if a.contains("="):
			opts[a.substr(2, a.find("=") - 2)] = a.substr(a.find("=") + 1)
	var db = CardDBScript.new()
	var decks := {}
	if opts.has("decks"):
		decks = JSON.parse_string(FileAccess.get_file_as_string(opts["decks"]))
	else:
		for f in db.faction_ids:
			decks[f] = DeckRules.starter(db, f)
	for k in (opts["names"].split(",") if opts.has("names") else decks.keys()):
		var hist := {}
		var sum := 0
		var n := int(opts["games"])
		var best := {}
		for g in n:
			var E = EngineScript.new()
			E.setup(db, {"seed": 500 + g, "players": [
				{"name": "a", "hero": decks[k]["hero"], "deck": DeckRules.expand(decks[k])},
				{"name": "b", "hero": "ernest", "deck": ["arcane_dog", "arcane_dog", "arcane_dog", "arcane_dog", "arcane_dog", "arcane_dog", "arcane_dog", "arcane_dog", "arcane_dog", "arcane_dog", "arcane_dog", "arcane_dog", "arcane_dog", "arcane_dog", "arcane_dog", "arcane_dog", "arcane_dog", "arcane_dog", "arcane_dog", "arcane_dog"]}]})
			var r := Racer.new(g + 1, 1)
			r.width = int(opts["width"])
			r._seed = g + 1
			E.set_controller(0, r)
			E.set_controller(1, Dummy.new())
			var log := []
			E.flushed.connect(func(b):
				for ev in b:
					if ev["t"] == "log":
						log.append(str(ev["text"])))
			E.pregame()
			while not E.game_over and E.turn_number < 40:
				if E.current == 0:
					log.clear()
				E.take_turn(E.current)
				E.pass_turn()
			var t: int = E.players[0].turns_taken
			hist[t] = int(hist.get(t, 0)) + 1
			sum += t
			if best.is_empty() or t < best["t"]:
				best = {"t": t, "log": log.duplicate()}
		var p := func(t): return 100 * range(1, t + 1).map(func(i): return int(hist.get(i, 0))).reduce(func(x, y): return x + y, 0) / n
		print("BURST %-14s 平均 %.1f 回合　第1回合 %d%%　第2回合前 %d%%　第3回合前 %d%%　第4回合前 %d%%" % [k, float(sum) / n, p.call(1), p.call(2), p.call(3), p.call(4)])
		if opts.has("show"):
			print("   最快（第 %d 回合）：%s" % [best["t"], "；".join(best["log"].slice(-28))])
	quit()

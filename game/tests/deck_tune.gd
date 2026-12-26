extends SceneTree
## 入門牌組調校：隨機換一兩張牌，跟其他派系的入門牌組各打幾局，勝率變好就留下。
## godot --headless --path game -s tests/deck_tune.gd -- <派系> [秒數] [亂數種子] [英雄]
const CardDBScript := preload("res://scripts/core/card_db.gd")
const EngineScript := preload("res://scripts/core/engine.gd")
const AIScript := preload("res://scripts/core/ai.gd")
const DeckRules := preload("res://scripts/core/deck_rules.gd")

var db
var foes := []


func _init() -> void:
	db = CardDBScript.new()
	var args := OS.get_cmdline_user_args()
	var faction := str(args[0])
	var secs := float(args[1]) if args.size() > 1 else 60.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(args[2]) if args.size() > 2 else 1
	for f in db.faction_ids:
		if f != faction:
			foes.append(DeckRules.starter(db, f))
	var best: Dictionary = DeckRules.starter(db, faction)
	if args.size() > 3:
		best["hero"] = str(args[3])
	var t0 := Time.get_ticks_msec()
	var best_v := rate(best, 0, 6)
	print("start %s %.2f" % [best["hero"], best_v])
	var rounds := 0
	while Time.get_ticks_msec() - t0 < secs * 1000.0:
		rounds += 1
		var d := mutate(best, faction, rng)
		if not DeckRules.validate(db, d).is_empty():
			continue
		if rate(d, 0, 2) < best_v - 0.12:            # 明顯比較差就不用打完
			continue
		var v := rate(d, 0, 6)
		if v > best_v:
			best = d
			best_v = v
	print("best %s %.2f 複驗 %.2f（試了 %d 副） %s" % [best["hero"], best_v, rate(best, 500, 10), rounds, JSON.stringify(best["cards"])])
	quit()


func mutate(deck: Dictionary, faction: String, rng: RandomNumberGenerator) -> Dictionary:
	var d := {"name": deck["name"], "hero": deck["hero"], "cards": (deck["cards"] as Dictionary).duplicate()}
	var pool: Array = db.cards_of(faction)
	for i in rng.randi_range(1, 2):
		var have: Array = d["cards"].keys()
		var out: String = have[rng.randi_range(0, have.size() - 1)]
		d["cards"][out] -= 1
		if d["cards"][out] == 0:
			d["cards"].erase(out)
		var inn: String = pool[rng.randi_range(0, pool.size() - 1)]
		d["cards"][inn] = int(d["cards"].get(inn, 0)) + 1
	return d


func rate(deck: Dictionary, seed0: int, games: int) -> float:
	var won := 0
	for f in foes:
		for g in games:
			var E = EngineScript.new()
			E.setup(db, {"seed": 1000 + seed0 + g, "players": [
				{"name": "a", "hero": deck["hero"], "deck": DeckRules.expand(deck)},
				{"name": "b", "hero": f["hero"], "deck": DeckRules.expand(f)}]})
			E.set_controller(0, AIScript.new((seed0 + g) * 2 + 1))
			E.set_controller(1, AIScript.new((seed0 + g) * 2 + 2))
			E.run()
			if E.winner == 0:
				won += 1
	return float(won) / float(foes.size() * games)

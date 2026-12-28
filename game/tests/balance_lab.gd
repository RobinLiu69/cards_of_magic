extends SceneTree
## 平衡實驗室：指定的牌組兩兩對戰，每一局印一行 JSON，再用 scripts/balance_report.py 整理。
## godot --headless --path game -s tests/balance_lab.gd -- [--decks=檔案.json] [--a=名字,名字] [--b=名字,名字]
##   [--cross=1 不打同派系] [--games=20] [--seed=1000] [--ctl=ai|plan] [--part=1/4] [--width=8] [--depth=3] [--mirror=1]
## 牌組檔是 {"名字": {"hero": 英雄, "cards": {卡牌: 張數}}}；不給就用八副入門牌組。

const CardDBScript := preload("res://scripts/core/card_db.gd")
const EngineScript := preload("res://scripts/core/engine.gd")
const AIScript := preload("res://scripts/core/ai.gd")
const DeckRules := preload("res://scripts/core/deck_rules.gd")

var opts := {"games": "20", "seed": "1000", "ctl": "ai", "part": "1/1", "width": "8", "depth": "3"}


## 記下每張牌有沒有打出來
class Recorder extends RefCounted:
	var ai
	var played := {}

	func decide(E, req: Dictionary):
		var a = ai.decide(E, req)
		if str(req.get("kind", "")) == "action" and typeof(a) == TYPE_DICTIONARY and str(a.get("type", "")) == "play":
			var id: String = E.units[int(a["uid"])].id
			played[id] = int(played.get(id, 0)) + 1
		return a


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			opts[a.substr(2, a.find("=") - 2)] = a.substr(a.find("=") + 1)
	var db = CardDBScript.new()
	var decks := {}
	if opts.has("decks"):
		decks = JSON.parse_string(FileAccess.get_file_as_string(opts["decks"]))
	else:
		for f in db.faction_ids:
			decks[f] = DeckRules.starter(db, f)
	for k in decks:
		var err := DeckRules.validate(db, decks[k])
		if not err.is_empty():
			print("BAD ", k, " ", err)
			quit(1)
			return
	var part: PackedStringArray = opts["part"].split("/")
	var n := 0
	for a in (opts["a"].split(",") if opts.has("a") else decks.keys()):
		for b in (opts["b"].split(",") if opts.has("b") else decks.keys()):
			if (a == b and not opts.has("mirror")) or (opts.has("cross") and faction(db, decks[a]) == faction(db, decks[b])):
				continue
			for g in int(opts["games"]):
				n += 1
				if n % int(part[1]) == int(part[0]) - 1:
					play(db, decks, a, b, int(opts["seed"]) + n)      # 每一局的洗牌都不同，誤差才不會一起偏
	quit()


static func faction(db, deck: Dictionary) -> String:
	return str(db.heroes[deck["hero"]]["faction"])


func play(db, decks: Dictionary, a: String, b: String, s: int) -> void:
	var E = EngineScript.new()
	E.setup(db, {"seed": s, "players": [a, b].map(func(k): return {"name": k, "hero": decks[k]["hero"], "deck": DeckRules.expand(decks[k])})})
	var rec := []
	for i in 2:
		var r := Recorder.new()
		r.ai = brain(s * 2 + i, i)
		rec.append(r)
		E.set_controller(i, r)
	E._muted = true
	var t0 := Time.get_ticks_msec()
	E.run()
	print(JSON.stringify({"a": a, "b": b, "w": E.winner, "first": E.first_seat, "turns": E.turn_number, "cap": E.turn_number >= EngineScript.TURN_CAP,
		"hp": E.players.map(func(p): return p.hero.hp), "own": E.players.map(func(p): return p.turns_taken),
		"played": rec.map(func(r): return r.played), "ms": Time.get_ticks_msec() - t0}))


func brain(s: int, seat: int):
	var kind: String = opts.get("ctl_" + "ab"[seat], opts["ctl"])
	if kind == "plan":
		var p = load("res://tests/planner.gd").new(s, 1)
		p.width = int(opts["width"])
		p.depth = int(opts["depth"])
		p._seed = s
		return p
	return AIScript.new(s, 1)

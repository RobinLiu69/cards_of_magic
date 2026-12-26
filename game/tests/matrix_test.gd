extends SceneTree
## 派系對戰矩陣：入門牌組兩兩對戰 N 局，列出勝率（看 AI 是否明顯失常）。
const CardDBScript := preload("res://scripts/core/card_db.gd")
const EngineScript := preload("res://scripts/core/engine.gd")
const AIScript := preload("res://scripts/core/ai.gd")
const DeckRules := preload("res://scripts/core/deck_rules.gd")

func _init() -> void:
	var db = CardDBScript.new()
	var args := OS.get_cmdline_user_args()
	var n := int(args[0]) if args.size() > 0 else 20
	var fs: Array = db.faction_ids
	var total_wins := {}
	var lines := []
	var only: Array = Array(args[1].split(",")) if args.size() > 1 else fs      # 只跑這幾列
	for a in only:
		var row := "%-10s" % a
		for b in fs:
			var wa := 0
			var turns := 0
			for g in n:
				var cfg := {"seed": 1000 + g, "players": []}
				for f in [a, b]:
					var deck: Dictionary = DeckRules.starter(db, f)
					cfg["players"].append({"name": f, "hero": deck["hero"], "deck": DeckRules.expand(deck)})
				var E = EngineScript.new()
				E.setup(db, cfg)
				E.set_controller(0, AIScript.new(g * 2 + 1))
				E.set_controller(1, AIScript.new(g * 2 + 2))
				E.run()
				if E.winner == 0:
					wa += 1
				turns += E.turn_number
			row += " %3d%%(%3d)" % [int(100.0 * wa / n), turns / n]
			total_wins[a] = total_wins.get(a, 0) + wa
		lines.append(row)
	print("row faction win% vs column (avg turns)")
	print("          " + " ".join(fs.map(func(x): return "%-10s" % x)))
	for l in lines:
		print(l)
	quit()

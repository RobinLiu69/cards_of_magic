extends Node
## 對戰畫面測試：本機 AI 對戰＋自動出牌，可定時截圖。
## 用法：godot --path game tests/battle_demo.tscn -- --shots=資料夾 --every=3 --max=60 --players=2 --seed=5 --speed=1 --factions=elemental,warlock [--smart=1 自己這邊也由電腦對手下牌]

const MatchScript := preload("res://scripts/core/match.gd")
const BattleView := preload("res://scripts/battle/battle_view.gd")
const DeckRules := preload("res://scripts/core/deck_rules.gd")
const AIScript := preload("res://scripts/core/ai.gd")

var opts := {}
var match_node
var view
var elapsed := 0.0
var next_shot := 0.0
var shot_index := 0
var over := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			opts[a.substr(2, a.find("=") - 2)] = a.substr(a.find("=") + 1)
	var n := int(opts.get("players", "2"))
	var seed_value := int(opts.get("seed", "5"))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var factions: Array = str(opts.get("factions", "")).split(",", false)
	var seats := []
	for i in n:
		var f: String = factions[i] if i < factions.size() else CardDB.faction_ids[rng.randi_range(0, CardDB.faction_ids.size() - 1)]
		var d: Dictionary = DeckRules.starter(CardDB, f)
		var heroes: Array = CardDB.heroes_of(f)
		seats.append({"kind": "local" if i == 0 else "ai", "name": "玩家" if i == 0 else "電腦 %d" % i,
			"hero": heroes[rng.randi_range(0, heroes.size() - 1)], "deck": DeckRules.expand(d)})
	match_node = MatchScript.new()
	add_child(match_node)
	view = BattleView.new()
	add_child(view)
	match_node.events.connect(view.push_events)
	match_node.request.connect(view.push_request)
	match_node.ended.connect(func(w): print("ENDED winner=%d turns=%d" % [w, match_node.E.turn_number]))
	match_node.start(seats, seed_value, {}, opts.get("ffa", "0") != "1")
	if opts.get("smart", "0") == "1":
		match_node.E.set_controller(0, AIScript.new(seed_value))
	var info: Dictionary = match_node.info()
	info["autoplay"] = opts.get("manual", "0") != "1"
	info["speed"] = float(opts.get("speed", "1"))
	view.setup(info, match_node.answer, {"leave": func(): get_tree().quit(0)})
	next_shot = float(opts.get("first", "1.5"))


func _process(delta: float) -> void:
	elapsed += delta
	if opts.has("shots") and elapsed >= next_shot:
		next_shot += float(opts.get("every", "3"))
		_shot()
	if view != null and view.finished and not over:
		over = true
		await get_tree().create_timer(2.5).timeout
		_shot()
		await get_tree().process_frame
		print("DEMO DONE elapsed=%.1f" % elapsed)
		get_tree().quit(0)
	if elapsed > float(opts.get("max", "60")):
		print("DEMO TIMEOUT queue=%d turn=%d" % [view.queue.size(), match_node.E.turn_number])
		get_tree().quit(0)


func _shot() -> void:
	if not opts.has("shots"):
		return
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return
	img.save_png("%s/shot_%02d.png" % [opts["shots"], shot_index])
	shot_index += 1

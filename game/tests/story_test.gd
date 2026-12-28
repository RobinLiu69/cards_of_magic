extends SceneTree
## 故事模式測試：資料完整、每場劇情對戰都走得完，而且段落按順序播出。
## 用法：godot --headless --path game -s tests/story_test.gd [-- 場數]

const CardDBScript := preload("res://scripts/core/card_db.gd")
const EngineScript := preload("res://scripts/core/engine.gd")
const AIScript := preload("res://scripts/core/ai.gd")
const DeckRules := preload("res://scripts/core/deck_rules.gd")
const Story := preload("res://scripts/story/story.gd")

var db
var fails := 0
var passed := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		fails += 1
		print("FAIL: ", what)


## 只會按結束回合的玩家
class Idle extends RefCounted:
	func decide(_E, _req: Dictionary):
		return null


func run_battle(id: String, seed_value: int, player) -> Dictionary:
	var E = EngineScript.new()
	var cfg := {"seed": seed_value, "players": Story.seats(db, id)}
	var sc := Story.scenario(db, id)
	if not sc.is_empty():
		cfg["scenario"] = sc
	E.setup(db, cfg)
	E.set_controller(0, player)
	E.set_controller(1, AIScript.new(seed_value + 5, 1))
	var out := {"beats": [], "dodged": 0, "countered": 0, "reason": "", "last": []}
	E.flushed.connect(_collect.bind(out))
	await E.run()
	out["winner"] = E.winner
	out["turns"] = E.turn_number
	out["hp"] = [E.players[0].hero.hp, E.players[1].hero.hp]
	return out


func _collect(batch: Array, out: Dictionary) -> void:
	for ev in batch:
		var t := str(ev["t"])
		if t == "story":
			out["beats"].append(int(ev["beat"]))
		elif t == "blocked" and str(ev["reason"]) == "閃避":
			out["dodged"] += 1
		elif t == "countered":
			out["countered"] += 1
		elif t == "game_over":
			out["reason"] = str(ev["reason"])


func _init() -> void:
	db = CardDBScript.new()
	var games := 12
	if not OS.get_cmdline_user_args().is_empty():
		games = int(OS.get_cmdline_user_args()[0])
	_data()
	for id in db.story["battles"]:
		var turns := 0
		var wins := 0
		var worst := 0
		for g in games:
			var r: Dictionary = await run_battle(id, 100 + g * 7, AIScript.new(900 + g, 1))
			turns += int(r["turns"])
			worst = maxi(worst, int(r["turns"]))
			wins += 1 if int(r["winner"]) == 0 else 0
			if not Story.scenario(db, id).is_empty():
				ok(r["reason"] == "story", "%s 第 %d 場達成目標（%s）" % [id, g, str(r)])
				ok(r["beats"] == range(Story.beat_count(db, id)), "%s 的段落照順序播完 %s" % [id, str(r["beats"])])
			if id == "jackal":
				ok(int(r["dodged"]) == 3, "豺狼閃過三發飛彈（%d）" % r["dodged"])
			if id == "ernest":
				ok(int(r["countered"]) == 2 and int(r["winner"]) == -1 and r["hp"] == [30, 30], "兩次施法都被亂魔打散，不分勝負 %s" % str(r))
		print("%-8s 平均 %.1f 回合（最長 %d），玩家方達成 %d/%d" % [id, float(turns) / games, worst, wins, games])
	var idle: Dictionary = await run_battle("rabbits", 3, Idle.new())
	ok(int(idle["winner"]) == 1 or idle["reason"] == "cap", "完全不動也會結束 %s" % str(idle))
	print("STORY TEST passed=%d fails=%d" % [passed, fails])
	quit(1 if fails > 0 else 0)


func _data() -> void:
	var seen := {}
	for c in Story.chapters(db):
		var pages: Array = c["pages"]
		for i in pages.size():
			var p: Dictionary = pages[i]
			if p.has("battle"):
				var id := str(p["battle"])
				seen[id] = true
				ok(not Story.battle(db, id).is_empty(), "有這場對戰：%s" % id)
				ok(i + Story.beat_count(db, id) < pages.size(), "%s 後面有足夠的段落" % id)
				for k in Story.beat_count(db, id):
					ok(Story.beat_page(db, id, k).has("text"), "%s 的過場 %d 是文字頁" % [id, k])
			else:
				ok(str(p.get("text", "")) != "" and str(p.get("shot", "")) != "", "%s 第 %d 頁有文字和場景" % [c["id"], i])
	ok(seen.size() == (db.story["battles"] as Dictionary).size(), "每場對戰都排進章節")
	for id in db.story["battles"]:
		for s in db.story["battles"][id]["seats"]:
			ok(db.is_hero(str(s["hero"])), "%s 是英雄" % s["hero"])
			for z in ["hand", "draws", "board", "script"]:
				for cid in s.get(z, []):
					ok(not db.card(str(cid)).is_empty(), "%s 是存在的卡" % cid)
			if s.has("deck"):
				var n := 0
				for k in s["deck"]:
					n += int(s["deck"][k])
				ok(n == 20, "%s 的牌組剛好 20 張（%d）" % [s["name"], n])
	# 故事專用的人物和卡牌不會跑進一般的組牌與收藏
	for id in db.story_heroes:
		ok(not db.hero_ids.has(id) and not DeckRules.validate(db, {"hero": id, "cards": {}}).is_empty(), "%s 不能組牌" % id)
	for id in db.story_cards:
		ok(not db.is_deckable(id) and not db.cards_of("arcane", false).has(id), "%s 不能放進牌組" % id)

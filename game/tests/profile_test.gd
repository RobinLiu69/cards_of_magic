extends Node
## 存檔、入門牌組、卡包與角色池的測試（不開畫面）。
## 用法：godot --headless --path game tests/profile_test.tscn

const HeroPool := preload("res://scripts/core/hero_pool.gd")
const DeckRules := preload("res://scripts/core/deck_rules.gd")
const NetScript := preload("res://scripts/net/network.gd")
const TMP := "user://profile_test.json"

var fails := 0
var passed := 0


func _ready() -> void:
	Profile.save_path = TMP
	Profile.rng.seed = 20261227
	_fresh()
	_old_saves()
	_heroes_gate_decks()
	_packs()
	_pool_rules()
	_pool_odds()
	_economy()
	_computer_decks()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))
	print("PROFILE passed=%d fails=%d" % [passed, fails])
	get_tree().quit(1 if fails > 0 else 0)


func _ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		fails += 1
		print("FAIL ", what)


func _write(d: Dictionary) -> void:
	var f := FileAccess.open(TMP, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()


func _start(faction: String) -> void:
	Profile.data = Profile.default_data()
	Profile.choose_starter(faction)


# ---------------------------------------------------------------- 開局

func _fresh() -> void:
	Profile.data = Profile.default_data()
	_ok(Profile.needs_starter() and Profile.decks().is_empty() and Profile.data["collection"].is_empty() and Profile.data["heroes"].is_empty(), "新存檔什麼都還沒有")
	for f in CardDB.faction_ids:
		_start(f)
		var s: Dictionary = DeckRules.starter(CardDB, f)
		_ok(Profile.decks().size() == 1 and Profile.decks()[0]["cards"] == s["cards"], "%s：只有一副牌組" % f)
		_ok(Profile.data["heroes"] == [s["hero"]], "%s：只有一位英雄" % f)
		_ok(Profile.data["collection"] == s["cards"], "%s：收藏剛好是這副牌的卡" % f)
		_ok(Profile.valid_decks() == [0], "%s：這副牌可以直接出戰" % f)
	Profile.choose_starter("arcane")
	_ok(Profile.data["starters"] == [CardDB.faction_ids.back()] and Profile.decks().size() == 1, "領過就不能再領第二副")
	var before: Dictionary = Profile.data.duplicate(true)
	Profile.load_profile()
	_ok(not Profile.needs_starter() and Profile.data["heroes"] == before["heroes"] and Profile.data["collection"] == before["collection"] and Profile.decks() == before["decks"], "存檔再讀回來一樣，不會多出別的入門牌組")


## 舊版存檔：卡、牌組一張都不少，正在用的英雄留著
func _old_saves() -> void:
	var decks := []
	var col := {}
	for f in CardDB.faction_ids:
		var s: Dictionary = DeckRules.starter(CardDB, f)
		decks.append(s)
		col.merge(s["cards"], true)
	var mine: Dictionary = DeckRules.starter(CardDB, "arcane")
	mine["name"] = "我的奧術"
	mine["hero"] = "ernest"
	decks.append(mine)
	_write({"version": 1, "name": "老玩家", "gold": 777, "dust": 33, "collection": col, "decks": decks, "starters": CardDB.faction_ids, "selected_deck": 8, "settings": {"music": 0.1}, "stats": {"games": 9, "wins": 4, "packs": 2}})
	Profile.load_profile()
	_ok(Profile.decks().size() == 9 and Profile.data["collection"].size() == col.size() and Profile.data["gold"] == 777 and Profile.data["dust"] == 33, "舊存檔：卡、牌組、金幣都在")
	_ok(Profile.data["heroes"].size() == 9 and "ernest" in Profile.data["heroes"], "舊存檔：八位入門英雄加上牌組用到的歐尼斯特")
	_ok(Profile.valid_decks().size() == 9, "舊存檔：每一副牌都還能出戰")
	_ok(Profile.setting("music") == 0.1 and Profile.setting("sfx") == 0.8 and Profile.data["stats"]["heroes"] == 0, "舊存檔：設定保留，新欄位補上")
	Profile.data["heroes"].erase("ernest")
	Profile.save_profile()
	Profile.load_profile()
	_ok(not "ernest" in Profile.data["heroes"], "升級只做一次")
	# 更早的存檔沒有 starters 這一欄：那時只有五個派系，後來的派系不再補發
	_write({"version": 1, "collection": {"rabbit": 4}, "decks": [DeckRules.starter(CardDB, "warlock")], "gold": 5})
	Profile.load_profile()
	_ok(Profile.data["heroes"].size() == 5 and Profile.decks().size() == 1 and Profile.owned("soul_shard") == 0 and not Profile.needs_starter(), "更早的存檔：不補發後來的派系")
	# 聖劍和信徒改成常駐：收藏換成粉塵、牌組裡的拿掉；沒動過的入門牌組換成新的，自己組的缺幾張就補幾張
	var old: Dictionary = CardDB.config["old_starter_decks"]["holy"].back()
	var own: Dictionary = old["cards"].duplicate()
	own.erase("cure_plague")
	own["evangelism"] = 1
	_write({"version": 2, "heroes": ["mule"], "starters": ["holy"], "dust": 10, "collection": {"blessed_disciple": 2, "silent_disciple": 1, "holy_sword": 1, "hope": 2},
		"decks": [{"name": "聖光入門", "hero": "mule", "cards": old["cards"]}, {"name": "我的聖光", "hero": "mule", "cards": own}]})
	Profile.load_profile()
	_ok(Profile.data["dust"] == 10 + 60 + 80 + 30 and Profile.owned("blessed_disciple") == 0 and Profile.owned("hope") == 2, "改成常駐的牌換回粉塵")
	_ok(Profile.decks()[0] == DeckRules.starter(CardDB, "holy") and Profile.valid_decks() == [0], "沒動過的聖光入門牌組換成新的，可以直接出戰")
	_ok(DeckRules.count(Profile.decks()[1]) == 18 and not Profile.decks()[1]["cards"].has("silent_disciple") and Profile.decks()[1]["cards"].has("evangelism"), "自己組的牌組只拿掉信徒")
	Profile.save_profile()
	Profile.load_profile()
	_ok(Profile.data["dust"] == 180, "粉塵只換一次")
	_write({})
	Profile.load_profile()
	_ok(Profile.data["heroes"].size() == 5, "空的舊存檔不會壞掉")


func _heroes_gate_decks() -> void:
	_start("arcane")
	var d: Dictionary = Profile.decks()[0].duplicate(true)
	d["hero"] = "ernest"
	_ok(Profile.deck_errors(d).size() == 1 and "鬥聖歐尼斯特" in Profile.deck_errors(d)[0], "沒有的英雄不能出戰")
	_ok(Profile.hero_of("arcane") == "rhine_maxwell" and Profile.hero_of("holy") == "", "每個派系能用的英雄")
	Profile.data["settings"]["free_build"] = true
	_ok(Profile.deck_errors(d).is_empty() and Profile.hero_of("holy") != "", "自由組牌不限英雄")
	Profile.data["settings"]["free_build"] = false


# ---------------------------------------------------------------- 卡包

func _packs() -> void:
	_start("holy")
	Profile.data["gold"] = 40000
	var seen := {}
	var fine := true
	for i in 400:
		var got: Array = Profile.open_pack()
		fine = fine and got.size() == 5 and str(got[4]["rarity"]) != "common"
		for c in got:
			seen[c["id"]] = true
			fine = fine and CardDB.is_deckable(c["id"]) and c["rarity"] == CardDB.rarity(c["id"])
	_ok(fine and Profile.data["gold"] == 0, "每包五張、最後一張至少稀有、稀有度正確、扣一百")
	for f in CardDB.faction_ids:
		_ok(CardDB.cards_of(f).any(func(c): return seen.has(c)), "同一種卡包開得出%s的卡" % CardDB.faction_name(f))
	_ok(Profile.open_pack().is_empty(), "金幣不足不能開")
	for cid in Profile.data["collection"]:
		if Profile.owned(cid) > maxi(Profile.own_cap(cid), 0):
			_ok(false, "%s 超過收藏上限" % cid)


# ---------------------------------------------------------------- 角色池

func _pool_rules() -> void:
	var all := HeroPool.heroes(CardDB)
	_ok(all.size() == 15 and all.size() == CardDB.hero_ids.size(), "角色池有全部的英雄")
	_ok(all.all(func(h): return HeroPool.cfg(CardDB)["rarity"].has(h)), "每位英雄都設了稀有度")
	_start("dream")
	Profile.data["gold"] = 150
	_ok(Profile.draw_heroes(1).is_empty() and Profile.data["gold"] == 150, "金幣不足不能抽、不扣錢")
	Profile.data["gold"] = 1000
	var five: Array = Profile.draw_heroes(5)
	_ok(five.size() == 5 and Profile.data["gold"] == 0, "抽五次扣一千")
	_ok(five.any(func(r): return r["new"]), "五次裡至少一位新角色")
	# 從頭抽到齊，重複很多輪：保底從不落空、重複的有補粉塵、到齊就停
	var draws := []
	var bad := []
	for run in 300:
		_start(CardDB.faction_ids[run % 8])
		var since_new := 0
		var since_leg := 0
		var n := 0
		while not Profile.heroes_missing().is_empty():
			Profile.data["gold"] = 200
			var had: Array = Profile.data["heroes"].duplicate()
			var dust := int(Profile.data["dust"])
			var legends_left: bool = Profile.heroes_missing().any(func(h): return HeroPool.rarity(CardDB, h) == "legendary")
			var r: Dictionary = Profile.draw_heroes(1)[0]
			n += 1
			since_new = 0 if r["new"] else since_new + 1
			since_leg = 0 if r["rarity"] == "legendary" else since_leg + 1
			if since_new >= 5 or (legends_left and since_leg >= 10):
				bad.append("保底落空")
			if r["new"] == (r["id"] in had) or not r["id"] in Profile.data["heroes"]:
				bad.append("新舊判斷錯")
			if int(Profile.data["dust"]) - dust != (0 if r["new"] else HeroPool.dust(CardDB, r["rarity"])) or r["dust"] != int(Profile.data["dust"]) - dust:
				bad.append("粉塵不對")
			if r["rarity"] != HeroPool.rarity(CardDB, r["id"]):
				bad.append("稀有度不對")
		draws.append(n)
	_ok(bad.is_empty(), "三百輪抽到齊：%s" % str(bad.slice(0, 5)))
	draws.sort()
	print("抽到齊需要：中位數 %d 次，最少 %d，最多 %d" % [draws[150], draws[0], draws[299]])
	Profile.data["gold"] = 5000
	_ok(Profile.draw_heroes(1).is_empty() and Profile.data["gold"] == 5000, "到齊之後不再收錢")
	Profile.data["heroes"].erase("nightmare")
	Profile.data["hero_pity"] = {"new": 4, "legendary": 9}
	var last: Array = Profile.draw_heroes(5)
	_ok(last.size() == 1 and last[0]["id"] == "nightmare" and Profile.data["gold"] == 4800, "中途到齊：剩下的不抽也不收錢")


## 沒有保底介入時，機率要和標示的一樣
func _pool_odds() -> void:
	var count := {"rare": 0, "epic": 0, "legendary": 0}
	var n := 40000
	for i in n:
		count[HeroPool.draw(CardDB, [], {"new": 0, "legendary": 0}, Profile.rng)["rarity"]] += 1
	var odds: Dictionary = HeroPool.cfg(CardDB)["odds"]
	for r in count:
		_ok(absf(count[r] / float(n) - float(odds[r])) < 0.01, "%s 的機率 %.3f" % [r, count[r] / float(n)])
	_ok(is_equal_approx(float(odds["rare"]) + float(odds["epic"]) + float(odds["legendary"]), 1.0), "機率加起來是一")


## 參考用：抽到新派系的英雄之後，要開幾包才湊得出一副合法的牌（重複的卡化成粉塵拿去合成）
func _economy() -> void:
	for f in CardDB.faction_ids:
		var need := []
		for run in 60:
			Profile.data = Profile.default_data()
			Profile.data["starters"] = [f]
			Profile.data["heroes"] = [CardDB.heroes_of(f)[0]]
			var n := 0
			while _room(f) < DeckRules.DECK_SIZE:
				Profile.data["gold"] = 100
				Profile.open_pack()
				n += 1
				_craft(f)
			need.append(n)
		need.sort()
		print("%s：開 %d 包（最少 %d，最多 %d）湊得出一副牌" % [CardDB.faction_name(f), need[30], need[0], need[59]])
		_ok(need[59] <= 90, "%s：不會卡住組不出牌" % f)          # 八個派系混在同一種卡包裡，約 25～50 包


## 粉塵夠就從最便宜的缺卡開始合成
func _craft(f: String) -> void:
	for i in 20:
		if _room(f) >= DeckRules.DECK_SIZE:
			return
		var can: Array = CardDB.cards_of(f).filter(func(c): return Profile.can_craft(c) and str(CardDB.card(c).get("type", "")) != "quest")
		if can.is_empty():
			return
		can.sort_custom(func(a, b): return Profile.craft_cost(a) < Profile.craft_cost(b))
		if not Profile.craft(can[0]):
			return


## 收藏裡這個派系最多能放進同一副牌的張數
func _room(f: String) -> int:
	var n := 0
	var quest := false
	for cid in CardDB.cards_of(f):
		var k := mini(Profile.owned(cid), CardDB.max_copies(cid))
		if str(CardDB.card(cid).get("type", "")) == "quest":
			quest = quest or k > 0
		else:
			n += k
	return n + (1 if quest else 0)


## 電腦玩家的牌組：入門牌組，聖光的任務每局隨機帶一個
func _computer_decks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var got := {"evangelism": 0, "cure_plague": 0}
	for i in 400:
		var p: Dictionary = NetScript.ai_participant("電腦", "holy", 1, rng)
		var cards := {}
		for c in p["deck"]:
			cards[c] = int(cards.get(c, 0)) + 1
		var deck := {"hero": p["hero"], "cards": cards}
		var quests := DeckRules.quests_in(CardDB, deck)
		if not DeckRules.validate(CardDB, deck).is_empty() or quests.size() != 1:
			_ok(false, "電腦的聖光牌組合法 %s" % str(cards))
			return
		got[quests[0]] += 1
	_ok(got["evangelism"] > 150 and got["cure_plague"] > 150, "兩個任務各一半左右 %s" % str(got))
	_ok(int(DeckRules.starter(CardDB, "holy")["cards"].get("cure_plague", 0)) == 1, "入門牌組本身沒有被改到")
	for f in CardDB.faction_ids:
		if f != "holy":
			_ok(NetScript.ai_participant("電腦", f, 1, rng)["deck"] == DeckRules.expand(DeckRules.starter(CardDB, f)), "%s：電腦還是用入門牌組" % f)

extends Node
## 玩家資料（自動載入單例 Profile）：收藏、角色、牌組、金幣、設定、戰績。存在 user://profile.json。
## 新玩家選一個學派，只領那一副入門牌組和它的英雄；其餘卡牌開卡包抽，其餘英雄從角色池抽。

signal changed

const SAVE_PATH := "user://profile.json"
const DeckRules := preload("res://scripts/core/deck_rules.gd")
const HeroPool := preload("res://scripts/core/hero_pool.gd")
const VERSION := 2                 # 2：英雄要抽才有
const NOW_FREE := {"holy_sword": 30, "blessed_disciple": 30, "silent_disciple": 80}      # 改成開局就在場上的牌：每張換回多少粉塵
const FIRST_FACTIONS := ["elemental", "warlock", "holy", "arcane", "plague"]      # 第一版就有的派系

var data := {}
var save_path := SAVE_PATH
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	load_profile()


## 全新的存檔。還沒選學派：沒有卡、沒有英雄、沒有牌組
func default_data() -> Dictionary:
	return {
		"version": VERSION,
		"name": "法師",
		"gold": int(CardDB.config.get("economy", {}).get("start_gold", 1000)),
		"dust": 0,
		"collection": {},
		"heroes": [],                                       # 擁有的英雄
		"hero_pity": {"new": 0, "legendary": 0},            # 角色池連續幾抽沒有新角色／傳說
		"decks": [],
		"starters": [],                                     # 領過入門牌組的派系
		"selected_deck": 0,
		"settings": {
			"music": 0.55, "sfx": 0.8, "anim_speed": 1.0, "free_build": false,
			"fullscreen": false, "ai_level": 1, "port": 24680,
		},
		"stats": {"games": 0, "wins": 0, "packs": 0, "heroes": 0},
		"story": {},                                        # 章 → {page, done}；won：打贏過的劇情對戰
	}


func needs_starter() -> bool:
	return (data["starters"] as Array).is_empty()


## 開局：領一個派系的入門牌組，連同它用到的卡和英雄
func choose_starter(faction: String) -> void:
	if not needs_starter() or not faction in CardDB.faction_ids:
		return
	var s: Dictionary = DeckRules.starter(CardDB, faction)
	for cid in s["cards"]:
		data["collection"][cid] = maxi(owned(cid), int(s["cards"][cid]))
	data["starters"] = [faction]
	data["heroes"] = [str(s["hero"])]
	data["decks"] = [s]
	data["selected_deck"] = 0
	save_profile()


func load_profile() -> void:
	data = default_data()
	if FileAccess.file_exists(save_path):
		var f := FileAccess.open(save_path, FileAccess.READ)
		var v = JSON.parse_string(f.get_as_text())
		if typeof(v) == TYPE_DICTIONARY:
			for k in v:
				if typeof(data.get(k)) == TYPE_DICTIONARY and typeof(v[k]) == TYPE_DICTIONARY:
					data[k].merge(v[k], true)
				else:
					data[k] = v[k]
			if int(v.get("version", 1)) < 2:
				_upgrade_heroes(v.get("starters", FIRST_FACTIONS))
	_normalize()


## 英雄以前是全部免費的。舊存檔的卡和牌組都留著，入門牌組的英雄和牌組正在用的英雄也留著，其他的改成要抽
func _upgrade_heroes(starters: Array) -> void:
	data["starters"] = starters
	var keep := []
	for f in starters:
		keep.append(str(DeckRules.starter(CardDB, str(f))["hero"]))
	for d in data["decks"]:
		keep.append(str(d.get("hero", "")))
	data["heroes"] = CardDB.hero_ids.filter(func(h): return h in keep)
	data["version"] = VERSION


## 入門牌組調整過配法：存檔裡還是舊配法、沒動過的那幾副換成新的；玩家改過的不碰
func _refresh_starters() -> void:
	var old: Dictionary = CardDB.config.get("old_starter_decks", {})
	for f in old:
		var now: Dictionary = DeckRules.starter(CardDB, f)
		for i in data["decks"].size():
			var d: Dictionary = data["decks"][i]
			if d["name"] != now["name"]:
				continue
			for o in old[f]:
				if d["hero"] == str(o["hero"]) and _same_cards(d["cards"], o["cards"]):
					data["decks"][i] = now
					for k in now["cards"]:             # 新配法要用的牌一併補齊
						data["collection"][k] = maxi(owned(k), int(now["cards"][k]))
					break


## 聖劍和兩個信徒曾經是要抽、要放進牌組的牌，現在開局就在場上：收藏換成粉塵，牌組裡的拿掉
func _retire_cards() -> void:
	for cid in NOW_FREE:
		data["dust"] = int(data["dust"]) + owned(cid) * int(NOW_FREE[cid])
		data["collection"].erase(cid)
		for d in data["decks"]:
			d["cards"].erase(cid)


static func _same_cards(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for k in a:
		if int(a[k]) != int(b.get(k, 0)):
			return false
	return true


func _normalize() -> void:
	var col := {}
	for k in data["collection"]:
		col[str(k)] = int(data["collection"][k])
	data["collection"] = col
	data["heroes"] = CardDB.hero_ids.filter(func(h): return h in data["heroes"])
	for k in data["hero_pity"]:
		data["hero_pity"][k] = int(data["hero_pity"][k])
	var decks := []
	for d in data["decks"]:
		var cards := {}
		for k in d.get("cards", {}):
			cards[str(k)] = int(d["cards"][k])
		decks.append({"name": str(d.get("name", "牌組")), "hero": str(d.get("hero", "")), "cards": cards})
	data["decks"] = decks
	_refresh_starters()
	_retire_cards()
	data["gold"] = int(data["gold"])
	data["dust"] = int(data["dust"])
	data["selected_deck"] = clampi(int(data.get("selected_deck", 0)), 0, maxi(decks.size() - 1, 0))


func save_profile() -> void:
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data, "\t"))
	changed.emit()


func setting(key: String, default = null):
	return data["settings"].get(key, default)


func set_setting(key: String, value) -> void:
	data["settings"][key] = value
	save_profile()


## 故事讀到第幾頁（0 起算）
func story_page(chapter: String) -> int:
	return int(data["story"].get(chapter, {}).get("page", 0))


func story_done(chapter: String) -> bool:
	return bool(data["story"].get(chapter, {}).get("done", false))


func story_mark(chapter: String, page: int, done := false) -> void:
	if story_page(chapter) == page and (story_done(chapter) or not done):
		return
	data["story"][chapter] = {"page": page, "done": done or story_done(chapter)}
	save_profile()


func story_won(battle: String) -> bool:
	return battle in data["story"].get("won", [])


func story_win(battle: String) -> void:
	if not story_won(battle):
		data["story"]["won"] = data["story"].get("won", []) + [battle]
		save_profile()


func player_name() -> String:
	return str(data.get("name", "法師"))


func owned(cid: String) -> int:
	return int(data["collection"].get(cid, 0))


func free_build() -> bool:
	return bool(setting("free_build", false))


func has_hero(hid: String) -> bool:
	return free_build() or hid in data["heroes"]


## 這個派系目前能用的第一位英雄；沒有就回傳空字串
func hero_of(faction: String) -> String:
	for h in CardDB.heroes_of(faction):
		if has_hero(h):
			return h
	return ""


## 這副牌不能出戰的原因（空陣列＝可以出戰）。自由組牌時不檢查收藏與英雄
func deck_errors(deck: Dictionary) -> Array:
	if free_build():
		return DeckRules.validate(CardDB, deck)
	var errs: Array = DeckRules.validate(CardDB, deck, data["collection"])
	var hid := str(deck.get("hero", ""))
	if CardDB.heroes.has(hid) and not has_hero(hid):
		errs.push_front("還沒有英雄「%s」" % CardDB.hero_name(hid))
	return errs


func decks() -> Array:
	return data["decks"]


func selected_deck() -> Dictionary:
	var ds: Array = data["decks"]
	if ds.is_empty():
		return {}
	return ds[clampi(int(data["selected_deck"]), 0, ds.size() - 1)]


func valid_decks() -> Array:
	var out := []
	for i in data["decks"].size():
		var d: Dictionary = data["decks"][i]
		if deck_errors(d).is_empty():
			out.append(i)
	return out


func save_deck(index: int, deck: Dictionary) -> int:
	if index < 0 or index >= data["decks"].size():
		data["decks"].append(deck)
		index = data["decks"].size() - 1
	else:
		data["decks"][index] = deck
	save_profile()
	return index


func delete_deck(index: int) -> void:
	if index >= 0 and index < data["decks"].size():
		data["decks"].remove_at(index)
		data["selected_deck"] = clampi(int(data["selected_deck"]), 0, maxi(data["decks"].size() - 1, 0))
		save_profile()


# ---------------------------------------------------------------- 抽卡

func pack_price() -> int:
	return int(CardDB.config.get("pack", {}).get("price", 100))


func roll_rarity(min_rare := false) -> String:
	var odds: Dictionary = CardDB.config.get("pack", {}).get("odds", {})
	var r := rng.randf()
	var order := ["legendary", "epic", "rare", "common"]
	var acc := 0.0
	for k in order:
		acc += float(odds.get(k, 0.0))
		if r < acc:
			if min_rare and k == "common":
				return "rare"
			return k
	return "rare" if min_rare else "common"


## 開一包卡：回傳 [{"id", "rarity", "new": bool, "dust": int}]；金幣不足回傳空陣列。
## 卡包只有一種：先抽稀有度，再從八個派系所有同稀有度的卡裡抽一張
func open_pack() -> Array:
	if int(data["gold"]) < pack_price():
		return []
	data["gold"] = int(data["gold"]) - pack_price()
	var db = CardDB
	var by_rarity := {}
	for cid in db.card_ids:
		if not db.is_deckable(cid):
			continue
		var r: String = db.rarity(cid)
		if not by_rarity.has(r):
			by_rarity[r] = []
		by_rarity[r].append(cid)
	var size := int(db.config.get("pack", {}).get("size", 5))
	var econ: Dictionary = db.config.get("economy", {})
	var out := []
	for i in size:
		var rar := roll_rarity(i == size - 1)
		var pool: Array = by_rarity.get(rar, by_rarity["common"])
		var cid: String = pool[rng.randi_range(0, pool.size() - 1)]
		var have := owned(cid)
		var cap := own_cap(cid)
		var entry := {"id": cid, "rarity": rar, "new": have == 0, "dust": 0}
		if have >= cap:
			var dust := int(econ.get("dust_refund", {}).get(rar, 5))
			entry["dust"] = dust
			data["dust"] = int(data["dust"]) + dust
		else:
			data["collection"][cid] = have + 1
		out.append(entry)
	data["stats"]["packs"] = int(data["stats"].get("packs", 0)) + 1
	save_profile()
	return out


# ---------------------------------------------------------------- 角色池

func hero_price(count := 1) -> int:
	return HeroPool.price(CardDB) * count


func heroes_missing() -> Array:
	return HeroPool.missing(CardDB, data["heroes"])


## 從角色池抽 count 次：回傳 [{"id", "rarity", "new": bool, "dust": int}]。金幣不夠或已經全部到齊就回傳空陣列
func draw_heroes(count := 1) -> Array:
	if int(data["gold"]) < hero_price(count) or heroes_missing().is_empty():
		return []
	var out := []
	for i in count:
		if heroes_missing().is_empty():                     # 中途就到齊了：剩下的不抽、也不收錢
			break
		data["gold"] = int(data["gold"]) - hero_price()
		var r: Dictionary = HeroPool.draw(CardDB, data["heroes"], data["hero_pity"], rng)
		r["dust"] = 0
		if r["new"]:
			data["heroes"].append(r["id"])
		else:
			r["dust"] = HeroPool.dust(CardDB, r["rarity"])
			data["dust"] = int(data["dust"]) + int(r["dust"])
		out.append(r)
	data["stats"]["heroes"] = int(data["stats"].get("heroes", 0)) + out.size()
	save_profile()
	return out


## 最多收藏幾張：張數不限的卡可以收藏一整副牌的量
func own_cap(cid: String) -> int:
	return 20 if cid in CardDB.UNLIMITED else mini(CardDB.max_copies(cid), 4)


func craft_cost(cid: String) -> int:
	return int(CardDB.config.get("economy", {}).get("craft_cost", {}).get(CardDB.rarity(cid), 30))


func can_craft(cid: String) -> bool:
	return CardDB.is_deckable(cid) and owned(cid) < own_cap(cid) and int(data["dust"]) >= craft_cost(cid)


func craft(cid: String) -> bool:
	if not can_craft(cid):
		return false
	data["dust"] = int(data["dust"]) - craft_cost(cid)
	data["collection"][cid] = owned(cid) + 1
	save_profile()
	return true


func record_game(won: bool) -> int:
	var econ: Dictionary = CardDB.config.get("economy", {})
	var gold := int(econ.get("win_gold", 150)) if won else int(econ.get("lose_gold", 60))
	data["gold"] = int(data["gold"]) + gold
	data["stats"]["games"] = int(data["stats"].get("games", 0)) + 1
	if won:
		data["stats"]["wins"] = int(data["stats"].get("wins", 0)) + 1
	save_profile()
	return gold

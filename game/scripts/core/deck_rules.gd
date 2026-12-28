extends RefCounted
## 牌組規則：20 張、單一派系、每張最多 2 張（兔子 4 張、奧術能量與亡魂碎片不限）；任務整副牌只能選一個。
## 牌組格式：{"name": String, "hero": hero_id, "cards": {card_id: count}}

const DECK_SIZE := 20


static func count(deck: Dictionary) -> int:
	var n := 0
	for k in deck.get("cards", {}):
		n += int(deck["cards"][k])
	return n


## 牌組裡的任務（合法的牌組最多一個）
static func quests_in(db, deck: Dictionary) -> Array:
	var cards: Dictionary = deck.get("cards", {})
	return cards.keys().filter(func(cid): return int(cards[cid]) > 0 and str(db.card(cid).get("type", "")) == "quest")


static func faction_of(db, deck: Dictionary) -> String:
	var hid := str(deck.get("hero", ""))
	if db.heroes.has(hid):
		return str(db.heroes[hid].get("faction", ""))
	return ""


## 回傳錯誤訊息陣列（空陣列 = 合法）。collection 不為 null 時檢查收藏數量。
static func validate(db, deck: Dictionary, collection = null) -> Array:
	var errors := []
	var hid := str(deck.get("hero", ""))
	if not db.heroes.has(hid) or db.heroes[hid].get("faction") == null:
		errors.append("請選擇可出戰的英雄")
		return errors
	var faction := faction_of(db, deck)
	var total := count(deck)
	if total != DECK_SIZE:
		errors.append("牌組需要剛好 %d 張（目前 %d 張）" % [DECK_SIZE, total])
	var cards: Dictionary = deck.get("cards", {})
	for cid in cards:
		var n := int(cards[cid])
		if n <= 0:
			continue
		if not db.is_deckable(cid):
			errors.append("「%s」不能放進牌組" % db.card_name(cid))
			continue
		if db.cards[cid].get("faction") != faction:
			errors.append("「%s」不屬於%s" % [db.card_name(cid), db.faction_name(faction)])
		if n > db.max_copies(cid):
			errors.append("「%s」最多 %d 張" % [db.card_name(cid), db.max_copies(cid)])
		if collection != null and n > int(collection.get(cid, 0)):
			errors.append("「%s」收藏不足（擁有 %d 張）" % [db.card_name(cid), int(collection.get(cid, 0))])
	var quests := quests_in(db, deck)
	if quests.size() > 1:
		errors.append("任務只能選一個（目前有%s）" % "、".join(quests.map(func(q): return "「%s」" % db.card_name(q))))
	return errors


static func expand(deck: Dictionary) -> Array:
	var out := []
	var cards: Dictionary = deck.get("cards", {})
	var keys := cards.keys()
	keys.sort()
	for cid in keys:
		for i in int(cards[cid]):
			out.append(str(cid))
	return out


static func starter(db, faction: String) -> Dictionary:
	var s: Dictionary = db.config.get("starter_decks", {}).get(faction, {})
	var cards := {}
	for k in s.get("cards", {}):
		cards[k] = int(s["cards"][k])
	return {"name": str(s.get("name", db.faction_name(faction))), "hero": str(s.get("hero", "")), "cards": cards}


## 把牌組裡的任務隨機換成同派系的其中一個（電腦用）；沒帶任務的牌組不變
static func shuffle_quest(db, deck: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var has := quests_in(db, deck)
	if has.is_empty():
		return deck
	var all: Array = db.cards_of(faction_of(db, deck)).filter(func(cid): return str(db.card(cid).get("type", "")) == "quest")
	var out := deck.duplicate(true)
	out["cards"].erase(has[0])
	out["cards"][all[rng.randi_range(0, all.size() - 1)]] = 1
	return out


## 隨機產生合法牌組（測試與 AI 用）
static func random_deck(db, faction: String, rng: RandomNumberGenerator, hero := "") -> Dictionary:
	var heroes: Array = db.heroes_of(faction)
	if hero == "":
		hero = heroes[rng.randi_range(0, heroes.size() - 1)]
	var pool: Array = db.cards_of(faction)
	var cards := {}
	var total := 0
	var guard := 0
	while total < DECK_SIZE and guard < 1000:
		guard += 1
		var cid: String = pool[rng.randi_range(0, pool.size() - 1)]
		var limit: int = mini(db.max_copies(cid), 6)
		if int(cards.get(cid, 0)) >= limit:
			continue
		if str(db.card(cid).get("type", "")) == "quest" and not quests_in(db, {"cards": cards}).is_empty():
			continue
		cards[cid] = int(cards.get(cid, 0)) + 1
		total += 1
	return {"name": "隨機%s" % db.faction_name(faction), "hero": hero, "cards": cards}

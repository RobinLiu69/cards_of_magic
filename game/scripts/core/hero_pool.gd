extends RefCounted
## 角色池：和卡包分開的抽獎。機率、價格、保底都在 data/game_config.json 的 hero_pool。
## 只有純計算，不碰存檔：owned 是已擁有的英雄陣列，pity 記錄連續幾抽沒有出現 {"new", "legendary"}。

const ORDER := ["rare", "epic", "legendary"]


static func cfg(db) -> Dictionary:
	return db.config.get("hero_pool", {})


static func price(db) -> int:
	return int(cfg(db).get("price", 200))


static func multi(db) -> int:
	return int(cfg(db).get("multi", 5))


static func rarity(db, hid: String) -> String:
	return str(cfg(db).get("rarity", {}).get(hid, "rare"))


## 池子裡的英雄：每個可出戰的英雄。rar 留空＝全部
static func heroes(db, rar := "") -> Array:
	return db.hero_ids.filter(func(h): return db.heroes[h].get("faction") != null and (rar == "" or rarity(db, h) == rar))


static func missing(db, owned: Array) -> Array:
	return heroes(db).filter(func(h): return not h in owned)


static func dust(db, rar: String) -> int:
	return int(cfg(db).get("dust_refund", {}).get(rar, 60))


## 再抽幾次之內一定會出現：key 是 "new"（新角色）或 "legendary"（還沒有的傳說）
static func within(db, pity: Dictionary, key: String) -> int:
	return maxi(int(cfg(db).get(key + "_within", 5)) - int(pity.get(key, 0)), 1)


static func _roll_rarity(db, rng: RandomNumberGenerator, from: Array) -> String:
	var odds: Dictionary = cfg(db).get("odds", {})
	var total := 0.0
	for r in from:
		total += float(odds.get(r, 0.0))
	var x := rng.randf() * total
	for r in from:
		x -= float(odds.get(r, 0.0))
		if x < 0.0:
			return r
	return from.back()


## 抽一次，並更新 pity。回傳 {"id", "rarity", "new"}；new 時由呼叫的人把英雄加進 owned
static func draw(db, owned: Array, pity: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var pool := heroes(db)
	var left := missing(db, owned)
	var legends := left.filter(func(h): return rarity(db, h) == "legendary")
	if within(db, pity, "legendary") <= 1 and not legends.is_empty():       # 傳說保底給的是還沒有的那幾位，所以也算新角色
		pool = legends
	elif within(db, pity, "new") <= 1 and not left.is_empty():
		pool = left
	var rars := ORDER.filter(func(r): return pool.any(func(h): return rarity(db, h) == r))
	var rar := _roll_rarity(db, rng, rars)
	var pick: Array = pool.filter(func(h): return rarity(db, h) == rar)
	var id: String = pick[rng.randi_range(0, pick.size() - 1)]
	var fresh := not id in owned
	pity["new"] = 0 if fresh else int(pity.get("new", 0)) + 1
	pity["legendary"] = 0 if rar == "legendary" else int(pity.get("legendary", 0)) + 1
	return {"id": id, "rarity": rar, "new": fresh}

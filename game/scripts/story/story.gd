extends RefCounted
## 故事模式的資料查詢：章節、段落、劇情對戰的座位。資料在 data/story.json。

const DeckRules := preload("res://scripts/core/deck_rules.gd")


static func chapters(db) -> Array:
	return db.story.get("chapters", [])


static func battle(db, id: String) -> Dictionary:
	return db.story.get("battles", {}).get(id, {})


## Match.start 的座位陣列：第 0 席是玩家，其餘是電腦
static func seats(db, id: String, ai_level := 1) -> Array:
	var out := []
	for s in battle(db, id)["seats"]:
		var deck := []
		if s.has("starter"):
			deck = DeckRules.expand(DeckRules.starter(db, str(s["starter"])))
		elif s.has("deck"):
			deck = DeckRules.expand({"cards": s["deck"]})
		out.append({"kind": "local" if out.is_empty() else "ai", "name": s["name"], "hero": s["hero"], "deck": deck, "ai_level": ai_level})
	return out


## 劇情規則；一般規則的對戰回傳空字典
static func scenario(db, id: String) -> Dictionary:
	var b := battle(db, id)
	return b if b.has("goal") else {}


## 對戰在章節裡的位置：[章, 頁]
static func where(db, id: String) -> Array:
	var cs := chapters(db)
	for c in cs.size():
		var pages: Array = cs[c]["pages"]
		for p in pages.size():
			if str(pages[p].get("battle", "")) == id:
				return [c, p]
	return [0, 0]


## 對戰之後的第 i 個段落（對戰中播放的過場就是緊接在後面的那幾頁）
static func beat_page(db, id: String, i: int) -> Dictionary:
	var w := where(db, id)
	return chapters(db)[w[0]]["pages"][w[1] + 1 + i]


static func beat_count(db, id: String) -> int:
	return (battle(db, id).get("beats", []) as Array).size()

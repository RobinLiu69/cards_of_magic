extends Node
## 卡牌資料庫（自動載入單例 CardDB）。
## 卡牌設計唯一來源：res://data/cards.json；遊戲設定（稀有度、入門牌組、卡包）：res://data/game_config.json。
## 測試腳本可直接 `preload(...).new()` 使用，不依賴自動載入。

const CARDS_PATH := "res://data/cards.json"
const CONFIG_PATH := "res://data/game_config.json"
const STORY_PATH := "res://data/story.json"

## 不放入牌組的卡（由規則自動提供）
## 千變裝置的五種強化
const MOD_TEXT := {
	"power": "傷害再 +2",
	"shield": "使用時自己獲得 2 點護盾",
	"again": "每回合可以多用一次",
	"burst": "斬殺時，該陣營所有單位受到 1 點傷害",
	"guard": "持有時減傷 1（包含代價）",
}
const MOD_SHORT := {"power": "強擊", "shield": "護盾", "again": "連用", "burst": "爆裂", "guard": "減傷"}
const NOT_DECKABLE := ["holy_sword", "blessed_disciple", "silent_disciple", "scorned_one", "mystic_flower", "morph_device"]

const UNLIMITED := ["arcane_energy", "soul_shard"]       # 張數不限
const RANK_NAMES := {1: "一般亡魂", 2: "高級亡魂", 3: "終極亡魂"}

const FACTION_COLORS := {
	"elemental": Color("a5521c"),
	"warlock": Color("5b2f8a"),
	"holy": Color("9a6d14"),
	"arcane": Color("2750a0"),
	"plague": Color("547324"),
	"trickster": Color("8f2436"),
	"dream": Color("3c4a86"),
	"fallen": Color("2f6b66"),
}
const ELEMENT_COLORS := {
	"fire": Color("b8431a"),
	"water": Color("1f6c98"),
	"wood": Color("47752c"),
	"wind": Color("3f847c"),
	"earth": Color("85592a"),
}
const RARITY_NAMES := {"common": "普通", "rare": "稀有", "epic": "史詩", "legendary": "傳說"}
const RARITY_COLORS := {
	"common": Color("8b8475"),
	"rare": Color("2f7fd0"),
	"epic": Color("8a3fc0"),
	"legendary": Color("d98a14"),
}

var cards := {}
var heroes := {}
var factions := {}
var faction_ids: Array = []
var card_ids: Array = []
var hero_ids: Array = []
var element_names := {}
var type_names := {}
var config := {}
var story := {}                  # 故事模式：章節、劇情對戰
var story_cards := {}            # 只在故事裡出場的英雄與卡牌：不進收藏、不能組牌，也不影響連線的資料比對
var story_heroes := {}
var loaded := false


func _init() -> void:
	load_all()


func load_all() -> void:
	if loaded:
		return
	var data: Dictionary = _read_json(CARDS_PATH)
	type_names = data.get("types", {})
	element_names = data.get("elements", {})
	for f in data.get("factions", []):
		factions[f["id"]] = f
		faction_ids.append(f["id"])
	for h in data.get("heroes", []):
		heroes[h["id"]] = h
		hero_ids.append(h["id"])
	for c in data.get("cards", []):
		cards[c["id"]] = c
		card_ids.append(c["id"])
	config = _read_json(CONFIG_PATH)
	story = _read_json(STORY_PATH)
	for h in story.get("heroes", []):
		story_heroes[h["id"]] = h
	for c in story.get("cards", []):
		story_cards[c["id"]] = c
	loaded = true


func _read_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("無法讀取 %s" % path)
		return {}
	var v = JSON.parse_string(f.get_as_text())
	if typeof(v) != TYPE_DICTIONARY:
		push_error("%s 不是有效的 JSON 物件" % path)
		return {}
	return v


func card(id: String) -> Dictionary:
	if cards.has(id):
		return cards[id]
	if heroes.has(id):
		return heroes[id]
	return story_heroes.get(id, story_cards.get(id, {}))


func is_hero(id: String) -> bool:
	return heroes.has(id) or story_heroes.has(id)


func card_name(id: String) -> String:
	return str(card(id).get("name", id))


func faction_name(id: String) -> String:
	return str(factions.get(id, {}).get("name", id))


func hero_name(id: String) -> String:
	return str(card(id).get("name", id)) if is_hero(id) else id


func faction_color(id) -> Color:
	return FACTION_COLORS.get(id, Color("6f675c"))


func card_color(id: String) -> Color:
	var d := card(id)
	if d.has("element"):
		return ELEMENT_COLORS.get(d["element"], Color.WHITE)
	return faction_color(d.get("faction", ""))


func is_deckable(id: String) -> bool:
	return cards.has(id) and not (id in NOT_DECKABLE)


func max_copies(id: String) -> int:
	if id in UNLIMITED:
		return 99
	if id == "rabbit":
		return 4
	if card(id).get("type", "") == "quest":
		return 1
	return 2


func rarity(id: String) -> String:
	return str(config.get("rarity", {}).get(id, "common"))


func heroes_of(faction: String) -> Array:
	var res := []
	for hid in hero_ids:
		if heroes[hid].get("faction") == faction:
			res.append(hid)
	return res


func cards_of(faction: String, deckable_only := true) -> Array:
	var res := []
	for cid in card_ids:
		if cards[cid].get("faction") != faction:
			continue
		if deckable_only and not is_deckable(cid):
			continue
		res.append(cid)
	return res


func stat_text(id: String) -> String:
	var d := card(id)
	if d.get("type") == "summon":
		return "%d/%d" % [int(d.get("health", 0)), int(d.get("attack", 0))]
	return ""


func full_text(id: String) -> String:
	var d := card(id)
	var t := str(d.get("text", ""))
	if d.get("type") == "quest":
		var lines := []
		if t != "":
			lines.append(t)
		var i := 1
		for s in d.get("stages", []):
			lines.append("%d. %s → %s" % [i, s.get("condition", ""), s.get("reward", "")])
			i += 1
		return "\n".join(lines)
	return t

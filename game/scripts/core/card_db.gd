extends Node
## 卡牌資料庫（自動載入單例 CardDB）。
## 卡牌設計唯一來源：res://data/cards.json；遊戲設定（稀有度、入門牌組、卡包）：res://data/game_config.json。
## 測試腳本可直接 `preload(...).new()` 使用，不依賴自動載入。

const CARDS_PATH := "res://data/cards.json"
const CONFIG_PATH := "res://data/game_config.json"

## 不放入牌組的卡（由規則自動提供）
const NOT_DECKABLE := ["holy_sword", "blessed_disciple", "silent_disciple"]

const FACTION_COLORS := {
	"elemental": Color(0.95, 0.55, 0.2),
	"warlock": Color(0.62, 0.25, 0.85),
	"holy": Color(1.0, 0.86, 0.45),
	"arcane": Color(0.35, 0.55, 1.0),
	"plague": Color(0.45, 0.8, 0.3),
}
const ELEMENT_COLORS := {
	"fire": Color(1.0, 0.42, 0.12),
	"water": Color(0.25, 0.6, 1.0),
	"wood": Color(0.35, 0.85, 0.35),
	"wind": Color(0.7, 0.95, 0.9),
	"earth": Color(0.72, 0.55, 0.32),
}
const RARITY_NAMES := {"common": "普通", "rare": "稀有", "epic": "史詩", "legendary": "傳說"}
const RARITY_COLORS := {
	"common": Color(0.78, 0.78, 0.8),
	"rare": Color(0.3, 0.6, 1.0),
	"epic": Color(0.75, 0.35, 1.0),
	"legendary": Color(1.0, 0.68, 0.15),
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
	return heroes.get(id, {})


func card_name(id: String) -> String:
	return str(card(id).get("name", id))


func faction_name(id: String) -> String:
	return str(factions.get(id, {}).get("name", id))


func hero_name(id: String) -> String:
	return str(heroes.get(id, {}).get("name", id))


func faction_color(id) -> Color:
	return FACTION_COLORS.get(id, Color(0.7, 0.7, 0.7))


func card_color(id: String) -> Color:
	var d := card(id)
	if d.has("element"):
		return ELEMENT_COLORS.get(d["element"], Color.WHITE)
	return faction_color(d.get("faction", ""))


func is_deckable(id: String) -> bool:
	return cards.has(id) and not (id in NOT_DECKABLE)


func max_copies(id: String) -> int:
	if id == "arcane_energy":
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

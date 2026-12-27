extends "res://scripts/ui/screens/screen_base.gd"
## 單人對戰設定：牌組、對手數量、派系與難度。

const NetScript := preload("res://scripts/net/network.gd")

## 對戰方式：[名稱, 對手（含隊友）人數, 分兩隊, 說明]
const MODES := [
	["1 對 1", 1, false, "打倒對手就獲勝。"],
	["三人混戰", 2, false, "各自為戰，最後存活的英雄獲勝。瘟疫會往右邊的玩家傳遞。"],
	["四人混戰", 3, false, "1 對 1 對 1 對 1，各自為戰，最後存活的英雄獲勝。瘟疫會往右邊的玩家傳遞。"],
	["2 對 2", 3, true, "兩隊輪流行動，對手兩人都倒下才算獲勝。自己先倒下，隊友打贏也算贏。"],
]

var opponents: Array = []        # [{"faction": "", "level": 1}]，依座位順序；2 對 2 時第二位是隊友
var mode := 0
var opp_box: VBoxContainer
var start_btn: Button
var error_label: Label
var hint: Label


func open(_args := {}) -> void:
	frame("單人對戰")
	var lv := int(Profile.setting("ai_level", 1))
	var saved = Profile.setting("solo_opponents", [])
	opponents = []
	if typeof(saved) == TYPE_ARRAY:
		for o in saved.slice(0, 3):
			opponents.append({"faction": str(o.get("faction", "")), "level": clampi(int(o.get("level", lv)), 0, 1)})
	if opponents.is_empty():
		opponents = [{"faction": "", "level": lv}]
	mode = [0, 1, 3 if bool(Profile.setting("solo_duo", true)) else 2][opponents.size() - 1]
	var h := UiTheme.hbox(20)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(h)
	var left := section("我的牌組")
	h.add_child(left.get_meta("panel"))
	deck_picker(left, _refresh)
	var right := section("對戰方式")
	h.add_child(right.get_meta("panel"))
	right.add_child(toggle_row(MODES.map(func(m): return m[0]), mode, _set_mode, 20, 118))
	opp_box = UiTheme.vbox(12)
	opp_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(opp_box)
	hint = dim_label("", 16)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(hint)
	error_label = UiTheme.label("", 17, UiTheme.DANGER, 600)
	right.add_child(error_label)
	start_btn = UiTheme.brass(UiTheme.button("開始對戰", 28, 0, 70))
	start_btn.pressed.connect(_start)
	right.add_child(start_btn)
	_build_opponents()
	_refresh()


func _set_mode(i: int) -> void:
	mode = i
	while opponents.size() > MODES[i][1]:
		opponents.pop_back()
	while opponents.size() < MODES[i][1]:
		opponents.append({"faction": "", "level": int(Profile.setting("ai_level", 1))})
	_build_opponents()


func _build_opponents() -> void:
	for c in opp_box.get_children():
		opp_box.remove_child(c)
		c.queue_free()
	var duo: bool = MODES[mode][2]
	hint.text = MODES[mode][3]
	for i in ([1, 0, 2] if duo else range(opponents.size())):
		var o: Dictionary = opponents[i]
		var row := UiTheme.hbox(12)
		opp_box.add_child(row)
		var nl := UiTheme.label("隊友" if duo and i == 1 else ("對手 %d" % (1 if i == 0 else 2) if duo else "電腦 %d" % (i + 1)), 21, UiTheme.HEAD if duo and i == 1 else UiTheme.TEXT, 700)
		nl.custom_minimum_size = Vector2(90, 0)
		row.add_child(nl)
		var fo := OptionButton.new()
		fo.focus_mode = Control.FOCUS_NONE
		fo.add_item("隨機派系")
		for f in CardDB.faction_ids:
			fo.add_item(CardDB.faction_name(f))
		fo.selected = maxi(CardDB.faction_ids.find(o["faction"]) + 1, 0)
		fo.custom_minimum_size = Vector2(190, 46)
		fo.item_selected.connect(func(k): o["faction"] = "" if k == 0 else CardDB.faction_ids[k - 1])
		row.add_child(fo)
		row.add_child(toggle_row(["簡單", "普通"], int(o["level"]), func(k):
			o["level"] = k
			Profile.set_setting("ai_level", k), 18, 80))


func _refresh() -> void:
	var err := selected_deck_error()
	error_label.text = "" if err == "" else "選擇的牌組不能出戰：%s" % err
	start_btn.disabled = err != ""


func _start() -> void:
	Profile.data["settings"]["solo_duo"] = mode != 2
	Profile.set_setting("solo_opponents", opponents.duplicate(true))
	var d: Dictionary = Profile.selected_deck()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var seats := [{"kind": "local", "name": Profile.player_name(), "hero": d["hero"], "deck": DeckRules.expand(d)}]
	for i in opponents.size():
		seats.append(NetScript.ai_participant("電腦 %d" % (i + 1), str(opponents[i]["faction"]), int(opponents[i]["level"]), rng))
	main.start_local(seats, MODES[mode][2])

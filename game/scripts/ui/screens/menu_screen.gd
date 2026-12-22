extends "res://scripts/ui/screens/screen_base.gd"
## 主選單。

const ITEMS := [
	["單人對戰", "solo", "和 1～3 位電腦對手對戰"],
	["連線對戰", "online", "開房或加入朋友的房間，2～4 人"],
	["牌組", "decks", "建立與編輯 20 張的牌組"],
	["抽卡", "shop", "用金幣開卡包"],
	["收藏與圖鑑", "collection", "查看所有卡牌、合成與英雄故事"],
	["規則說明", "help", "回合流程與名詞"],
	["設定", "settings", "名稱、音量、動畫速度"],
]


func open(_args := {}) -> void:
	var grad := TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(0.03, 0.02, 0.07, 0.92))
	g.set_color(1, Color(0.03, 0.02, 0.07, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_to = Vector2(1, 0)
	grad.texture = gt
	grad.anchor_right = 0.62
	grad.anchor_bottom = 1.0
	grad.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(grad)

	var v := UiTheme.vbox(10)
	v.anchor_bottom = 1.0
	v.offset_left = 76
	v.offset_right = 520
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(v)
	v.add_child(UiTheme.title("魔法卡牌對戰", 66))
	v.add_child(UiTheme.label("Cards of Magic", 24, UiTheme.TEXT_DIM, 600, true))
	v.add_child(UiTheme.spacer(0, 14))
	for it in ITEMS:
		var b := UiTheme.button(it[0], 23, 330, 54)
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.tooltip_text = it[2]
		var target: String = it[1]
		b.pressed.connect(func(): main.show_screen(target))
		v.add_child(b)
	var quit := UiTheme.button("離開遊戲", 20, 330, 46)
	quit.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	quit.pressed.connect(func(): get_tree().quit())
	v.add_child(quit)

	var p := UiTheme.panel(Color(0.07, 0.05, 0.13, 0.86))
	p.anchor_left = 1.0
	p.anchor_right = 1.0
	p.offset_left = -396
	p.offset_right = -28
	p.offset_top = 26
	add_child(p)
	var pv := UiTheme.vbox(4)
	p.add_child(pv)
	pv.add_child(UiTheme.label(Profile.player_name(), 26, UiTheme.GOLD_BRIGHT, 800, true))
	pv.add_child(UiTheme.label("金幣 %d　　粉塵 %d" % [int(Profile.data["gold"]), int(Profile.data["dust"])], 18, UiTheme.TEXT, 600))
	var st: Dictionary = Profile.data["stats"]
	pv.add_child(dim_label("對戰 %d 場　勝利 %d 場" % [int(st.get("games", 0)), int(st.get("wins", 0))]))
	var d: Dictionary = Profile.selected_deck()
	if not d.is_empty():
		pv.add_child(UiTheme.spacer(0, 4))
		var tile = DeckTile.new()
		tile.setup(d, int(Profile.data["selected_deck"]))
		tile.custom_minimum_size.x = 330
		tile.pressed.connect(func(_i): main.show_screen("decks"))
		pv.add_child(tile)


func go_back() -> void:
	pass

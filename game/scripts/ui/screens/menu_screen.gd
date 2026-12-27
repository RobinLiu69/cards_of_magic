extends "res://scripts/ui/screens/screen_base.gd"
## 主選單。

const NUM := ["一", "二", "三", "四", "五", "六", "七", "八", "九"]
const ITEMS := [
	["故事模式", "story", "萊茵在魔法學院的日子"],
	["單人對戰", "solo", "和一至三位電腦對手較量"],
	["連線對戰", "online", "開房或加入朋友，二至四人"],
	["牌組", "decks", "編寫自己的二十張咒文"],
	["抽卡", "shop", "拆開一本封好的課本"],
	["角色召喚", "summon", "請英雄從書頁裡走出來"],
	["收藏與圖鑑", "collection", "所有卡牌與英雄的故事"],
	["規則說明", "help", "回合流程與名詞解釋"],
	["設定", "settings", "名稱、音量與動畫速度"],
]


## 主選單是《基礎魔導概論》的目錄頁
func open(_args := {}) -> void:
	var grad := TextureRect.new()
	var g := Gradient.new()
	g.set_color(0, Color(UiTheme.PAPER, 0.98))
	g.set_color(1, Color(UiTheme.PAPER, 0.0))
	g.add_point(0.52, Color(UiTheme.PAPER, 0.90))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_to = Vector2(1, 0)
	grad.texture = gt
	grad.anchor_right = 0.58
	grad.anchor_bottom = 1.0
	grad.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(grad)

	var v := UiTheme.vbox(0)
	v.anchor_bottom = 1.0
	v.offset_left = 74
	v.offset_right = 600
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(v)
	var head := UiTheme.hbox(18)
	v.add_child(head)
	var crest := TextureRect.new()
	crest.texture = preload("res://assets/textures/crest_ink.png")
	crest.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	crest.custom_minimum_size = Vector2(112, 112)
	head.add_child(crest)
	var hv := UiTheme.vbox(0)
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(hv)
	hv.add_child(UiTheme.label("魔法卡牌對戰", 56, UiTheme.HEAD, 900, true))
	hv.add_child(UiTheme.label("Cards of Magic　基礎魔導概論", 20, UiTheme.TEXT_DIM, 600))
	v.add_child(UiTheme.spacer(0, 12))
	v.add_child(_rule())
	var contents := UiTheme.label("目　錄", 22, UiTheme.TEXT, 700, true)
	contents.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(contents)
	v.add_child(_rule())
	v.add_child(UiTheme.spacer(0, 6))
	for i in ITEMS.size():
		var it: Array = ITEMS[i]
		var target: String = it[1]
		v.add_child(_entry("第%s章" % NUM[i], it[0], it[2], func(): main.show_screen(target)))
	v.add_child(_entry("", "離開遊戲", "闔上課本", func(): get_tree().quit()))

	var p := UiTheme.panel()
	p.anchor_left = 1.0
	p.anchor_right = 1.0
	p.offset_left = -396
	p.offset_right = -28
	p.offset_top = 24
	add_child(p)
	var pv := UiTheme.vbox(4)
	p.add_child(pv)
	pv.add_child(UiTheme.label(Profile.player_name(), 26, UiTheme.HEAD, 800, true))
	pv.add_child(UiTheme.label("金幣 %d　　粉塵 %d" % [int(Profile.data["gold"]), int(Profile.data["dust"])], 18, UiTheme.TEXT, 600))
	var st: Dictionary = Profile.data["stats"]
	pv.add_child(dim_label("對戰 %d 場　勝利 %d 場　英雄 %d 位" % [int(st.get("games", 0)), int(st.get("wins", 0)), (Profile.data["heroes"] as Array).size()]))
	var d: Dictionary = Profile.selected_deck()
	if not d.is_empty():
		pv.add_child(UiTheme.spacer(0, 4))
		var tile = DeckTile.new()
		tile.setup(d, int(Profile.data["selected_deck"]))
		tile.custom_minimum_size.x = 316
		tile.pressed.connect(func(_i): main.show_screen("decks"))
		pv.add_child(tile)
	if Net.can_return():
		pv.add_child(UiTheme.spacer(0, 6))
		pv.add_child(UiTheme.label("還沒打完的對戰", 20, UiTheme.HEAD, 700, true))
		pv.add_child(return_row(func(): main.show_screen("menu")))


func _rule() -> Control:
	var c := Panel.new()
	c.custom_minimum_size = Vector2(0, 5)
	var s := UiTheme.box(Color(0, 0, 0, 0), UiTheme.TEXT, 0, 0)
	s.border_width_top = 2
	s.border_width_bottom = 1
	s.draw_center = false
	c.add_theme_stylebox_override("panel", s)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## 目錄的一行：章次、章名、點線、說明；滑過時底色染上一抹水彩
func _entry(no: String, text: String, note: String, go: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(526, 50)
	b.set_meta("title", text)
	b.tooltip_text = note
	b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	var hv := UiTheme.box(Color(UiTheme.MANA, 0.20), UiTheme.HEAD, 0, 2)
	hv.border_width_left = 5
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_stylebox_override("pressed", hv)
	var h := UiTheme.hbox(12)
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 14
	h.offset_right = -10
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var n := UiTheme.label(no, 19, UiTheme.TEXT_DIM, 600)
	n.custom_minimum_size = Vector2(66, 0)
	var t := UiTheme.label(text, 28, UiTheme.HEAD, 800, true)
	var dots := UiTheme.label("・".repeat(24), 13, Color(UiTheme.TEXT_DIM, 0.55), 500)
	dots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dots.clip_text = true
	var m := UiTheme.label(note, 17, UiTheme.TEXT, 500)
	for l in [n, t, dots, m]:
		l.size_flags_vertical = Control.SIZE_FILL
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(l)
	b.pressed.connect(go)
	return b


func go_back() -> void:
	pass

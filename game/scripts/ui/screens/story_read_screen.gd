extends "res://scripts/ui/screens/screen_base.gd"
## 閱讀故事：上面是 3D 場景，下面是文字。遇到對戰就停下來，可以打，也可以只看故事。

const Story := preload("res://scripts/story/story.gd")
const Stage := preload("res://scripts/story/story_stage.gd")
const StoryPanel := preload("res://scripts/story/story_panel.gd")

var stage
var panel
var card: Control = null           # 對戰說明或章末
var chapter := 0
var page := 0
var pages: Array = []
var _last_shot := ""


func open(args := {}) -> void:
	back_to = "story"
	stage = Stage.new()
	add_child(stage)
	var veil := ColorRect.new()
	veil.color = Color(UiTheme.PAPER, 0.0)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)
	stage.veil = veil
	chapter = int(args.get("chapter", 0))
	var c: Dictionary = Story.chapters(CardDB)[chapter]
	pages = c["pages"]
	panel = StoryPanel.new()
	add_child(panel)
	panel.setup("%s　%s" % [c["no"], c["title"]])
	panel.advance.connect(func(): turn_to(page + 1))
	panel.back.connect(func(): turn_to(page - 1))
	panel.leave.connect(go_back)
	turn_to(int(args.get("page", 0)))


func turn_to(n: int) -> void:
	if n < 0:
		return
	var backwards := n < page
	page = n
	if card != null:
		card.queue_free()
		card = null
	var c: Dictionary = Story.chapters(CardDB)[chapter]
	if page >= pages.size():
		Profile.story_mark(str(c["id"]), 0, true)
		_stage_for(pages.size() - 1)
		_end_card(c)
		return
	Profile.story_mark(str(c["id"]), page)
	var p: Dictionary = pages[page]
	panel.back_button.disabled = page == 0
	if p.has("battle"):
		_stage_for(page)
		_battle_card(str(p["battle"]))
		return
	panel.visible = true
	panel.show_text(str(p["text"]), str(p.get("head", "")), "第 %d 頁，共 %d 頁" % [page + 1, pages.size()])
	_last_shot = str(p["shot"])
	stage.show_shot(_last_shot, backwards)


## 對戰頁與章末沒有自己的分鏡：停在前一段的畫面（從對戰回來時才需要重新搭）
func _stage_for(n: int) -> void:
	if _last_shot != "":
		return
	while n >= 0 and not pages[n].has("shot"):
		n -= 1
	if n >= 0:
		_last_shot = str(pages[n]["shot"])
		stage.show_shot(_last_shot, true)


func _card_box(title_text: String) -> VBoxContainer:
	panel.visible = false
	card = Control.new()
	card.set_anchors_preset(Control.PRESET_FULL_RECT)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(card)
	var p := UiTheme.panel()
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.anchor_top = 1.0
	p.anchor_bottom = 1.0
	p.offset_left = -430
	p.offset_right = 430
	p.offset_bottom = -26
	p.offset_top = -26
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	card.add_child(p)
	var v := UiTheme.vbox(10)
	p.add_child(v)
	var t := UiTheme.label(title_text, 34, UiTheme.HEAD, 900, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	card.modulate.a = 0.0
	card.create_tween().tween_property(card, "modulate:a", 1.0, 0.25)
	return v


func _line(v: Control, text: String, size: int, color: Color, weight := 500) -> void:
	var l := UiTheme.label(UiTheme.wrap_cjk(text, UiTheme.font(weight), size, 760), size, color, weight)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)


func _buttons(v: Control, list: Array) -> void:
	var h := UiTheme.hbox(14)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)
	for i in list.size():
		var b := UiTheme.button(str(list[i][0]), 21, 190, 54)
		if i == 0:
			UiTheme.brass(b)
		b.pressed.connect(list[i][1])
		h.add_child(b)


func _battle_card(id: String) -> void:
	var b := Story.battle(CardDB, id)
	var v := _card_box(str(b["title"]))
	_line(v, "目標：" + str(b["goal_text"]), 23, UiTheme.TEXT, 700)
	_line(v, str(b["note"]), 20, UiTheme.TEXT_DIM)
	_buttons(v, [["開始對戰", func(): main.start_story(id)], ["只看故事", func(): turn_to(page + 1)], ["上一頁", func(): turn_to(page - 1)], ["離開", go_back]])


func _end_card(c: Dictionary) -> void:
	var v := _card_box("%s　完" % c["no"])
	var all := Story.chapters(CardDB)
	if chapter + 1 < all.size():
		var n := chapter + 1
		_buttons(v, [["%s　%s" % [all[n]["no"], all[n]["title"]], func(): main.show_screen("story_read", {"chapter": n, "page": 0})], ["返回章節", go_back]])
	else:
		_line(v, "故事目前到這裡。", 22, UiTheme.TEXT)
		_buttons(v, [["返回章節", go_back]])

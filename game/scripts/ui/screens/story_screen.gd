extends "res://scripts/ui/screens/screen_base.gd"
## 故事模式：選章節。每一章都能從頭閱讀、接著上次的地方，或只重打章節裡的對戰。

const Story := preload("res://scripts/story/story.gd")
const PIC := "res://assets/story/%s.webp"


func open(_args := {}) -> void:
	frame("故事模式", 0.62)
	var row := UiTheme.hbox(24)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(row)
	var list := Story.chapters(CardDB)
	for i in list.size():
		_chapter(row, i, list[i])


func _chapter(row: Control, i: int, c: Dictionary) -> void:
	var v := section("")
	row.add_child(v.get_meta("panel"))
	var id := str(c["id"])
	var pic := TextureRect.new()
	if ResourceLoader.exists(PIC % id):
		pic.texture = load(PIC % id)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.custom_minimum_size = Vector2(0, 246)
	pic.clip_contents = true
	v.add_child(pic)
	var rim := Panel.new()                                 # 銅版插圖的框線
	rim.set_anchors_preset(Control.PRESET_FULL_RECT)
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := UiTheme.box(Color(0, 0, 0, 0), UiTheme.TEXT, 2, 0)
	sb.draw_center = false
	rim.add_theme_stylebox_override("panel", sb)
	pic.add_child(rim)
	var t := UiTheme.label("%s　%s" % [c["no"], c["title"]], 32, UiTheme.HEAD, 900, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var total: int = c["pages"].size()
	var page := Profile.story_page(id)
	var done := Profile.story_done(id)
	var st := dim_label("已讀完" if done else ("讀到第 %d 頁，共 %d 頁" % [page + 1, total] if page > 0 else "共 %d 頁" % total), 18)
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(st)
	v.add_child(UiTheme.spacer(0, 2))
	if page > 0:
		var go_on := UiTheme.brass(UiTheme.button("繼續閱讀", 22, 0, 54))
		go_on.pressed.connect(func(): main.show_screen("story_read", {"chapter": i, "page": page}))
		v.add_child(go_on)
	var start := UiTheme.button("從頭閱讀", 22, 0, 54)
	if page == 0:
		UiTheme.brass(start)
	start.pressed.connect(func(): main.show_screen("story_read", {"chapter": i, "page": 0}))
	v.add_child(start)
	v.add_child(UiTheme.spacer(0, 4))
	v.add_child(UiTheme.label("這一章的對戰", 19, UiTheme.HEAD, 700, true))
	for p in c["pages"]:
		if not p.has("battle"):
			continue
		var bid := str(p["battle"])
		var b := UiTheme.button("%s%s" % [Story.battle(CardDB, bid)["title"], "　✓" if Profile.story_won(bid) else ""], 19, 0, 46)
		b.tooltip_text = str(Story.battle(CardDB, bid)["goal_text"])
		b.pressed.connect(func(): main.start_story(bid))
		v.add_child(b)

extends Control
## 卡面測試：排出指定卡牌並截圖。用法：-- --shots=資料夾 --ids=fireball,rabbit
const CardView := preload("res://scripts/ui/card_view.gd")
const UiTheme := preload("res://scripts/ui/ui_theme.gd")
func _ready() -> void:
	var opts := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			opts[a.substr(2, a.find("=") - 2)] = a.substr(a.find("=") + 1)
	theme = UiTheme.build()
	var bg := ColorRect.new()
	bg.color = UiTheme.PAPER
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var ids: Array = Array(str(opts.get("ids", "")).split(",", false))
	if ids.is_empty():
		ids = CardDB.card_ids + CardDB.hero_ids
	var per_page := 24
	var page := 0
	while page * per_page < ids.size():
		var grid := GridContainer.new()
		grid.columns = 8
		grid.position = Vector2(6, 8)
		grid.add_theme_constant_override("h_separation", 8)
		add_child(grid)
		for id in ids.slice(page * per_page, (page + 1) * per_page):
			var cv = CardView.new()
			cv.setup(id, 0.95)
			grid.add_child(cv)
		var t0 := Time.get_ticks_msec()
		await get_tree().create_timer(0.3).timeout
		while (Portraits.busy or not Portraits.queue.is_empty()) and Time.get_ticks_msec() - t0 < 60000:
			await get_tree().process_frame
		await get_tree().create_timer(0.2).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/cards_%d.png" % [opts.get("shots", "user://"), page])
		grid.queue_free()
		page += 1
	get_tree().quit()

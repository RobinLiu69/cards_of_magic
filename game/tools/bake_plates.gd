extends Node
## 把每張卡牌與英雄的插圖拍成 assets/plates/*.webp。需要在有畫面的環境用 Forward+ 執行：
##   godot --path game tools/bake_plates.tscn -- [--ids=a,b] [--part=1/2]
const Stage := preload("res://scripts/ui/plate_stage.gd")
const FINAL := Vector2i(528, 336)


func _ready() -> void:
	var ids: Array = CardDB.card_ids.duplicate() + CardDB.hero_ids.duplicate()
	var out := "res://assets/plates"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ids="):
			ids = Array(a.get_slice("=", 1).split(","))
		elif a.begins_with("--out="):
			out = a.get_slice("=", 1)
		elif a.begins_with("--part="):
			var k := int(a.get_slice("=", 1).get_slice("/", 0))
			var n := int(a.get_slice("=", 1).get_slice("/", 1))
			var pick := []
			for i in ids.size():
				if i % n == k - 1:
					pick.append(ids[i])
			ids = pick
	var st := Stage.new()
	add_child(st)
	st.setup(FINAL * 2)
	for id in ids:
		var img: Image = await st.shoot(str(id))
		img.convert(Image.FORMAT_RGB8)
		img.resize(FINAL.x, FINAL.y, Image.INTERPOLATE_LANCZOS)
		var err := img.save_webp("%s/%s.webp" % [out, id], true, 0.9)
		print(id, " ", "ok" if err == OK else "失敗 %d" % err)
	get_tree().quit()

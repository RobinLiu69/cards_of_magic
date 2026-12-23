extends Node
## 卡圖來源（自動載入單例 Portraits）：優先用預先拍好的課本插圖 assets/plates/<id>.webp；
## 沒有圖檔的卡牌（例如剛加入的新卡）才在離屏視窗即時拍一張。無畫面模式下不即時拍。

signal portrait_ready(id: String, tex: Texture2D)

const PlateStage := preload("res://scripts/ui/plate_stage.gd")
const PATH := "res://assets/plates/%s.webp"

var cache := {}
var queue: Array = []
var busy := false
var enabled := true
var stage


func _ready() -> void:
	enabled = DisplayServer.get_name() != "headless"


## 有圖就直接回傳；要現拍時先回傳 null，拍好後發出 portrait_ready
func get_portrait(id: String) -> Texture2D:
	if cache.has(id):
		return cache[id]
	if ResourceLoader.exists(PATH % id):
		cache[id] = load(PATH % id)
		return cache[id]
	if enabled and not (id in queue):
		queue.append(id)
		if not busy:
			_work.call_deferred()
	return null


func _work() -> void:
	if busy:
		return
	busy = true
	if stage == null:
		stage = PlateStage.new()
		add_child(stage)
		stage.setup(Vector2i(528, 336))
	while not queue.is_empty():
		var id: String = queue.pop_front()
		var img: Image = await stage.shoot(id)
		if img != null and not img.is_empty():
			img.generate_mipmaps()
			cache[id] = ImageTexture.create_from_image(img)
			portrait_ready.emit(id, cache[id])
	busy = false

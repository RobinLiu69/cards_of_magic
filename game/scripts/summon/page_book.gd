extends Node3D
## 攤開的大課本會翻的那幾頁。左右各有一張躺平的書頁，翻頁時從紙堆裡掀起一張，落到另一邊。
## turn_page() 翻一頁；rate_goal 設成每秒幾頁就會一直翻；show_spread() 在跨頁上畫出發光的大插圖。
## 座標：書溝在 x = 0，讀者在 +z。

signal landed                        # 最後一頁落定

const PAGE := preload("res://shaders/book_page.gdshader")
const MARK := preload("res://assets/textures/ui_star.png")
const COLS := 26
const ROWS := 8

var library: Array = []              # 可以印在書頁上的插圖：[{"tex": Texture2D, "tone": 0~1}]
var rate_goal := 0.0
var rate := 0.0                      # 現在每秒翻幾頁
var speed := 1.0
var heat := 0.0
var _heat_goal := 0.0
var _left: MeshInstance3D
var _right: MeshInstance3D
var _right_art := {}
var _air: Array = []                 # 正在半空中的書頁，先翻的在前面
var _pool: Array = []
var _due := 0.0
var _order: Array = []
var _spread := 0.0
var _spread_tw: Tween = null
var _spread_color := Color.WHITE
var _mesh: ArrayMesh
var _silent := 0.0


func _ready() -> void:
	_mesh = _grid()
	_left = _sheet(1.0)
	_right = _sheet(0.0)
	fill()


## 換一批插圖，左右兩頁馬上換掉
func fill() -> void:
	_order.clear()
	_right_art = _next_art()
	_print(_right, "a", _right_art)
	_print(_left, "b", _next_art())


static func _grid() -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for y in ROWS + 1:
		for x in COLS + 1:
			var q := Vector2(float(x) / COLS, float(y) / ROWS)
			v.append(Vector3(q.x * 1.88, 0.2, q.y * 2.726 - 1.363))
			n.append(Vector3.UP)
			uv.append(q)
	for y in ROWS:
		for x in COLS:
			var a := y * (COLS + 1) + x
			idx.append_array([a, a + 1, a + COLS + 1, a + 1, a + COLS + 2, a + COLS + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.custom_aabb = AABB(Vector3(-2.1, -0.1, -1.5), Vector3(4.2, 2.4, 3.0))
	return m


func _sheet(turn: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	var m := ShaderMaterial.new()
	m.shader = PAGE
	m.set_shader_parameter("turn", turn)
	m.set_shader_parameter("lift", 0.004)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## 下一頁印什麼：插圖輪流出現，中間夾幾頁文字和圖解
func _next_art() -> Dictionary:
	var a := {"kind": 1.0, "seed": randf() * 90.0, "tex": null, "tone": 0.0}
	var r := randf()
	if r < 0.68 and not library.is_empty():
		if _order.is_empty():
			_order = range(library.size())
			_order.shuffle()
		var pic: Dictionary = library[_order.pop_back()]
		a["tex"] = pic["tex"]
		a["tone"] = pic["tone"]
		a["kind"] = 0.0 if randf() < 0.65 else 2.0
	elif r < 0.84:
		a["kind"] = 3.0
	if a["tex"] == null and a["kind"] != 3.0:
		a["kind"] = 1.0
	return a


func _print(mi: MeshInstance3D, side: String, a: Dictionary) -> void:
	var m: ShaderMaterial = mi.material_override
	m.set_shader_parameter(side + "_tex", a["tex"])
	m.set_shader_parameter(side + "_art", Vector4(a["kind"], a["seed"], 0.0 if a["tex"] == null else 1.0, a["tone"]))


# ---------------------------------------------------------------- 翻頁

## 從右邊翻一頁到左邊
func turn_page(dur := 1.35, loud := 0.0) -> void:
	var mi: MeshInstance3D = _pool.pop_back() if not _pool.is_empty() else _sheet(0.0)
	var m: ShaderMaterial = mi.material_override
	var back := _next_art()
	_print(mi, "a", _right_art)
	_print(mi, "b", back)
	_right_art = _next_art()
	_print(_right, "a", _right_art)
	m.set_shader_parameter("recv", 0.0)
	m.set_shader_parameter("seed", randf() * 6.0)
	m.set_shader_parameter("spread", 0.0)
	var quick := clampf(inverse_lerp(1.2, 0.4, dur), 0.0, 1.0)
	m.set_shader_parameter("peel", randf_range(0.26, 0.36) * lerpf(1.0, 0.55, quick))
	m.set_shader_parameter("roll", randf_range(0.30, 0.40))
	m.set_shader_parameter("twist", randf_range(0.05, 0.16) * lerpf(1.0, 1.7, quick) * (1.0 if randf() < 0.75 else -1.0))
	m.set_shader_parameter("wave", lerpf(0.05, 0.20, quick))
	m.set_shader_parameter("turn", 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	mi.visible = true
	_air.append({"mi": mi, "t": 0.0, "dur": dur, "back": back, "loud": loud, "said": false})


func _process(delta: float) -> void:
	delta *= speed
	rate = move_toward(rate, rate_goal, delta * (9.0 if rate_goal > rate else 13.0))
	if rate > 0.4:
		_due += delta * rate
		if _due >= 1.0:
			_due = randf_range(-0.2, 0.2)
			turn_page(clampf(1.15 - rate * 0.085, 0.46, 1.1), lerpf(-5.0, -10.0, rate / 9.0))
	heat = lerpf(heat, _heat_goal, minf(delta * 5.0, 1.0))
	var n := _air.size()
	for i in range(n - 1, -1, -1):
		var p: Dictionary = _air[i]
		p["t"] += delta / float(p["dur"])
		var t: float = p["t"]
		var m: ShaderMaterial = p["mi"].material_override
		m.set_shader_parameter("turn", minf(t, 1.0))
		m.set_shader_parameter("lift", 0.006 + 0.004 * lerpf(n - i, i + 1, smoothstep(0.3, 0.7, t)))
		m.set_shader_parameter("heat", heat)
		if t > 0.12 and not p["said"]:
			p["said"] = true
			_rustle(p["loud"], 1.25 - 0.35 * clampf(p["dur"], 0.4, 1.4))
	while not _air.is_empty() and _air[0]["t"] >= 1.0:
		_land(_air.pop_front())
	for mi in [_left, _right]:
		(mi.material_override as ShaderMaterial).set_shader_parameter("heat", heat)


func _land(p: Dictionary) -> void:
	_print(_left, "b", p["back"])
	p["mi"].visible = false
	_pool.append(p["mi"])
	if _air.is_empty():
		landed.emit()


## 翻頁聲不要疊成一團
func _rustle(db: float, pitch: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _silent < 0.07:
		return
	_silent = now
	Sfx.play("page", db, pitch, 0.10)


## 不再掀新的一頁，等半空中的落下
func hush() -> void:
	rate_goal = 0.0
	rate = 0.0


## 馬上停下來：半空中的書頁直接落定
func still() -> void:
	rate = 0.0
	rate_goal = 0.0
	while not _air.is_empty():
		_land(_air.pop_front())


func busy() -> bool:
	return not _air.is_empty()


# ---------------------------------------------------------------- 光與跨頁插圖

func glow(color: Color, strength: float) -> void:
	_heat_goal = strength
	for mi in [_left, _right] + _pool + _air.map(func(p): return p["mi"]):
		(mi.material_override as ShaderMaterial).set_shader_parameter("heat_color", color)


func show_spread(tex: Texture2D, color: Color, dur := 0.7) -> void:
	_spread_color = color
	for m in _flat():
		m.set_shader_parameter("spread_color", color)
		m.set_shader_parameter("spread_tex", tex)
		m.set_shader_parameter("spread_gone", 0.0)
	_spread_to(1.0, dur)


## 變色：稀有度一級一級往上跳
func tint_spread(color: Color, dur := 0.2) -> void:
	var from := _spread_color
	_spread_color = color
	var ms := _flat()
	create_tween().tween_method(func(k: float):
		for m in ms:
			m.set_shader_parameter("spread_color", from.lerp(color, k) * lerpf(2.4, 1.0, k)), 0.0, 1.0, dur * 2.0 / speed)


## 圖裡的東西走出去了，墨線跟著散掉，書頁變回空白
func empty_spread(dur := 1.0) -> void:
	var ms := _flat()
	create_tween().tween_method(func(v: float):
		for m in ms:
			m.set_shader_parameter("spread_gone", v), 0.0, 1.0, dur / speed)


func clear_spread(dur := 0.4) -> void:
	if _spread > 0.0:
		_spread_to(0.0, dur)


func _spread_to(v: float, dur: float) -> void:
	if _spread_tw != null:
		_spread_tw.kill()
	if dur <= 0.0:
		_set_spread(v)
		return
	_spread_tw = create_tween()
	_spread_tw.tween_method(_set_spread, _spread, v, dur / speed)


func _set_spread(v: float) -> void:
	_spread = v
	for m in _flat():
		m.set_shader_parameter("spread", v)


func _flat() -> Array:
	return [_left.material_override, _right.material_override]

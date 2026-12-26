extends Node3D
## 故事模式的舞台：依分鏡（story_shots.gd）搭場景、擺人物、移動鏡頭，並演出每一段的動作與特效。
## 每一段都能直接跳到：場景與站位由分鏡決定，動作只是過程，沒演完就翻頁也不會留下錯的狀態。

const Shots := preload("res://scripts/story/story_shots.gd")
const Arena := preload("res://scripts/battle/arena.gd")
const Hall := preload("res://scripts/battle/hall.gd")
const VFX := preload("res://scripts/battle/vfx.gd")
const ModelLib := preload("res://scripts/battle/model_lib.gd")
const CreatureAnim := preload("res://scripts/battle/creature_anim.gd")
const Ink := preload("res://scripts/battle/ink.gd")

const WALK_SPEED := 2.3
const PANEL_SHIFT := 0.115          # 文字框占掉畫面下方：把鏡頭往下移，主體落在上半部
const FADES := {"city": Vector2(34, 74), "coach": Vector2(30, 78), "street": Vector2(22, 70), "gate": Vector2(17, 40),
	"hall": Vector2(16, 36), "arena": Vector2(15, 34)}
const BEASTS := ["arcane_jackal", "arcane_cat", "arcane_dog", "arcane_pig", "arcane_bear", "arcane_rabbit", "arcane_sparrow"]

signal settled                      # 換景完成、紙幕拉開

var veil: ColorRect = null          # 換景時蓋住畫面的紙（由閱讀畫面提供）
var speed := 1.0
var vfx
var cam: Camera3D
var world: Node3D
var set_name_ := ""
var light := ""
var actors := {}
var crowd: Array = []
var t := 0.0
var shot := ""
var arena = null
var barrel: Node3D = null
var _serial := 0
var _cam_a := []                    # 目前的鏡頭：[位置, 看向, 視角]
var _cam_b := []                    # 慢推的終點
var _cam_t := 0.0
var _drift: Array = []              # 車窗外往後退的房子
var _fade := Vector2(16, 36)


func _ready() -> void:
	vfx = VFX.new(self)
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("paper_fade", Vector2(13, 22))
	RenderingServer.global_shader_parameter_set("ambient_color", _ambient_default())


static func _ambient_default() -> Color:
	return ProjectSettings.get_setting("shader_globals/ambient_color")["value"]


# ---------------------------------------------------------------- 換段落

## 換到某一段。instant：直接擺好，不演過程（跳頁、往回翻）
func show_shot(id: String, instant := false) -> void:
	if not Shots.SHOTS.has(id):
		return
	_serial += 1
	var me := _serial
	var s: Dictionary = Shots.SHOTS[id]
	var lit := str(s.get("light", ""))
	var new_set: bool = str(s["set"]) != set_name_ or lit != light
	var target := _frame(s)
	var cut := new_set or instant or _far(target)
	if cut and veil != null and shot != "":
		await _veil(1.0, 0.22 if new_set else 0.13)
		if me != _serial:
			return
	shot = id
	if new_set:
		_build(str(s["set"]), lit)
	_place(s, instant or new_set)
	_move_camera(target, s.get("to", []), cut)
	if cut and veil != null:
		_veil(0.0, 0.42 if new_set else 0.2)
	settled.emit()
	if not instant:
		_cue(id, me)


## 分鏡的鏡頭 → [位置, 看向, 視角]
func _frame(s: Dictionary) -> Array:
	var c: Array = s["cam"]
	if not c[0] is String:
		return [Vector3(c[0], c[1], c[2]), Vector3(c[3], c[4], c[5]), float(c[6])]
	var a := _spot(s, str(c[1]))
	var b := _spot(s, str(c[2]))
	var d := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	var look := a
	if c[0] == "two":
		look = (a + b) * 0.5
		d = d.rotated(Vector3.UP, float(c[3]) * PI * 0.5)
	else:                                              # 站在對方身旁看過去，對方不會擋在中間
		d = d.rotated(Vector3.UP, float(c[3]) * 0.62)
	return [look + d * float(c[4]) + Vector3(0, 0.22, 0), look, float(c[5])]


## 角色站定之後胸口上方的位置
func _spot(s: Dictionary, role: String) -> Vector3:
	var a: Array = s["cast"][role]
	var o: Dictionary = a[5] if a.size() > 5 else {}
	return Vector3(a[1], 1.78 - 0.42 * minf(float(o.get("sit", 0)), 2.0), a[2])


func _veil(a: float, dur: float) -> void:
	var tw := veil.create_tween()
	tw.tween_property(veil, "color:a", a, dur / speed)
	await tw.finished


## 新鏡位離現在太遠（轉到對面、或跳得很開）：用剪接，不要讓鏡頭穿過人群飛過去
func _far(target: Array) -> bool:
	if _cam_a.is_empty():
		return true
	var d0: Vector3 = (_cam_a[1] - _cam_a[0]).normalized()
	var d1: Vector3 = (target[1] - target[0]).normalized()
	return d0.dot(d1) < 0.72 or (_cam_a[0] as Vector3).distance_to(target[0]) > 6.5


func _move_camera(target: Array, to: Array, cut: bool) -> void:
	_cam_b = [] if to.is_empty() else [Vector3(to[0], to[1], to[2]), Vector3(to[3], to[4], to[5]), float(to[6])]
	_cam_t = 0.0
	if cut or _cam_a.is_empty():
		_cam_a = target
		return
	var from := _cam_a.duplicate()
	var me := _serial
	create_tween().tween_method(func(k: float):
		if me == _serial:
			_cam_a = [from[0].lerp(target[0], k), from[1].lerp(target[1], k), lerpf(from[2], target[2], k)],
		0.0, 1.0, 1.3 / speed).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _process(delta: float) -> void:
	t += delta
	RenderingServer.global_shader_parameter_set("paper_fade", _fade)
	for d in _drift:
		d.position.x -= delta * 1.5
		if d.position.x < -26.0:
			d.position.x += 58.0
	for k in actors:
		_step(actors[k], delta)
	if _cam_a.is_empty():
		return
	_cam_t += delta
	var a: Vector3 = _cam_a[0]
	var b: Vector3 = _cam_a[1]
	var f: float = _cam_a[2]
	if not _cam_b.is_empty():
		var k := smoothstep(0.0, 1.0, minf(_cam_t / 11.0, 1.0))
		a = a.lerp(_cam_b[0], k)
		b = b.lerp(_cam_b[1], k)
		f = lerpf(f, _cam_b[2], k)
	var sway := Vector3(sin(t * 0.21) * 0.05, sin(t * 0.33) * 0.025, 0)
	if set_name_ == "coach":                          # 馬車的顛簸
		sway += Vector3(0, absf(sin(t * 3.1)) * 0.018 + sin(t * 7.3) * 0.005, 0)
	cam.position = a + sway
	cam.fov = f
	cam.look_at(b, Vector3.UP)
	cam.v_offset = -2.0 * PANEL_SHIFT * a.distance_to(b) * tan(deg_to_rad(f * 0.5))


# ---------------------------------------------------------------- 人物

func _place(s: Dictionary, instant: bool) -> void:
	var cast: Dictionary = s.get("cast", {})
	var hold: Array = s.get("hold", [])
	for role in actors.keys():
		if cast.has(role) and actors[role]["model"] == cast[role][0] or (role in hold and not instant):
			continue
		_dismiss(role, not instant and actors[role]["model"] in BEASTS)
	for role in cast:
		_put(role, cast[role], instant)


func _put(role: String, spec: Array, instant: bool) -> void:
	var o: Dictionary = spec[5] if spec.size() > 5 else {}
	var pos := Vector3(spec[1], 0, spec[2])
	var look := Vector3(spec[3], 0, spec[4])
	var fresh := not actors.has(role)
	if fresh:
		actors[role] = _spawn(str(spec[0]))
	var a: Dictionary = actors[role]
	var n: Node3D = a["root"]
	a["base_y"] = float(o.get("y", 0.0))
	a["goal"] = pos
	a["look"] = look
	a["lie"] = bool(o.get("lie", false))
	a["fixed"] = a["anim"] == null or o.has("ghost") or o.has("tilt")
	n.scale = Vector3.ONE * float(o.get("scale", 1.0))
	if a["anim"] != null:
		a["anim"].sit = float(o.get("sit", 0))
		a["anim"].bow = 1.0 if o.get("bow", false) else 0.0
	var start: Vector3 = pos
	if fresh and o.has("from"):
		start = Vector3(o["from"][0], 0, o["from"][1])
	if fresh or instant or a["fixed"]:
		n.position = start
		a["yaw"] = _yaw(start, pos if start != pos else look)
	if o.has("leap") and not instant and not fresh:      # 跳開：不是走過去
		a["goal"] = n.position
	if instant and a["anim"] != null:
		if o.has("from"):                                # 換景時也讓人走進來，只是先走了一半
			n.position = start.lerp(pos, 0.35)
		a["anim"].settle()
	if o.has("tilt"):
		n.rotation = Vector3(deg_to_rad(-66), _yaw(pos, look) + PI, 0)
	var form := float(o.get("form", 1.0))
	if a["model"] in BEASTS or o.has("ghost"):
		ModelLib.set_param(a["mats"], "form", form)
		if fresh and (not instant or o.has("delay")) and not o.has("fx"):
			_arrive(a, pos, form, float(o.get("delay", 0.25)), o.has("ghost"))
	_step(a, 0.0)


## 魔力聚成的東西：先有法陣，再一點一點成形
func _arrive(a: Dictionary, pos: Vector3, form: float, delay: float, ghost: bool) -> void:
	var me := _serial
	var n: Node3D = a["root"]
	n.visible = false
	if not await _wait(delay, me) or not is_instance_valid(n):
		if is_instance_valid(n):
			n.visible = true
		return
	Sfx.play("summon" if not ghost else "arcane", -3.0, randf_range(0.95, 1.15))
	if not ghost:
		vfx.magic_circle(pos, "arcane", 0.95 * maxf(n.scale.x, 0.7), 1.6)
	vfx.burst(pos + Vector3(0, a["base_y"] + 0.5, 0), "arcane", 14, 1.8, 0.14, 0.9, Vector3(0, 0.6, 0))
	n.visible = true
	var mats: Array = a["mats"]
	n.create_tween().tween_method(func(v: float): ModelLib.set_param(mats, "form", v), 0.0, form, 1.1 / speed)


func _spawn(model: String) -> Dictionary:
	var d := ModelLib.make(model, "arcane", 1.9)
	var n: Node3D = d["root"]
	world.add_child(n)
	ModelLib.set_param(d["mats"], "form_color", Ink.PALETTES["arcane"][2])
	var an = null
	if str(d["rig"]) not in ["static", "object"]:
		an = CreatureAnim.new()
		n.add_child(an)
		an.setup(d)
	return {"model": model, "root": n, "mats": d["mats"], "anim": an, "height": d["height"], "goal": Vector3.ZERO, "look": Vector3.ZERO, "base_y": 0.0, "yaw": 0.0, "lie": false, "fixed": false}


func _dismiss(role: String, dissolve := false) -> void:
	if not actors.has(role):
		return
	var a: Dictionary = actors[role]
	actors.erase(role)
	var n: Node3D = a["root"]
	if not dissolve:
		n.queue_free()
		return
	vfx.burst(n.position + Vector3(0, float(a["height"]) * 0.5 * n.scale.y, 0), "arcane", 16, 2.0, 0.15, 0.8, Vector3(0, 0.5, 0))
	var mats: Array = a["mats"]
	var tw := n.create_tween()
	tw.tween_method(func(v: float): ModelLib.set_param(mats, "form", v), 1.0, 0.0, 0.5 / speed)
	tw.tween_callback(n.queue_free)


static func _yaw(from: Vector3, to: Vector3) -> float:
	var f := to - from
	return atan2(-f.x, -f.z) if Vector2(f.x, f.z).length() > 0.01 else 0.0


## 走向目標；到了再轉身看該看的地方
func _step(a: Dictionary, delta: float) -> void:
	var n: Node3D = a["root"]
	if not is_instance_valid(n):
		return
	var goal: Vector3 = a["goal"]
	var flat := Vector3(n.position.x, 0, n.position.z)
	var left := flat.distance_to(goal)
	if left > 0.02 and not a["fixed"]:
		var p := flat.move_toward(goal, delta * WALK_SPEED * speed)
		n.position = Vector3(p.x, n.position.y, p.z)
		if a["anim"] != null and left > 0.12:
			a["anim"].walk(0.18)
	var want := _yaw(flat, goal) if left > 0.25 and not a["fixed"] else _yaw(goal, a["look"])
	if a["fixed"]:
		if n.rotation.x == 0.0:
			n.rotation.y = want + sin(t * 0.8) * 0.25
			n.position.y = a["base_y"] + sin(t * 1.4 + goal.x) * 0.03
		else:
			n.position.y = a["base_y"]
		return
	a["yaw"] = lerp_angle(a["yaw"], want, minf(delta * 7.0, 1.0)) if delta > 0.0 else a["yaw"]
	n.position.y = _ground(n.position) + float(a["base_y"])
	if a["lie"]:
		n.rotation = Vector3(PI / 2 - 0.14, PI, 0)         # 仰躺，頭朝 -Z，枕頭墊高一點
	else:
		n.rotation = Vector3(0, a["yaw"], 0)


## 腳下的高度：只有學院門口的石階不是平的
func _ground(p: Vector3) -> float:
	if set_name_ != "gate" or absf(p.x) > 3.5:
		return 0.0
	return clampf((-2.74 - p.z) / 2.1, 0.0, 1.0) * 1.2


func _anim(role: String, what: String, length := 1.0) -> void:
	if actors.has(role) and actors[role]["anim"] != null:
		actors[role]["anim"].play(what, length / speed)


func _pos(role: String, h := 0.0) -> Vector3:
	if not actors.has(role):
		return Vector3(0, h, 0)
	var n: Node3D = actors[role]["root"]
	return n.position + Vector3(0, h, 0)


## 角色面前、手邊的位置：法術從這裡出去
func _hand(role: String, ahead := 0.65, h := 1.5) -> Vector3:
	if not actors.has(role):
		return Vector3(0, h, 0)
	var n: Node3D = actors[role]["root"]
	return n.position + n.basis.orthonormalized() * Vector3(0.28, h, -ahead)


func _cheer(n: int) -> void:
	if arena != null:
		arena.cheer(n)
		return
	for i in n:
		if crowd.is_empty():
			return
		var c = crowd.pick_random()
		if c.action == "":
			c.play("cheer", randf_range(0.9, 1.6))


## 等一段時間；翻頁或離開之後回傳 false，動作就停在那裡
func _wait(sec: float, me: int) -> bool:
	await get_tree().create_timer(sec / speed).timeout
	return is_inside_tree() and me == _serial


# ---------------------------------------------------------------- 每一段的動作

func _cue(id: String, me: int) -> void:
	vfx.speed = speed
	match id:
		"p04":
			Sfx.play("ui_back", 0.0, 0.7)
			while me == _serial:
				if not await _wait(randf_range(1.6, 3.2), me):
					return
				_cheer(1)
		"p09":
			if await _wait(0.8, me):
				_anim("gaiton", "cast", 2.2)
		"p12":
			_anim("gaiton", "cast", 1.4)
			if await _wait(0.25, me):
				vfx.soul_stream(_hand("gaiton", 0.4, 1.9), _pos("beast", 0.7), "arcane", 10, 1.0, 0.055)
		"p13":
			await _missiles(me)
		"p14":
			await _wave(me)
		"p15":
			_cheer(5)
			_anim("gaiton", "hit")
		"p17":
			if await _wait(0.3, me):
				_anim("gaiton", "cheer", 1.8)
		"p20":
			_anim("gaiton", "cheer", 0.8)
		"p21":
			for k in ["cat", "dog", "pig", "bear"]:
				_anim("gaiton", "cast", 1.1)
				if not await _wait(1.25, me):
					return
			_anim("rhine", "cheer", 1.4)
		"p26":
			while me == _serial:
				vfx.spiral(_pos("book", 1.0), "arcane", 1.3, 1.6, 0.42)
				Sfx.play("arcane", -10.0, 1.3)
				if not await _wait(2.6, me):
					return
		"p27", "p28":
			if await _wait(1.4, me):
				for k in ["staff", "wand", "battery", "gun"]:
					if actors.has(k):
						vfx.spiral(_pos(k), "arcane", 1.1, 1.4, 0.5)
		"p30":
			await _gun(me)
		"p31":
			for i in 3:
				_cheer(7)
				if not await _wait(0.8, me):
					return
		"p33":
			_anim("gaiton", "cheer", 1.1)
			if await _wait(2.0, me):
				_anim("elun", "cheer", 1.3)
		"p35":
			await _rabbits(me)
		"p37":
			_anim("ryan", "cast", 1.6)
			while me == _serial:
				if not await _wait(1.8, me):
					return
				vfx.soul_stream(_hand("ryan", 0.4, 1.4), _pos("sparrow", 0.3), "arcane", 6, 0.8, 0.055)
				_anim("ryan", "cast", 1.6)
		"p38":
			if await _wait(0.4, me):
				Sfx.play("counter", -5.0, 1.4)
				vfx.burst(_pos("sparrow", 0.3), "arcane", 26, 2.6, 0.14, 0.9, Vector3(0, -1.0, 0))
				_dismiss("sparrow", true)
				if await _wait(0.6, me):
					_anim("rhine", "cheer", 1.2)
		"p43", "p44":
			pass
		"p46":
			_anim("rhine", "cast", 1.2)
		"p49":
			while me == _serial:
				if not await _wait(1.4, me):
					return
				arena.ripple(Vector3(randf_range(-1, 1), 0, -1))
		"p51", "p62", "p64":
			while me == _serial:
				_cheer(4 if id == "p51" else 12)
				if not await _wait(0.9, me):
					return
		"p56":
			await _fizzle(me)
		"p57":
			await _shatter(me)
		"p58":
			await _collapse(me)
		"p61":
			_anim("ernest", "cast", 1.4)
		"p63":
			if await _wait(3.6, me):
				_anim("rival", "cast", 1.4)
				if await _wait(0.4, me):
					vfx.burst(_hand("rival", 0.5, 1.95), "arcane", 14, 1.6, 0.12, 0.7)
					Sfx.play("arcane", -6.0, 1.3)
		"p65":
			if await _wait(1.6, me):
				_anim("rhine", "cast", 1.8)


## 三發奧術彈飛向豺狼，豺狼跳開
func _missiles(me: int) -> void:
	_anim("rhine", "cast", 1.0)
	if not actors.has("beast"):
		return
	var a: Dictionary = actors["beast"]
	var n: Node3D = a["root"]
	if not await _wait(0.45, me):
		return
	Sfx.play("arcane")
	var at := _pos("beast", 0.8)
	vfx.volley(_hand("rhine"), [at + Vector3(-0.3, 0.2, 0), at + Vector3(0.3, -0.1, 0.2), at], "arcane", 0.14, 0.17, 0.42)
	if not await _wait(0.26, me):
		return
	var from := n.position
	var to := Vector3(-1.5, 0, -0.4)
	a["fixed"] = true                       # 跳躍期間不走路
	n.rotation.x = 0.0001
	_anim("beast", "attack", 0.6)
	Sfx.play("attack", -6.0, 1.3)
	var tw := n.create_tween()
	tw.tween_method(func(k: float):
		if is_instance_valid(n):
			a["base_y"] = sin(k * PI) * 1.05
			n.position = Vector3(lerpf(from.x, to.x, k), 0, lerpf(from.z, to.z, k)), 0.0, 1.0, 0.5 / speed)
	await tw.finished
	if is_instance_valid(n):
		n.rotation.x = 0.0
		a["base_y"] = 0.0
		a["goal"] = to
		a["fixed"] = false


## 燦麗的光波，把豺狼劈為烏有
func _wave(me: int) -> void:
	_anim("rhine", "cast", 0.9)
	if not await _wait(0.4, me) or not actors.has("beast"):
		return
	var hit := _pos("beast", 0.9)
	Sfx.play("arcane", 0.0, 0.85)
	await vfx.crescent(_hand("rhine"), hit, "arcane", 1.5, 0.34)
	if me != _serial:
		return
	vfx.explosion(hit, "arcane", 1.0)
	vfx.burst(hit, "arcane", 50, 4.6, 0.20, 1.2, Vector3(0, -2.5, 0), 180.0, Vector3.UP, 0.5, VFX.STAR)
	vfx.stain(_pos("beast"), "arcane", 1.2, 3.0)
	Sfx.play("hit_heavy")
	_dismiss("beast", true)
	_cheer(6)


## 哥達把魔力灌進電池，再用奧術電槍打爛木桶靶子
func _gun(me: int) -> void:
	_anim("goda", "cast", 1.6)
	if not await _wait(0.4, me):
		return
	vfx.soul_stream(_pos("goda", 1.4), _pos("battery", 0.4), "arcane", 11, 1.2, 0.055)
	Sfx.play("device")
	if not await _wait(1.9, me):
		return
	_dismiss("battery")
	_put("gun", ["arcane_gun", 0.55, -2.1, 4.8, -2.0, {"y": 1.15, "scale": 0.8, "fx": true}], false)
	Sfx.play("ui_click", 3.0, 0.7)
	if not await _wait(1.0, me) or barrel == null:
		return
	_anim("goda", "cast", 0.8)
	if not await _wait(0.3, me):
		return
	var hit := barrel.position + Vector3(0, 1.0, 0)
	Sfx.play("arcane", 2.0, 0.7)
	await vfx.projectile(_pos("gun", 0.45), hit, "arcane", 0.34, 0.3, 0.05)
	if me != _serial:
		return
	barrel.visible = false
	vfx.explosion(hit, "arcane", 1.3)
	vfx.rock_fall(barrel.position, 5, 0.9)
	vfx.burst(hit, "earth", 34, 5.0, 0.22, 1.1, Vector3(0, -7, 0))
	Sfx.play("hit_heavy")
	_cheer(8)


## 一整群奧術兔子撲上去
func _rabbits(me: int) -> void:
	_anim("elun", "cast", 1.6)
	if not await _wait(2.8, me):
		return
	while me == _serial:
		for i in range(1, 9):
			var k := "r%d" % i
			if not actors.has(k):
				return
			_leap(k, _pos("dog" if i in [3, 5, 6, 7] else "bear"))
			if i % 3 == 0:
				_anim("elun", "cast", 0.9)
			if not await _wait(0.3, me):
				return
		if not await _wait(0.9, me):
			return


## 跳過去咬一口再跳回來
func _leap(role: String, at: Vector3) -> void:
	var a: Dictionary = actors[role]
	var n: Node3D = a["root"]
	if a["fixed"]:
		return
	var home: Vector3 = a["goal"]
	var to := at + (home - at).normalized() * 0.75
	var me := _serial
	a["fixed"] = true
	n.rotation.x = 0.0001
	var tw := n.create_tween()
	for leg in [[home, to], [to, home]]:
		tw.tween_method(func(k: float):
			if is_instance_valid(n) and me == _serial:
				a["base_y"] = sin(k * PI) * 0.8
				n.position = Vector3(lerpf(leg[0].x, leg[1].x, k), a["base_y"], lerpf(leg[0].z, leg[1].z, k)), 0.0, 1.0, 0.38 / speed)
		if leg[0] == home:
			tw.tween_callback(func():
				if me == _serial and is_instance_valid(n):
					vfx.burst(at + Vector3(0, 0.7, 0), "arcane", 8, 2.4, 0.14, 0.5)
					Sfx.play("hit", -8.0, 1.4))
	await tw.finished
	if is_instance_valid(n):
		n.rotation.x = 0.0
		a["base_y"] = 0.0
		a["fixed"] = false


## 魔法能量快到法杖前端就被打亂，什麼都沒發生
func _fizzle(me: int) -> void:
	_anim("rhine", "cast", 1.3)
	vfx.soul_stream(_pos("rhine", 1.1), _hand("rhine", 0.55), "arcane", 9, 0.8, 0.055)
	Sfx.play("arcane", -6.0)
	if not await _wait(0.85, me):
		return
	vfx.burst(_hand("rhine", 0.6), "ink", 26, 2.2, 0.15, 0.8)
	Sfx.play("counter")
	_anim("rhine", "hit")


## 全力轟出的波動在歐尼斯特面前散盡
func _shatter(me: int) -> void:
	_anim("rhine", "cast", 1.0)
	if not await _wait(0.45, me):
		return
	Sfx.play("arcane", 0.0, 0.85)
	_anim("ernest", "cast", 0.9)
	var stop := _hand("ernest", 1.2, 1.4)
	await vfx.crescent(_hand("rhine"), stop, "arcane", 1.5, 0.42)
	if me != _serial:
		return
	Sfx.play("counter")
	vfx.burst(stop, "arcane", 40, 4.0, 0.17, 1.0, Vector3(0, -1.5, 0), 180.0, Vector3.UP, 0.4, VFX.STAR)
	vfx.burst(stop, "ink", 18, 3.0, 0.16, 0.8)
	arena.ripple(stop)


## 魔力衝回體內，頭一暈就跌坐在地上
func _collapse(me: int) -> void:
	if not actors.has("rhine"):
		return
	var an = actors["rhine"]["anim"]
	an.sit = 0.0
	an.settle()
	_anim("ernest", "cast", 0.8)
	if not await _wait(0.4, me):
		if is_instance_valid(an):
			an.sit = maxf(an.sit, float((Shots.SHOTS[shot].get("cast", {}).get("rhine", [0, 0, 0, 0, 0, {}]) as Array)[5].get("sit", 0)) if _has_opts("rhine") else 0.0)
		return
	Sfx.play("counter")
	vfx.soul_stream(_hand("rhine", 1.4), _pos("rhine", 1.2), "arcane", 11, 0.6, 0.055)
	if await _wait(0.45, me):
		vfx.burst(_pos("rhine", 1.4), "arcane", 24, 3.0, 0.16, 0.8)
		_anim("rhine", "hit")
	if is_instance_valid(an) and me == _serial:
		an.sit = 2.0
		Sfx.play("hit", -4.0, 0.7)
		_cheer(6)


func _has_opts(role: String) -> bool:
	return (Shots.SHOTS[shot].get("cast", {}).get(role, []) as Array).size() > 5


# ---------------------------------------------------------------- 場景

func _build(id: String, lit: String) -> void:
	if world != null:
		world.queue_free()
	actors.clear()
	crowd = []
	_drift = []
	arena = null
	barrel = null
	_cam_a = []
	set_name_ = id
	light = lit
	_fade = FADES.get(id, Vector2(40, 60))
	world = Node3D.new()
	add_child(world)
	RenderingServer.global_shader_parameter_set("ambient_color", Color(0.20, 0.23, 0.40) if lit == "night" else (Color(0.46, 0.38, 0.40) if lit == "evening" else _ambient_default()))
	if id == "arena":
		_set_arena()
		return
	var we := WorldEnvironment.new()
	we.environment = Arena.make_environment()
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = {"night": Color(0.62, 0.72, 1.0), "evening": Color(1.0, 0.78, 0.55)}.get(lit, Color(1.0, 0.95, 0.85))
	sun.light_energy = {"night": 0.42, "evening": 0.78}.get(lit, 0.85)
	sun.shadow_enabled = true
	sun.shadow_blur = 0.6
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 70.0 if id in ["city", "coach"] else 34.0
	sun.rotation_degrees = {"night": Vector3(-38, 40, 0), "evening": Vector3(-28, -48, 0), "": Vector3(-50, -52, 0)}.get(lit, Vector3(-50, -52, 0))
	if id in ["city", "street", "gate", "coach"]:
		sun.rotation_degrees = Vector3(-42, -34, 0)
	world.add_child(sun)
	match id:
		"city":
			_set_city()
		"coach":
			_set_coach()
		"street":
			_set_street()
		"gate":
			_set_gate()
		"hall":
			crowd = Hall.nave(world, Vector3(0.1, 0, -0.6))
			Hall.wall(world, Vector3(0, 0, 14.4), 0.0, "BWB")          # 主選單看不到的那一頭
			_dust()
		"room":
			_set_room()
		"refectory":
			_set_refectory()
		"workshop":
			_set_workshop()
		"dorm":
			_set_dorm()


func _dust() -> void:
	VFX.ambient(world, "paper", 40, 6.0, Vector3(0.12, 0.06, 0.05), 0.045, Vector3.ZERO, 6.0, VFX.BLOB, 0.7).position = Vector3(0, 2.4, 0)


func _plain_ground(col: Color, size := 200.0) -> void:
	var mi := MeshInstance3D.new()
	var m := PlaneMesh.new()
	m.size = Vector2(size, size)
	mi.mesh = m
	mi.material_override = Ink.plain(col, 3, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(mi)


func _set_city() -> void:
	_plain_ground(Color("b0a184"))
	Hall.prop(world, "castle", Vector3(0, 0, -40), PI, Vector3.ONE * 4.0, 1.4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for row in 7:
		var z := -24.0 + row * 5.2
		for i in range(-8, 9):
			var x := i * 5.0 + (2.2 if row % 2 == 0 else 0.0) + rng.randf_range(-0.6, 0.6)
			if absf(x - row * 0.8) < 2.7:                    # 通往城堡的大街
				continue
			var id: String = ["house_a", "house_b", "house_c"][rng.randi_range(0, 2)]
			Hall.prop(world, id, Vector3(x, 0, z + rng.randf_range(-0.7, 0.7)), PI + rng.randf_range(-0.35, 0.35), Vector3.ONE * rng.randf_range(0.74, 0.92), 1.2)
	for p in [[-6.0, 13.5, -14.0], [7.5, 15.0, -18.0], [2.5, 17.0, -22.0], [-1.5, 12.0, -10.0]]:
		_bird(Vector3(p[0], p[1], p[2]), 1.1)


func _bird(pos: Vector3, scl := 1.0) -> void:
	var d := ModelLib.make("pigeon", "arcane", 1.4)
	world.add_child(d["root"])
	d["root"].position = pos
	d["root"].scale = Vector3.ONE * scl
	d["root"].rotation.y = randf() * TAU
	var an := CreatureAnim.new()
	d["root"].add_child(an)
	an.setup(d)


func _set_coach() -> void:
	_plain_ground(Color("9c9468"))
	Hall.prop(world, "coach_window", Vector3.ZERO, PI, Vector3.ONE, 1.6)
	Hall.prop(world, "castle", Vector3(-4.5, 0, -44), PI, Vector3.ONE * 3.1, 1.3)
	for i in 7:
		_drift.append(Hall.prop(world, ["house_a", "house_c", "house_b"][i % 3], Vector3(-24.0 + i * 8.2, -0.6, -23.0 - (i % 2) * 5.0), PI, Vector3.ONE * 0.8, 1.2))


func _set_street() -> void:
	Hall.stone_floor(world)
	for i in 5:
		var z := 2.0 - i * 5.2
		Hall.prop(world, ["house_b", "house_a", "house_c"][i % 3], Vector3(-7.4, 0, z), -PI / 2)
		Hall.prop(world, ["house_a", "house_c", "house_b"][i % 3], Vector3(7.6, 0, z - 1.4), PI / 2)
	Hall.prop(world, "castle", Vector3(0.6, 0, -46), PI, Vector3.ONE * 3.0, 1.3)
	Hall.prop(world, "carriage", Vector3(-2.9, 0, 0.6), 0.10)
	var h := ModelLib.make("horse", "arcane", 1.8)
	world.add_child(h["root"])
	h["root"].position = Vector3(-2.65, 0, -2.4)
	h["root"].rotation.y = 0.10
	var an := CreatureAnim.new()
	h["root"].add_child(an)
	an.setup(h)
	Hall.prop(world, "stall", Vector3(4.2, 0, -1.6), PI / 2 + 0.25)
	Hall.prop(world, "stall", Vector3(4.4, 0, -7.4), PI / 2)
	Hall.prop(world, "lamp", Vector3(3.6, 0, 1.6), 0.0, Vector3.ONE * 1.2)
	for s in [[2.6, -1.8, 0, 5.0, -1.6], [2.9, -2.8, 3, 5.0, -1.8], [0.9, -7.0, 1, 1.9, -7.6], [1.9, -7.6, 4, 0.9, -7.0], [-0.9, -10.5, 5, 0.0, 6.0], [2.8, -8.8, 2, 4.4, -7.4], [0.2, -14.0, 3, 0.0, 6.0], [-1.6, -15.0, 0, 0.0, 6.0]]:
		crowd.append(Hall.student(world, s[2], Vector3(s[0], 0, s[1]), Vector3(s[3], 0, s[4]), 0.95))
	for p in [[-1.0, 6.4, -9.0], [2.0, 7.4, -13.0]]:
		_bird(Vector3(p[0], p[1], p[2]))


func _set_gate() -> void:
	Hall.stone_floor(world)
	Hall.prop(world, "grand_stair", Vector3(0, 0, -4.0), PI)
	Hall.prop(world, "school_gate", Vector3(0, 1.2, -7.4), PI)
	for sx in [-1.0, 1.0]:
		for i in 3:
			Hall.prop(world, "wall_window" if i == 1 else "wall_plain", Vector3(sx * (6.0 + i * 4.0), 0, -7.2), PI)
			Hall.prop(world, "pillar", Vector3(sx * (4.05 + i * 4.0), 0, -6.75), PI)
		Hall.banner(world, Vector3(sx * 6.0, 6.3, -6.55), PI, Vector2(1.7, 4.5))
		Hall.prop(world, "lamp", Vector3(sx * 4.3, 0, -1.6), 0.0, Vector3.ONE * 1.25)
	Hall.wall(world, Vector3(0, 1.2, -15.5), PI, "WWW")                 # 門裡
	Hall.prop(world, "house_b", Vector3(-7.5, 0, 14.5), 0.2)
	Hall.prop(world, "house_a", Vector3(-1.4, 0, 15.5), 0.0)
	Hall.prop(world, "house_c", Vector3(4.2, 0, 15.0), -0.15)
	Hall.prop(world, "stall", Vector3(1.6, 0, 10.6), 0.1)
	for sx in [-1.0, 1.0]:                                             # 門前廣場兩側的街屋
		for i in 4:
			Hall.prop(world, ["house_c", "house_a", "house_b"][(i + (0 if sx > 0.0 else 1)) % 3], Vector3(sx * 13.5, 0, -4.0 + i * 5.4), sx * PI / 2)
	_bird(Vector3(-3.0, 6.0, -3.0))


func _set_room() -> void:
	Hall.stone_floor(world)
	Hall.wall(world, Vector3(0, 0, -7.2), PI, "WBWBW")
	for sx in [-1.0, 1.0]:
		Hall.wall(world, Vector3(sx * 9.2, 0, -1.0), sx * PI / 2, "BWBW")
		Hall.prop(world, "lamp", Vector3(sx * 4.6, 0, -5.4), 0.0, Vector3.ONE * 1.15)
	Hall.prop(world, "wand_rack", Vector3(-6.2, 0, -6.2), PI)
	Hall.prop(world, "wand_rack", Vector3(6.2, 0, -6.2), PI)
	Hall.wall(world, Vector3(0, 0, 11.0), 0.0, "W.W.W")
	for s in [[-5.6, 0.6, 0], [-6.3, 1.7, 1], [-5.4, 2.6, 2], [5.7, 0.7, 3], [6.4, 1.8, 4], [5.5, 2.7, 5], [-6.6, 3.8, 3], [6.7, 3.7, 0]]:
		crowd.append(Hall.student(world, s[2], Vector3(s[0], 0, s[1]), Vector3(0, 0, -1.6), 0.96))
	_dust()


func _set_refectory() -> void:
	Hall.stone_floor(world)
	Hall.wall(world, Vector3(0, 0, -9.6), PI, "WBWBW")
	for sx in [-1.0, 1.0]:
		Hall.wall(world, Vector3(sx * 9.4, 0, -2.0), sx * PI / 2, "WBWB")
		for z in [-6.2, -0.4]:
			Hall.prop(world, "lamp", Vector3(sx * 8.0, 0, z), 0.0, Vector3.ONE * 1.2)
	Hall.wall(world, Vector3(0, 0, 10.5), 0.0, "WBWBW")
	var idx := 0
	for tb in [[0.0, 0.0], [-5.6, -1.6], [5.7, -2.6], [-3.2, -5.6], [3.2, -6.2]]:
		Hall.prop(world, "hall_table", Vector3(tb[0], 0, tb[1]))
		if idx > 0:                                                  # 其他桌都坐了人，萊茵這桌靠角落、比較安靜
			for k in 5:
				var side := -1.0 if k < 3 else 1.0
				var x: float = tb[0] + (-1.5 + k * 1.4 if k < 3 else -0.8 + (k - 3) * 1.7)
				var c = Hall.student(world, idx * 2 + k, Vector3(x, 0, tb[1] + side * 0.95), Vector3(tb[0], 0, tb[1] - side * 0.2), 0.95)
				c.sit = 1.0
				c.settle()
				crowd.append(c)
		idx += 1
	_dust()


func _set_workshop() -> void:
	Hall.stone_floor(world)
	Hall.wall(world, Vector3(0, 0, -5.4), PI, "W.W.W")
	for sx in [-1.0, 1.0]:
		Hall.wall(world, Vector3(sx * 8.4, 0, -0.6), sx * PI / 2, ".W.W")
	Hall.wall(world, Vector3(0, 0, 10.0), 0.0, "W.W.W")
	Hall.prop(world, "workbench", Vector3(-0.3, 0, -1.75), PI)
	Hall.prop(world, "workbench", Vector3(-5.2, 0, -4.3), PI)
	Hall.prop(world, "lamp", Vector3(-3.0, 0, -4.6), 0.0, Vector3.ONE * 1.15)
	Hall.prop(world, "lamp", Vector3(3.0, 0, -4.6), 0.0, Vector3.ONE * 1.15)
	barrel = Hall.prop(world, "barrel_target", Vector3(4.8, 0, -2.1), PI / 2)
	Hall.prop(world, "barrel_target", Vector3(6.6, 0, -4.2), PI - 0.4)
	for s in [[-3.0, 1.2, 0], [-2.2, 2.5, 1], [-0.2, 2.6, 2], [0.9, 2.0, 3], [1.9, 2.7, 4], [2.9, 2.0, 5], [-3.7, 2.3, 4], [0.4, 3.6, 0], [-1.2, 3.7, 3]]:
		crowd.append(Hall.student(world, s[2], Vector3(s[0], 0, s[1]), Vector3(0.6, 0, -2.2), 0.96))
	_dust()


func _set_dorm() -> void:
	Hall.stone_floor(world)
	Hall.wall(world, Vector3(0, 0, -3.2), PI, "...")
	for sx in [-1.0, 1.0]:
		Hall.wall(world, Vector3(sx * 4.6, 0, 1.0), sx * PI / 2, "...")
	Hall.prop(world, "night_window", Vector3(-1.35, 0.9, -2.65), PI)
	Hall.prop(world, "pl_bed", Vector3.ZERO, PI, Vector3(1.75, 1.75, 1.95))
	Hall.prop(world, "quilt", Vector3(0, 0.99, 0.60), PI, Vector3(1.08, 1.4, 0.92)).rotation.x = -0.07
	Hall.prop(world, "lamp", Vector3(1.9, 0, -1.6), 0.0, Vector3.ONE * 0.9)
	Hall.prop(world, "primer", Vector3(-1.5, 0.0, 0.2), 0.6, Vector3.ONE)


func _set_arena() -> void:
	arena = Arena.new()
	world.add_child(arena)
	arena.build(2, 0, 2)
	crowd = arena.crowd
	Hall.wall(world, Vector3(0, 0, 17.0), 0.0, "BWBWBWBWB")            # 對戰時鏡頭那一側，平常看不到
	for sx in [-1.0, 1.0]:
		Hall.wall(world, Vector3(sx * 18.2, 0, 12.0), sx * PI / 2, "BWB")
	for s in [[-2.3, 10.5, 1], [-3.3, 10.3, 4], [-4.9, 9.5, 2], [4.8, 9.6, 0], [5.8, 9.0, 3], [-6.1, 8.7, 5]]:
		crowd.append(Hall.student(world, s[2], Vector3(s[0], 0, s[1]), Vector3(0, 0, 0.5), 0.95))

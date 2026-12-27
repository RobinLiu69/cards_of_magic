extends Node
const Body := preload("res://scripts/battle/body.gd")
## 程序動畫：依骨頭名稱替任何一種骨架加上待機、移動、攻擊、施法、受擊動作。
## 骨頭命名慣例見 scripts/modelkit（fleg_/bleg_ 腿、tail1.. 尾、wing_ 翅、arm_/fore_/hand_ 手、ear_、head、jaw、spin…）。

var skel: Skeleton3D
var rig := "object"
var idx := {}
var rest := {}
var t := 0.0
var rate := 1.0
var action := ""
var act_t := 0.0
var act_len := 0.6
var gait := 0.0            # 0–1：奔跑
var hurt := 0.0
var look := 0.0
var look_goal := 0.0
var look_wait := 1.0
var energy := 1.0          # 待機動作幅度
var fold := 0.0            # 翅膀平時往後收多少（太寬的才需要，見 body.gd）
var tails: Array = []
var frozen := false        # 肖像用：固定姿勢
var kneel := 0.0           # 目標值：1＝單膝跪地
var _kn := 0.0
var _walk := 0.0           # 剩下多少秒在走動
var sit := 0.0             # 目標值：1＝坐在椅凳上、2＝跌坐在地上
var _st := 0.0
var bow := 0.0             # 目標值：1＝深深鞠躬
var _bw := 0.0
var soles: Array = []      # 貼近地面的點（body.gd）：動作再大，腳也不會插進地板
var ground_y := 0.0        # 骨架節點原本的高度
var legs := {}             # 人形腿的長度與膝蓋方向（兩節反向運動學）


func setup(d: Dictionary) -> void:
	skel = d["skeleton"]
	rig = d["rig"]
	ground_y = skel.position.y
	if not d.get("floating", false) and rig in ["quad", "biped", "object"]:
		soles = Body.soles(d["mesh"], skel)
	t = randf() * 20.0
	rate = randf_range(0.92, 1.08)
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i)
		idx[n] = i
		rest[n] = skel.get_bone_rest(i).origin
	var i := 1
	while idx.has("tail%d" % i):
		tails.append("tail%d" % i)
		i += 1
	for s in ["_r", "_l"]:
		if rest.has("leg_up" + s) and rest.has("leg_lo" + s) and rest.has("foot" + s):
			var hip: Vector3 = rest["hips"] + rest["leg_up" + s]
			var ankle: Vector3 = hip + rest["leg_lo" + s] + rest["foot" + s]
			var ax := (ankle - hip).normalized()
			var kv: Vector3 = rest["leg_lo" + s]
			var pole := kv - ax * kv.dot(ax)
			legs[s] = {"ankle": ankle, "pole": pole.normalized() if pole.length() > 0.012 else Vector3(0, 0, -1)}
	_process(0.0)


func has(n: String) -> bool:
	return idx.has(n)


func _r(n: String, x: float, y := 0.0, z := 0.0) -> void:
	if idx.has(n):
		skel.set_bone_pose_rotation(idx[n], Quaternion.from_euler(Vector3(x, y, z)))


func _p(n: String, off: Vector3) -> void:
	if idx.has(n):
		skel.set_bone_pose_position(idx[n], rest[n] + off)


func _s(n: String, s: Vector3) -> void:
	if idx.has(n):
		skel.set_bone_pose_scale(idx[n], s)


## 動作：attack（近戰）、cast（施法）、cheer、hit
func play(name: String, length := 0.6) -> void:
	if name == "hit":
		hurt = 1.0
		return
	action = name
	act_t = 0.0
	act_len = maxf(length, 0.05)


## 立刻變成目標的姿勢，不演過程
func settle() -> void:
	_kn = kneel
	_st = sit
	_bw = bow
	_process(0.0)


func walk(sec: float) -> void:
	_walk = maxf(_walk, sec)


static func _bump(x: float, a: float, b: float, c: float) -> float:
	## 從 a 升到 b、再於 c 落回 0
	if x <= a or x >= c:
		return 0.0
	return smoothstep(a, b, x) if x < b else 1.0 - smoothstep(b, c, x)


func _process(delta: float) -> void:
	if skel == null or frozen:
		return
	t += delta * rate
	hurt = move_toward(hurt, 0.0, delta * 3.2)
	_kn = move_toward(_kn, kneel, delta * 1.8)
	_st = move_toward(_st, sit, delta * 2.6)
	_bw = move_toward(_bw, bow, delta * 1.5)
	_walk = maxf(_walk - delta, 0.0)
	var k := -1.0
	if action != "":
		act_t += delta
		k = act_t / act_len
		if k >= 1.0:
			action = ""
			k = -1.0
	look_wait -= delta
	if look_wait <= 0.0:
		look_wait = randf_range(1.2, 4.0)
		look_goal = randf_range(-0.35, 0.35) if randf() < 0.65 else 0.0
	look = lerpf(look, look_goal, minf(delta * 4.0, 1.0))
	match rig:
		"quad":
			_quad(k)
		"bird":
			_bird(k)
		"spirit":
			_spirit(k)
		"mage", "crowd":
			_mage(k)
		"biped":
			_biped(k)
		"static":
			pass
		_:
			_object(k)
	_common(k)
	if not soles.is_empty():
		var low := 0.0
		for q in soles:
			low = minf(low, (skel.get_bone_global_pose(q[0]) * (q[1] as Vector3)).y)
		skel.position.y = ground_y - low * skel.scale.y


func _common(_k: float) -> void:
	# 尾巴與鍊狀部位：一節帶一節
	for i in tails.size():
		var ph := t * (5.2 if rig == "quad" else 2.4) * (1.0 + gait) - i * 0.75
		var amp := (0.16 + 0.05 * i) * energy * (1.0 + hurt)
		if rig == "quad":
			_r(tails[i], sin(t * 1.3 - i * 0.6) * 0.06 - gait * 0.2 / (i + 1), sin(ph) * amp, 0)
		else:
			_r(tails[i], sin(ph) * amp * 0.8, 0, cos(ph * 0.8) * amp * 0.7)
	if idx.has("ear_r"):
		var tw := pow(maxf(sin(t * 1.7), 0.0), 24.0) * 0.4
		var tw2 := pow(maxf(sin(t * 1.3 + 2.0), 0.0), 24.0) * 0.4
		_r("ear_r", hurt * 0.5 + gait * 0.4, tw, 0)
		_r("ear_l", hurt * 0.5 + gait * 0.4, -tw2, 0)
	for n in ["spin", "spin2", "spin3"]:
		if idx.has(n):
			_r(n, 0, t * (0.9 if n == "spin" else (-1.2 if n == "spin2" else 1.6)), 0)
	for i in range(1, 7):
		var hn := "orbit%d" % i
		if not idx.has(hn):
			break
		_p(hn, Vector3(0, sin(t * 1.6 + i * 1.3) * 0.05, 0))
		_r(hn, sin(t * 0.9 + i) * 0.2, t * 0.4 + i, cos(t * 0.8 + i) * 0.2)
	if idx.has("jaw") and rig != "quad":
		_r("jaw", -0.05 - 0.05 * sin(t * 2.0) - hurt * 0.4, 0, 0)


func _quad(k: float) -> void:
	var br := sin(t * 2.1)
	var atk := 0.0
	var rear := 0.0
	if action == "attack" or action == "cast":
		rear = _bump(k, 0.0, 0.22, 0.45)
		atk = _bump(k, 0.18, 0.42, 1.0)
	gait = lerpf(gait, 1.0 if (action == "attack" and k > 0.12 and k < 0.9) or _walk > 0.0 else 0.0, 0.25)
	var g := t * 15.0
	var bob := absf(sin(g * 0.5)) * 0.06 * gait
	_p("hips", Vector3(0, br * 0.006 + bob - hurt * 0.05, 0))
	_r("hips", rear * 0.28 - atk * 0.12 - hurt * 0.1, 0, 0)
	_r("chest", rear * 0.22 - atk * 0.16 + br * 0.012, look * 0.12, 0)
	_s("chest", Vector3.ONE * (1.0 + br * 0.012))
	_r("neck", br * 0.02 + rear * 0.2 - atk * 0.35 + hurt * 0.3, look * 0.5, 0)
	_r("head", -br * 0.02 + atk * 0.3 - rear * 0.1 + hurt * 0.2, look * 0.6, look * 0.15)
	_r("jaw", -atk * 0.6 - hurt * 0.3, 0, 0)
	var shift := sin(t * 0.8) * 0.03
	for s in ["_r", "_l"]:
		var sg := 1.0 if s == "_r" else -1.0
		var f := sin(g + (0.0 if s == "_r" else 0.7)) * gait
		var b := sin(g + PI * 0.9 + (0.0 if s == "_r" else 0.7)) * gait
		_r("fleg_up" + s, f * 0.75 - rear * 0.9 - atk * 0.3 + shift * sg, 0, 0)
		_r("fleg_lo" + s, maxf(-f, 0.0) * 0.9 + rear * 1.0, 0, 0)
		_r("bleg_up" + s, b * 0.7 - rear * 0.25 + atk * 0.35 - shift * sg, 0, 0)
		_r("bleg_lo" + s, maxf(b, 0.0) * -0.6, 0, 0)
		_r("bleg_ft" + s, maxf(-b, 0.0) * 0.6, 0, 0)


func _bird(k: float) -> void:
	var atk := _bump(k, 0.1, 0.4, 1.0) if action != "" else 0.0
	var f := t * (9.0 + atk * 9.0)
	_p("hips", Vector3(0, sin(f) * 0.05, 0))
	_r("hips", -atk * 0.6 + hurt * 0.4, 0, look * 0.2)
	_r("head", atk * 0.3 + sin(t * 3.0) * 0.05, look, 0)
	_r("jaw", -atk * 0.6 - hurt * 0.4, 0, 0)
	for s in ["_r", "_l"]:
		var sg := 1.0 if s == "_r" else -1.0
		_r("wing1" + s, 0, sg * (atk * 0.3 * (1.0 - fold) - fold), sg * (0.15 + sin(f) * 0.62))
		_r("wing2" + s, 0, atk * 0.2 * sg, sg * (0.05 + sin(f - 0.9) * 0.55))
	_r("fan", sin(f * 0.5) * 0.12 + atk * 0.4, 0, 0)


func _spirit(k: float) -> void:
	var atk := 0.0
	var wind := 0.0
	if action != "":
		wind = _bump(k, 0.0, 0.2, 0.42)
		atk = _bump(k, 0.2, 0.42, 1.0)
	var b := sin(t * 1.8)
	_p("hips", Vector3(0, b * 0.05 + wind * 0.08, wind * 0.1 - atk * 0.12))
	_r("hips", wind * 0.25 - atk * 0.35 + hurt * 0.35, sin(t * 0.7) * 0.10, sin(t * 0.9) * 0.05)
	_r("chest", b * 0.03 + wind * 0.15 - atk * 0.2, 0, 0)
	_r("head", -b * 0.04 + atk * 0.2 + hurt * 0.2, look * 0.7, look * 0.12)
	for s in ["_r", "_l"]:
		var sg := 1.0 if s == "_r" else -1.0
		_r("arm" + s, -wind * 0.8 + atk * 1.0 - 0.05 * b, sg * atk * 0.4, sg * (sin(t * 1.8 + 0.6) * 0.08 + wind * 0.4))
		_r("fore" + s, wind * 0.6 - atk * 0.2 + sin(t * 1.8 + 1.4) * 0.1, 0, 0)
		_r("wing1" + s, 0, sg * (sin(t * 2.2) * 0.22 * (1.0 - fold * 0.7) + atk * 0.6 * (1.0 - fold) - fold), sg * sin(t * 2.2 + 0.5) * 0.10)
		_r("wing2" + s, 0, sg * (sin(t * 2.2 - 0.7) * 0.2 + atk * 0.3), 0)


func _mage(k: float) -> void:
	var up := 0.0
	var thrust := 0.0
	if action == "attack" or action == "cast":
		up = _bump(k, 0.0, 0.28, 0.5)
		thrust = _bump(k, 0.3, 0.48, 1.0)
	var cheer := 0.0
	if action == "cheer":
		cheer = sin(clampf(k, 0.0, 1.0) * PI)
	var b := sin(t * 1.7)
	var hop := absf(sin(t * 9.0)) * 0.10 * cheer
	var kn := _kn * _kn * (3.0 - 2.0 * _kn)
	gait = lerpf(gait, 1.0 if _walk > 0.0 else 0.0, 0.3)
	var hip_h: float = rest["hips"].y if rest.has("hips") else 0.9
	var chair := clampf(_st, 0.0, 1.0)
	var ground := clampf(_st - 1.0, 0.0, 1.0)
	var bw := _bw * _bw * (3.0 - 2.0 * _bw)
	var hips := Vector3(sin(t * 0.6) * 0.016, b * 0.007 - 0.012 + hop + up * 0.015 - thrust * 0.055 - hurt * 0.05 - (kn + chair) * hip_h * 0.44 - ground * hip_h * 0.38,
		up * 0.05 - thrust * 0.13 + hurt * 0.07 + kn * 0.03)
	var hr := Vector3(hurt * 0.10 + up * 0.05 - thrust * 0.10 - kn * 0.18 - bw * 0.42 + ground * 0.16, sin(t * 0.5) * 0.03 - thrust * 0.22, 0)
	_p("hips", hips)
	_r("hips", hr.x, hr.y, hr.z)
	_p("skirt", Vector3(sin(t * 0.6) * 0.006, 0, -thrust * 0.02))
	_r("skirt", sin(t * 1.2) * 0.02 + thrust * 0.16 + kn * 0.25 + chair * 1.05 + ground * 0.2 - hr.x * 0.7, 0, sin(t * 0.9) * 0.025)
	_r("chest", b * 0.012 + up * 0.16 - thrust * 0.16 + hurt * 0.25 - kn * 0.42 - bw * 0.52, -thrust * 0.16, sin(t * 0.6) * 0.015)
	_s("chest", Vector3(1, 1.0 + b * 0.006, 1.0 + b * 0.012))
	_r("head", -b * 0.015 + up * 0.12 + thrust * 0.14 - hurt * 0.25 - kn * 0.42 - bw * 0.35 - ground * 0.2, look * 0.8 * (1.0 - kn) + thrust * 0.34, look * 0.1)
	_r("arm_r", up * 1.3 + thrust * 1.05 + b * 0.02 + cheer * 0.5 + kn * 0.35, 0, up * 0.3 + cheer * 0.2)
	_r("fore_r", up * 0.5 - thrust * 0.15 + b * 0.02, 0, 0)
	_r("hand_r", -up * 0.5 - thrust * 0.65 + kn * 0.2, 0, 0)
	_r("arm_l", up * 0.5 + thrust * 0.55 - b * 0.03 + cheer * 1.0 + kn * 0.5, 0, -up * 0.35 - cheer * 0.2)
	_r("fore_l", up * 0.4 + sin(t * 1.7 + 1.0) * 0.05, 0, 0)
	_r("cape", -0.05 - sin(t * 1.3) * 0.05 - thrust * 0.4 - hop + kn * 0.4 + bw * 0.85, 0, sin(t * 0.8) * 0.03)
	_r("cape2", -sin(t * 1.3 - 0.8) * 0.07 - thrust * 0.25, 0, sin(t * 0.8 - 0.6) * 0.04)
	# 腳踩在原地；出手時左腳往前踏一步，跪下時右膝著地
	var hx := Transform3D(Basis.from_euler(hr), rest.get("hips", Vector3.ZERO) + hips)
	var step := _bump(k, 0.12, 0.44, 1.0) if thrust > 0.0 or up > 0.0 else 0.0
	var g := t * 13.0
	_leg("_l", hx, Vector3(0, sin(clampf(step, 0.0, 1.0) * PI) * 0.05 + hop + maxf(sin(g), 0.0) * 0.10 * gait, -step * 0.17 - kn * 0.20 - (chair * 0.40 + ground * 0.32) + cos(g) * 0.12 * gait), 0.0)
	_leg("_r", hx, Vector3(0, hop + maxf(-sin(g), 0.0) * 0.10 * gait + kn * 0.05, kn * 0.34 - (chair * 0.36 + ground * 0.22) - cos(g) * 0.12 * gait + step * 0.02), kn * 0.9 + step * 0.12)


## 兩節反向運動學：讓腳踝停在（原位＋off），膝蓋朝靜止時的方向彎；toe 是踮腳的角度
func _leg(s: String, hx: Transform3D, off: Vector3, toe: float) -> void:
	if not legs.has(s):
		return
	var u0: Vector3 = rest["leg_lo" + s]
	var l0: Vector3 = rest["foot" + s]
	var l1 := u0.length()
	var l2 := l0.length()
	var a: Vector3 = hx * (rest["leg_up" + s] as Vector3)
	var b: Vector3 = legs[s]["ankle"] + off
	var d := b - a
	var dist := clampf(d.length(), absf(l1 - l2) + 0.02, (l1 + l2) * 0.9995)
	var dir := d.normalized()
	var pole: Vector3 = legs[s]["pole"]
	pole = (pole - dir * pole.dot(dir)).normalized()
	var ca := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var knee := a + dir * ca * l1 + pole * sqrt(1.0 - ca * ca) * l1
	var q1 := Quaternion(u0.normalized(), (knee - a).normalized())
	var q2 := Quaternion(l0.normalized(), (a + dir * dist - knee).normalized())
	var hq := hx.basis.get_rotation_quaternion()
	skel.set_bone_pose_rotation(idx["leg_up" + s], hq.inverse() * q1)
	skel.set_bone_pose_rotation(idx["leg_lo" + s], q1.inverse() * q2)
	skel.set_bone_pose_rotation(idx["foot" + s], q2.inverse() * Quaternion(Vector3.RIGHT, -toe))


func _biped(k: float) -> void:
	var wind := 0.0
	var atk := 0.0
	if action != "":
		wind = _bump(k, 0.0, 0.24, 0.44)
		atk = _bump(k, 0.22, 0.42, 1.0)
	var b := sin(t * 2.0)
	_p("hips", Vector3(0, -0.012 + b * 0.012 + wind * 0.05 - hurt * 0.04, 0))
	_r("hips", wind * 0.15 - atk * 0.2 + hurt * 0.2, sin(t * 0.7) * 0.05, 0)
	_r("chest", b * 0.02 + wind * 0.25 - atk * 0.3, wind * 0.2 - atk * 0.3, 0)
	_r("head", -b * 0.02 - hurt * 0.2 + atk * 0.2, look * 0.8, look * 0.15)
	_r("head2", -b * 0.03 - hurt * 0.2 + atk * 0.2, -look * 0.6, -look * 0.2)
	_r("jaw", -atk * 0.6 - hurt * 0.4 - 0.04, 0, 0)
	for s in ["_r", "_l"]:
		var sg := 1.0 if s == "_r" else -1.0
		var lead := 1.0 if s == "_r" else 0.6
		_r("arm" + s, wind * 1.5 * lead + atk * 0.8 * lead + sin(t * 2.0 + sg) * 0.04, 0, sg * (0.03 * b + wind * 0.4))
		_r("fore" + s, wind * 0.6 + atk * 0.3, 0, 0)
		_r("leg_up" + s, sin(t * 2.0) * 0.015 + atk * 0.25 * sg, 0, 0)
		_r("wing1" + s, 0, sg * (0.1 + sin(t * 1.6) * 0.14 + atk * 0.5), 0)
		_r("wing2" + s, 0, sg * (sin(t * 1.6 - 0.8) * 0.12), 0)
	_r("cape", -sin(t * 1.3) * 0.05 - atk * 0.4, 0, 0)


func _object(k: float) -> void:
	var atk := _bump(k, 0.0, 0.35, 1.0) if action != "" else 0.0
	_p("body", Vector3(0, sin(t * 1.5) * 0.03 + atk * 0.12, 0))
	_r("body", hurt * 0.12 * sin(t * 40.0) - atk * 0.12, 0, sin(t * 0.8) * 0.02)
	for s in ["_r", "_l"]:
		var sg := 1.0 if s == "_r" else -1.0
		_r("wing1" + s, 0, sg * (sin(t * 1.2) * 0.07 + atk * 0.35 * (1.0 - fold) - fold), 0)
		_r("door" + s, 0, sg * (0.25 + sin(t * 0.7) * 0.08 + atk * 0.7), 0)
		_r("arm" + s, atk * 0.6, 0, 0)
	_r("head", 0, look * 0.4, 0)

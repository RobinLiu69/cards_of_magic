extends RefCounted
## 模型實際佔多少空間：把蒙皮後的頂點依高度切成幾層，每一層記下 16 個方向最遠伸到哪裡。
## 近戰停在剛好碰到的距離、投射物停在身體表面、護罩剛好包住身體，都是查這裡。
## 數值是模型座標（面向 -Z、還沒乘上單位的縮放）；同一種模型只量一次。

const DIRS := 16
const LAYER := 0.2                   # 每層多高
const SAMPLES := 1600                # 最多看幾個頂點（登場時才量，不能卡到畫面）
const STRIKE := {"mage": 0.48, "crowd": 0.48, "object": 0.35}      # 攻擊動作在第幾成時伸到最遠
const STRIKE_DEFAULT := 0.42

const WIDEST := {"bird": 0.66, "spirit": 0.80, "object": 0.95}      # 兩側伸超過這麼寬、又有翅膀的，平時把翅膀往後收

static var _cache := {}              # card_id -> {"idle": 輪廓, "strike": 出手時的輪廓, "rush": 衝刺途中的輪廓, "fold": 翅膀收多少}


## 輪廓：{"rows": [PackedFloat32Array(16)], "top": 最高點, "r": 各方向最遠, "side"/"front"/"back": 往兩側、前、後各伸多遠,
## "egg": 剛好包住身體的橢球 {"mid": 中心, "semi": 三個半徑}, "ring": 剛好包住身體的橢圓柱 {"mid", "semi"}}
static func of(id: String, d: Dictionary, anim: Node) -> Dictionary:
	if _cache.has(id):
		anim.fold = _cache[id]["fold"]
		return _cache[id]
	var saved := {"action": anim.action, "act_t": anim.act_t, "act_len": anim.act_len, "t": anim.t, "gait": anim.gait, "look": anim.look, "look_goal": anim.look_goal}
	anim.look = 0.0
	anim.look_goal = 0.0
	var idle := _idle(d, anim)
	while anim.has("wing1_r") and idle["side"] > float(WIDEST.get(anim.rig, INF)) and anim.fold < 0.9:
		anim.fold += 0.15
		idle = _idle(d, anim)
	var strike := {}                                 # 出手前後的幾個瞬間合起來看
	var beat := _beat(anim)
	for off in [-0.08, 0.0, 0.12]:
		for i in 2:                                      # 翅膀搧上去和搧下來的樣子都要算
			anim.t = beat * (0.25 + 0.5 * i)
			anim.play("attack", 1.0)
			anim.act_t = strike_at(anim.rig) + off
			anim._process(0.0)
			strike = _merge(strike, _measure(d, SAMPLES / 2))
	var rush := _merge(idle.duplicate(true), strike)  # 衝過去的一路上：站著、出手、四條腿跑起來的樣子全部合起來
	if anim.rig == "quad":
		for i in 4:
			anim.play("attack", 1.0)
			anim.act_t = 0.6
			anim.gait = 1.0
			anim.t = TAU / 15.0 * i / 4
			anim._process(0.0)
			rush = _merge(rush, _measure(d, SAMPLES / 4))
	for k in saved:
		anim.set(k, saved[k])
	anim._process(0.0)
	_cache[id] = {"idle": idle, "strike": strike, "rush": rush, "fold": anim.fold}
	return _cache[id]


## 呼吸或搧翅膀一輪要多久（配合 creature_anim.gd）
static func _beat(anim: Node) -> float:
	return TAU / (9.0 if anim.rig == "bird" else 2.0)


## 待機的輪廓；身體一直在呼吸、搧翅膀，一輪的樣子都算進去，才不會剛好量到最瘦的那一刻
static func _idle(d: Dictionary, anim: Node) -> Dictionary:
	var out := {}
	var beat := _beat(anim)
	var beats := 4 if anim.has("wing1_r") else 2
	for i in beats:
		anim.t = beat * (float(i) / beats + 0.25)
		anim._process(0.0)
		out = _merge(out, _measure(d, SAMPLES / beats))
	return out


static func _merge(a: Dictionary, b: Dictionary) -> Dictionary:
	if a.is_empty():
		return b
	var rows: Array = a["rows"]
	for i in b["rows"].size():
		if i >= rows.size():
			rows.append((b["rows"][i] as PackedFloat32Array).duplicate())
			continue
		var row: PackedFloat32Array = rows[i]
		for k in DIRS:
			row[k] = maxf(row[k], b["rows"][i][k])
		rows[i] = row
	for k in ["top", "r", "side", "front", "back"]:
		a[k] = maxf(a[k], b[k])
	for k in ["egg", "ring"]:
		a[k]["semi"] = (a[k]["semi"] as Vector3).max(b[k]["semi"])
	return a


static func strike_at(rig: String) -> float:
	return STRIKE.get(rig, STRIKE_DEFAULT)


static func _measure(d: Dictionary, limit := SAMPLES) -> Dictionary:
	var mi: MeshInstance3D = d["mesh"]
	var skel: Skeleton3D = d["skeleton"]
	var pts := points(mi, skel, d["root"], limit)
	var rows: Array = []
	var top := 0.0
	var far := 0.0
	var side := 0.0
	var front := 0.0
	var back := 0.0
	for p in pts:
		top = maxf(top, p.y)
	for i in maxi(int(ceil(top / LAYER)), 1):
		var row := PackedFloat32Array()
		row.resize(DIRS)
		rows.append(row)
	for p in pts:
		var r := Vector2(p.x, p.z).length()
		far = maxf(far, r)
		side = maxf(side, absf(p.x))
		front = maxf(front, -p.z)
		back = maxf(back, p.z)
		var i := clampi(int(p.y / LAYER), 0, rows.size() - 1)
		var a := posmod(roundi(atan2(p.x, -p.z) / TAU * DIRS), DIRS)      # 0＝正前方，順時針
		rows[i][a] = maxf(rows[i][a], r)
	_fill(rows)
	var mid := Vector3(0, top * 0.5, (back - front) * 0.5)
	var semi := Vector3(maxf(side, 0.15), top * 0.5, maxf((front + back) * 0.5, 0.15))
	var egg := 1.0
	var ring := 1.0
	for p in pts:
		var q := (p - mid) / semi
		egg = maxf(egg, q.length())
		ring = maxf(ring, Vector2(q.x, q.z).length())
	return {"rows": rows, "top": top, "r": far, "side": side, "front": front, "back": back,
		"egg": {"mid": mid, "semi": semi * egg}, "ring": {"mid": mid, "semi": Vector3(semi.x * ring, semi.y, semi.z * ring)}}


## 兩腿之間、袍子背面這些剛好沒取到頂點的方向，用左右鄰居補起來，才不會被當成空的
static func _fill(rows: Array) -> void:
	for i in rows.size():
		var row: PackedFloat32Array = rows[i]
		var has := []
		for k in DIRS:
			if row[k] > 0.0:
				has.append(k)
		if has.is_empty():
			if i > 0:
				rows[i] = (rows[i - 1] as PackedFloat32Array).duplicate()
			continue
		var out := row.duplicate()
		for k in DIRS:
			if row[k] > 0.0:
				continue
			var a := 1
			while row[posmod(k - a, DIRS)] <= 0.0:
				a += 1
			var b := 1
			while row[posmod(k + b, DIRS)] <= 0.0:
				b += 1
			var gap := float(a + b)
			var chord := lerpf(row[posmod(k - a, DIRS)], row[posmod(k + b, DIRS)], a / gap) * cos(minf(gap * PI / DIRS, 1.35))
			out[k] = maxf(chord, 0.08)
		rows[i] = out


## 蒙皮後的頂點，最多取 limit 個（只看影響最大的那根骨頭，夠準又快）
static func points(mi: MeshInstance3D, skel: Skeleton3D, root: Node3D, limit := 1000000) -> PackedVector3Array:
	var out := PackedVector3Array()
	var total := 0
	for s in mi.mesh.get_surface_count():
		total += (mi.mesh as ArrayMesh).surface_get_array_len(s)
	var step := maxi(ceili(float(total) / limit), 1)
	var xf := []
	var base := _to_root(skel if skel != null else mi, root)
	if skel != null and mi.skin != null:
		for i in mi.skin.get_bind_count():
			var b := mi.skin.get_bind_bone(i)
			if b < 0:
				b = skel.find_bone(mi.skin.get_bind_name(i))
			xf.append(base * skel.get_bone_global_pose(b) * mi.skin.get_bind_pose(i))
	for s in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		if xf.is_empty() or arr[Mesh.ARRAY_BONES] == null:
			for i in range(0, vs.size(), step):
				out.append(base * vs[i])
			continue
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var n := bones.size() / vs.size()
		for i in range(0, vs.size(), step):
			var best := 0
			for k in range(1, n):
				if weights[i * n + k] > weights[i * n + best]:
					best = k
			out.append((xf[bones[i * n + best]] as Transform3D) * vs[i])
	return out


static func _to_root(n: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var c: Node = n
	while c != null and c != root:
		if c is Node3D:
			t = (c as Node3D).transform * t
		c = c.get_parent()
	return t


## 某個高度、第 dir 個方向伸多遠（0 是正前方）
static func reach(shape: Dictionary, y: float, dir: int) -> float:
	var rows: Array = shape["rows"]
	return rows[clampi(int(y / LAYER), 0, rows.size() - 1)][posmod(dir, DIRS)]


# ---------------------------------------------------------------- 腳底

static var _soles := {}              # 網格 -> [[骨頭編號, 在那根骨頭座標裡的點]…]

## 靠近地面的頂點各屬於哪根骨頭：動作做大了，用這些點看腳有沒有插進地板
static func soles(mi: MeshInstance3D, skel: Skeleton3D) -> Array:
	if mi == null or skel == null or mi.skin == null:
		return []
	if _soles.has(mi.mesh):
		return _soles[mi.mesh]
	var low := {}                                    # 骨頭 -> 幾個方向上最低的點
	for s in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		if arr[Mesh.ARRAY_BONES] == null:
			continue
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var n := bones.size() / vs.size()
		for i in range(0, vs.size(), 2):
			if vs[i].y > 0.32:
				continue
			var best := 0
			for k in range(1, n):
				if weights[i * n + k] > weights[i * n + best]:
					best = k
			var b := bones[i * n + best]
			if not low.has(b):
				low[b] = {}
			for q in 5:                              # 正下方，加上前後左右傾斜時會變成最低的點
				var dir: Vector3 = [Vector3(0, -1, 0), Vector3(0, -1, -0.9), Vector3(0, -1, 0.9), Vector3(-0.9, -1, 0), Vector3(0.9, -1, 0)][q]
				if not low[b].has(q) or vs[i].dot(dir) > (low[b][q] as Vector3).dot(dir):
					low[b][q] = vs[i]
	var out := []
	for i in mi.skin.get_bind_count():
		if not low.has(i):
			continue
		var bone := mi.skin.get_bind_bone(i)
		if bone < 0:
			bone = skel.find_bone(mi.skin.get_bind_name(i))
		var seen := []
		for q in low[i]:
			if not low[i][q] in seen:
				seen.append(low[i][q])
				out.append([bone, mi.skin.get_bind_pose(i) * (low[i][q] as Vector3)])
	_soles[mi.mesh] = out
	return out

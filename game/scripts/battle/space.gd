extends RefCounted
## 戰場上誰佔了哪裡：單位、裝置、高台、地形物件都是一塊「實體」，形狀來自 body.gd 量到的輪廓。
## 近戰的路線、投射物的弧線、護罩與藤蔓的大小都由這裡算，動畫才不會穿過別人的身體。
## 方位角一律是 atan2(x, -z)：0 朝 -Z，順時針。

const Body := preload("res://scripts/battle/body.gd")
const BITE := 0.07                   # 近戰命中時，爪子稍微碰進去一點才像打到
const CLEAR := 0.10                  # 從別人頭上過去時留的空隙
const TAIL := 0.20                   # 投射物剛出手時，尾巴拖在後面多長
const PULLS := [Vector2(0.42, 0.42), Vector2(0.30, 0.75), Vector2(0.62, 0.30)]      # 出發與抵達時各直走多遠
const AIR := 0.12                    # 撲過去時和旁邊的人多隔這麼遠：衝刺的手腳張得比站著寬
const STEPS := 32                    # 撲擊路線逐點檢查分幾段
const LIFTS := [0.0, 0.35, 0.7, 1.0, 1.35, 1.75]


static func solid(at: Vector3, yaw: float, k: float, shape: Dictionary, who = null) -> Dictionary:
	return {"at": at, "yaw": yaw, "k": k, "rows": shape["rows"], "shape": shape, "top": at.y + float(shape["top"]) * k, "r": float(shape["r"]) * k, "who": who}


## 圓柱形的東西：高台、地形物件
static func drum(at: Vector3, radius: float, height: float, who = null) -> Dictionary:
	return {"at": at, "yaw": 0.0, "k": 1.0, "rows": [], "shape": {}, "top": at.y + height, "r": radius, "who": who}


## 誰站在這個位置（腳下的中心點）；沒有人是 null
static func standing(solids: Array, p: Vector3):
	for s in solids:
		if not s["rows"].is_empty() and Vector2(p.x - s["at"].x, p.z - s["at"].z).length() < 0.15:
			return s
	return null


## 這個位置的地面多高：站在高台上就是高台的頂
static func floor_at(solids: Array, p: Vector3) -> float:
	for s in solids:
		if s["who"] is String and Vector2(p.x - s["at"].x, p.z - s["at"].z).length() < s["r"]:
			return s["top"]
	return 0.0


## 剛好包住身體的橢球（egg）或橢圓柱（ring）：{"mid": 世界座標的中心, "semi": 左右、上下、前後的半徑, "yaw"}
static func wrap(s: Dictionary, kind: String) -> Dictionary:
	var e: Dictionary = s["shape"][kind]
	return {"mid": s["at"] + ((e["mid"] as Vector3) * s["k"]).rotated(Vector3.UP, s["yaw"]), "semi": (e["semi"] as Vector3) * s["k"], "yaw": s["yaw"]}


static func bearing(v: Vector3) -> float:
	return atan2(v.x, -v.z)


## 世界高度 y、方位 b 上，身體伸到離中軸多遠
static func width(s: Dictionary, y: float, b: float) -> float:
	var at: Vector3 = s["at"]
	if y >= s["top"] or y < at.y:
		return 0.0
	var rows: Array = s["rows"]
	if rows.is_empty():
		return s["r"]
	var row: PackedFloat32Array = rows[clampi(int((y - at.y) / s["k"] / Body.LAYER), 0, rows.size() - 1)]
	return row[posmod(roundi((b + s["yaw"]) / TAU * Body.DIRS), Body.DIRS)] * s["k"]


## 方位 b 附近、世界高度 y0 到 y1 之間，身體最遠伸到哪裡（含伸出來的手和武器）
static func reach(s: Dictionary, y0: float, y1: float, b: float) -> float:
	var out := 0.0
	var y := maxf(y0, s["at"].y + 0.01)
	while y < minf(y1, s["top"]):
		for i in 3:
			out = maxf(out, width(s, y, b + (i - 1) * TAU / Body.DIRS))
		y += Body.LAYER * 0.8
	return out


## 一塊往兩邊各張開 half 的東西，要擺在方位 b 多遠的地方，才不會碰到世界高度 y0 到 y1 之間的身體
static func face(s: Dictionary, y0: float, y1: float, b: float, half: float) -> float:
	var out := 0.0
	var y := maxf(y0, s["at"].y + 0.01)
	while y < minf(y1, s["top"]):
		for i in range(-Body.DIRS / 4, Body.DIRS / 4 + 1):
			var a := i * TAU / Body.DIRS
			var w := width(s, y, b + a)
			if absf(sin(a)) * w <= half:
				out = maxf(out, cos(a) * w)
		y += Body.LAYER * 0.8
	return out


## 一個點陷進身體多深；在外面是 0
static func depth(s: Dictionary, p: Vector3) -> float:
	var v: Vector3 = p - s["at"]
	var d := Vector2(v.x, v.z).length()
	if d >= s["r"]:
		return 0.0
	return minf(maxf(width(s, p.y, bearing(v)) - d, 0.0), maxf(s["top"] - p.y, 0.0))


## 半徑 r 的東西要從 (x, z) 上方經過，至少得多高；碰不到就是 -INF
static func crest(s: Dictionary, x: float, z: float, r: float) -> float:
	var at: Vector3 = s["at"]
	var v := Vector2(x - at.x, z - at.z)
	var d := v.length()
	if d >= s["r"] + r:
		return -INF
	var rows: Array = s["rows"]
	if rows.is_empty():
		return s["top"]
	var b: float = (atan2(v.x, -v.y) + s["yaw"]) / TAU * Body.DIRS
	var span := Body.DIRS / 2 if d <= r else ceili(asin(r / d) / TAU * Body.DIRS)
	for i in range(rows.size() - 1, -1, -1):
		var row: PackedFloat32Array = rows[i]
		for j in range(-span, span + 1):
			var c := roundi(b) + j
			var w: float = row[posmod(c, Body.DIRS)] * s["k"]
			if w > 0.0 and w * cos((c - b) * TAU / Body.DIRS) + r > d:
				return minf(at.y + (i + 1) * Body.LAYER * s["k"], s["top"])
	return -INF


const BINS := 40                     # 正面輪廓切成幾格
const BIN := 0.1                     # 每格多寬


## 從某個方向看過去的正面輪廓：每一層、每個側向位置伸出多遠（碰不到是 -INF）。turn 是把方向轉到正面的角度；算過的留著
static func _profile(s: Dictionary, turn: float) -> Array:
	var q := posmod(roundi(turn / TAU * 64.0), 64)
	var shape: Dictionary = s["shape"]
	if not shape.has("faces"):
		shape["faces"] = {}
	var key := q + roundi(float(s["k"]) * 100.0) * 64
	if shape["faces"].has(key):
		return shape["faces"][key]
	var out := []
	var half := PI / Body.DIRS
	for row: PackedFloat32Array in s["rows"]:
		var bins := PackedFloat32Array()
		bins.resize(BINS)
		bins.fill(-INF)
		for d in Body.DIRS:
			var r: float = row[d] * s["k"]
			if r <= 0.0:
				continue
			var mid := d * TAU / Body.DIRS + q * TAU / 64.0
			for e in 5:                                        # 每個方向是一小段圓弧
				var ang := mid + half * (e - 2) * 0.5
				var i := clampi(int(sin(ang) * r / BIN + BINS * 0.5), 0, BINS - 1)
				bins[i] = maxf(bins[i], cos(ang) * r)
		var lo := 0                                            # 圓弧之間的空格補起來
		while lo < BINS and bins[lo] == -INF:
			lo += 1
		var last := lo
		for i in range(lo + 1, BINS):
			if bins[i] == -INF:
				continue
			for j in range(last + 1, i):
				bins[j] = lerpf(bins[last], bins[i], float(j - last) / (i - last))
			last = i
		out.append(bins)
	shape["faces"][key] = out
	return out


## 兩個身體的中心至少要隔多遠才不會重疊（a 在 b 的方位 b_to_a 上）；高度完全錯開時是 0
static func touch(a: Dictionary, b: Dictionary, b_to_a: float) -> float:
	var need := 0.0
	var ay: float = a["at"].y
	var by: float = b["at"].y
	var mine := _profile(a, -a["yaw"] - b_to_a - PI)
	var other: Array = [] if b["rows"].is_empty() else _profile(b, -b["yaw"] - b_to_a)
	var tall: float = Body.LAYER * a["k"]
	for i in mine.size():
		var low := ay + i * tall
		if low + tall <= by:
			continue
		if low >= b["top"]:
			break
		var bins: PackedFloat32Array = mine[i]
		if other.is_empty():
			for j in BINS:
				var lat := (j - BINS * 0.5 + 0.5) * BIN
				if bins[j] > -INF and absf(lat) < b["r"]:
					need = maxf(need, bins[j] + sqrt(b["r"] * b["r"] - lat * lat))
			continue
		var r0 := clampi(int((low - by + 0.02) / b["k"] / Body.LAYER), 0, other.size() - 1)
		var r1 := clampi(int((low + tall - by - 0.02) / b["k"] / Body.LAYER), 0, other.size() - 1)
		for r in range(r0, r1 + 1):
			var face: PackedFloat32Array = other[r]
			for j in BINS:                                     # a 的左邊對到 b 的右邊
				var both := bins[j] + face[BINS - 1 - j]
				if both > need:
					need = both
	return need


## 兩個身體重疊多少（公尺）；沒碰到是 0。air 是還要再隔開多遠才算沒碰到
static func overlap(a: Dictionary, b: Dictionary, air := 0.0) -> float:
	var v: Vector3 = a["at"] - b["at"]
	var d := Vector2(v.x, v.z).length()
	if d >= a["r"] + b["r"] + air or a["at"].y >= b["top"] or b["at"].y >= a["top"]:
		return 0.0
	var need := touch(a, b, bearing(v))
	return maxf(need + air - d, 0.0) if need > 0.0 else 0.0


# ---------------------------------------------------------------- 弧線

## 弧線在 t 的高度係數：power 越大，中段越平、兩頭越陡
static func bump(t: float, power: float) -> float:
	return 1.0 - pow(absf(2.0 * t - 1.0), power)


## needs 是一串（t, 比直線至少高多少）：找出最矮、又全部跳得過去的弧
static func rise(needs: PackedVector2Array, least: float) -> Dictionary:
	var best := {"rise": INF, "power": 2.0}
	for power in [2.0, 3.0, 5.0, 8.0]:
		var h := least
		for n in needs:
			h = maxf(h, n.y / maxf(bump(n.x, power), 0.05))
		if h * (1.0 + power * 0.03) < best["rise"] * (1.0 + best["power"] * 0.03):
			best = {"rise": h, "power": power}
	return best


## 投射物（半徑 r、尖端往前伸 tip、上下各張開 span、左右各張開 side）從 from 飛到 to：從施法者身體外面出發、停在目標的表面，途中從其他東西上方飛過去。
## to 在誰的身體裡，誰就是目標。回傳的路線用 along() 取得途中的位置；start／stop 是真正出發與命中的點
static func route(from: Vector3, to: Vector3, r: float, arc: float, solids: Array, tip := 0.0, span := 0.0, side := 0.0) -> Dictionary:
	var src = _holder(solids, from)
	var dst = _holder(solids, to)
	var a := from
	var b := to
	var own: bool = src != null and src == dst
	if own:                                                # 打在自己身上：從身前繞一個弧，落在頭頂
		a = leave(src, from, from + Vector3(0.5 if from.x < 0.0 else -0.5, 0.2, 0.6).normalized() * 2.5)
		b = Vector3(src["at"].x, src["top"] + r, src["at"].z)
		arc = maxf(arc, 0.6)
		dst = null
	else:
		if src != null:
			a = leave(src, from, from.lerp(to, 0.35) + Vector3(0, arc * bump(0.2, 2.0), 0))
		if dst != null:
			b = enter(dst, a, to)
	var needs := PackedVector2Array()
	for i in range(1, 24):
		var t := i / 24.0
		var p := a.lerp(b, t)
		for s in solids:
			if (s == src and not (own and t > 0.12)) or s == dst:
				continue
			var c := crest(s, p.x, p.z, r)
			if c > -INF and c + r + CLEAR > p.y and t > 0.05 and t < 0.95:
				needs.append(Vector2(t, c + r + CLEAR - p.y))
	var h := rise(needs, arc)
	var path := {"from": a, "to": b, "rise": h["rise"], "power": h["power"], "begin": 0.0, "end": 1.0}
	# 弧線會從高處斜斜進出，可能先擦過伸出來的手或帽子：從真的離開身體的地方出發，一碰到對方就停
	var begin := 0.0
	var end := 1.0
	var own_body := [src] if src != null else solids.filter(func(s): return s != dst and s["who"] is int and Vector2(from.x - s["at"].x, from.z - s["at"].z).length() < 0.9)
	for i in (31 if not own_body.is_empty() else 0):
		var t := i / 30.0 * 0.45
		var p := along(path, t)
		var back := (along(path, t + 0.03) - p).normalized() * TAIL
		var wing := back.cross(Vector3.UP).normalized() * minf(r, 0.12)
		for s in own_body:                                 # 拖在後面的尾巴、左右兩側也要離開身體
			if depth(s, p) > 0.02 or depth(s, p - back) > 0.02 or depth(s, p - back + wing) > 0.02 or depth(s, p - back - wing) > 0.02:
				begin = t + 0.015
	for i in 81:
		var t := 0.3 + i / 80.0 * 0.7
		if dst != null and _pokes(dst, path, t, tip, span, side):
			end = maxf(t - 0.00875, 0.3)
			break
	path["begin"] = begin
	path["end"] = maxf(end, begin + 0.02)
	path["start"] = along(path, 0.0)
	path["stop"] = along(path, 1.0)
	path["hit"] = path["stop"] + (along(path, 1.0) - along(path, 0.97)).normalized() * tip
	return path


static func _pokes(s: Dictionary, path: Dictionary, t: float, tip: float, span: float, side: float) -> bool:
	var p := along(path, t)
	var dir := (p - along(path, t - 0.03)).normalized()
	for way: Vector3 in [dir, Vector3(dir.x, 0, dir.z).normalized()]:
		for i in ([0] if span <= 0.0 else [0, -1, 1, -0.5, 0.5]):
			if depth(s, p + way * tip + Vector3(0, span * i, 0)) > 0.02:
				return true
		if side > 0.0:                                         # 兩隻手臂中間的縫比投射物窄，就停在手臂前面
			var wing := way.cross(Vector3.UP).normalized() * side
			for k in [-1.0, 1.0]:
				if depth(s, p + wing * k) > 0.02 or depth(s, p + way * tip * 0.5 + wing * k) > 0.02:
					return true
	return false


## 從 s 的身上彈到旁邊：弧線高到不會穿過 s 的身體
static func hop(from: Vector3, to: Vector3, r: float, s: Dictionary, least: float) -> Dictionary:
	var needs := PackedVector2Array()
	for i in range(1, 16):
		var t := i / 16.0
		var p := from.lerp(to, t)
		var c := crest(s, p.x, p.z, r)
		if c > -INF and t < 0.93:
			needs.append(Vector2(t, minf(c + r, from.y + 0.25) - p.y))
	var h := rise(needs, least)
	return {"from": from, "to": to, "rise": h["rise"], "power": h["power"]}


## 離 p 最近的身體表面：{"s": 誰, "out": 表面朝外的水平方向}；附近沒有人是空的
static func skin(solids: Array, p: Vector3, within := 0.45) -> Dictionary:
	var best := {}
	for s in solids:
		if s["rows"].is_empty() or p.y > s["top"] + within or p.y < s["at"].y - 0.1:
			continue
		var v := Vector3(p.x - s["at"].x, 0, p.z - s["at"].z)
		var gap := v.length() - width(s, minf(p.y, s["top"] - 0.05), bearing(v))
		if gap < within:
			within = gap
			best = {"s": s, "out": v.normalized() if v.length() > 0.05 else Vector3(0, 0, 1)}
	return best


static func along(path: Dictionary, t: float) -> Vector3:
	t = lerpf(path.get("begin", 0.0), path.get("end", 1.0), t)
	return (path["from"] as Vector3).lerp(path["to"], t) + Vector3(0, path["rise"] * bump(t, path["power"]), 0)


static func _holder(solids: Array, p: Vector3):
	var best = null
	var most := 0.02
	for s in solids:
		var d := depth(s, p)
		if not s["rows"].is_empty() and Vector2(p.x - s["at"].x, p.z - s["at"].z).length() < 0.25 and p.y >= s["at"].y and p.y < s["top"]:
			d = maxf(d, 0.4)                                       # 貼著中軸一定是在身體裡
		if d > most:
			most = d
			best = s
	return best


## 從外面的 a 往裡面的 b 走，碰到表面的那一點
static func enter(s: Dictionary, a: Vector3, b: Vector3) -> Vector3:
	var last := a
	for i in range(1, 33):
		var p := a.lerp(b, i / 32.0)
		if depth(s, p) > 0.01:
			return last
		last = p
	return b


## 從裡面的 a 往外面的 b 走，離開身體的那一點
static func leave(s: Dictionary, a: Vector3, b: Vector3) -> Vector3:
	for i in 33:
		var p := a.lerp(b, i / 32.0)
		if depth(s, p) <= 0.0:
			return p
	return b


# ---------------------------------------------------------------- 近戰

## 撲擊的路線。me：攻擊者站在原位的實體；strike：攻擊動作伸到最遠時的輪廓；rush：途中所有樣子合起來的輪廓；front：攻擊者面向哪裡；
## foe：目標；foe_front：目標面向哪裡；solids：場上其他所有實體；limit：場地半徑。
## 回傳 {from, a, b, to, rise, power, yaw, length}：三次貝茲曲線加上一道弧，用 pose() 取得途中的位置與方向
static func pounce(me: Dictionary, strike: Dictionary, rush: Dictionary, front: Vector3, foe: Dictionary, foe_front: Vector3, solids: Array, limit: float) -> Dictionary:
	var home: Vector3 = me["at"]
	var others := solids.filter(func(s): return not s["who"] is int or (s["who"] != me["who"] and s["who"] != foe["who"]))
	var best := {}
	var least := INF
	for spot in _stands(me, strike, rush, foe, foe_front, others, limit):
		for pull in PULLS:
			if spot["cost"] >= least:
				break
			var path := _way(me, front, spot, pull, others)
			var cost: float = spot["cost"] + path["rise"] * 0.6
			if cost < least:
				least = cost
				best = path
			if path["rise"] < 0.3:                                 # 平路就很好，不用再找
				break
	_settle(best, me, strike, rush, foe, others)
	return best


## 遠程出手：翅膀和手張開時不掃到旁邊的人，要往前踏多遠、最多轉多少。turn 是正對目標要轉的角度；回傳 {"step", "turn"}
static func brace(me: Dictionary, rush: Dictionary, front: Vector3, turn: float, solids: Array) -> Dictionary:
	var best := {}
	var least := INF
	for step in [0.0, 0.25, 0.5, 0.75, 1.0]:
		for share in [1.0, 0.65, 0.3, 0.0]:
			var cost: float = step * 0.5 + (1.0 - share) * 0.5
			var it := solid(me["at"] + front * step, me["yaw"] + turn * share, me["k"], rush, me["who"])
			for s in solids:
				if not s["who"] is int or s["who"] != me["who"]:
					cost += overlap(it, s, AIR) * 14.0
			if cost < least:
				least = cost
				best = {"step": step, "turn": turn * share}
	return best


## 可以站在哪裡打：繞著目標、分幾種高度試，挑最順路又不會撞到旁邊的幾個
static func _stands(me: Dictionary, strike: Dictionary, rush: Dictionary, foe: Dictionary, foe_front: Vector3, others: Array, limit: float) -> Array:
	var home: Vector3 = me["at"]
	var out := []
	for lift in LIFTS:
		if lift > 0.0 and home.y + lift > foe["top"] - 0.35:
			break
		var clean := false
		for i in 13:
			var turn := deg_to_rad((i - 6) * 13.0)
			var n := foe_front.rotated(Vector3.UP, turn)
			var b := bearing(n)
			var it := solid(foe["at"] + n, -(b + PI), me["k"], strike, me["who"])     # 面向目標
			it["at"].y = home.y + lift
			it["top"] = it["at"].y + float(strike["top"]) * me["k"]
			var reach := touch(it, foe, b)
			if reach <= 0.0:
				continue
			var spot: Vector3 = foe["at"] + n * maxf(reach - BITE, 0.3)
			spot.y = home.y + lift
			it["at"] = spot
			var cost: float = Vector2(spot.x - home.x, spot.z - home.z).length() * 0.35 + absf(turn) * 0.5 + lift * 0.55
			if Vector2(spot.x, spot.z).length() > limit:
				cost += 3.0
			var hit := 0.0
			var wide := solid(spot, it["yaw"], me["k"], rush, me["who"])
			for s in others:
				hit += overlap(wide, s, AIR * 0.5)
			if hit > 0.05:
				cost += 0.6 + hit * 14.0
			else:
				clean = true
			out.append({"to": spot, "n": n, "yaw": it["yaw"], "cost": cost})
		if clean:                                                  # 站在地上就有位子，不用再試跳高的
			break
	if out.is_empty():                                         # 怎麼樣都碰不到：停在前面就好
		out.append({"to": foe["at"] + foe_front * (foe["r"] + me["r"]), "n": foe_front, "yaw": -(bearing(foe_front) + PI), "cost": 0.0})
	out.sort_custom(func(a, b): return a["cost"] < b["cost"])
	return out.slice(0, 2)


## 選好路之後逐點檢查：身體真的會碰到誰，就在那一段往上或往旁邊讓開。結果放在 path["push"]，每一段一個位移
static func _settle(path: Dictionary, me: Dictionary, strike: Dictionary, rush: Dictionary, foe: Dictionary, others: Array) -> void:
	var push := PackedVector3Array()
	push.resize(STEPS + 1)
	for i in range(1, STEPS):
		var t := float(i) / STEPS
		var p := pose(path, t)
		var bite := solid(p["at"], p["yaw"], me["k"], strike if t > 0.66 else me["shape"], me["who"])
		var wide := solid(p["at"], p["yaw"], me["k"], rush, me["who"])
		var off := Vector3.ZERO
		for turn in 2:
			var moved := false
			for s in others + [foe]:
				var it := bite if s == foe else wide
				var v: Vector3 = it["at"] - s["at"]
				v.y = 0.0
				if v.length() > s["r"] + it["r"] + AIR or it["at"].y >= s["top"] or s["at"].y >= it["top"]:
					continue
				var deep := overlap(it, s) - BITE if s == foe else overlap(it, s, AIR)
				if deep <= 0.02:
					continue
				var up: float = s["top"] - it["at"].y                      # 往上跳過去，還是往旁邊讓：挑比較近的
				var step := Vector3(0, up + 0.04, 0) if up < deep * 1.6 and s != foe else v.normalized() * (deep + 0.02)
				off += step
				for b in [bite, wide]:
					b["at"] += step
					b["top"] += step.y
				moved = true
			if not moved:
				break
		push[i] = off.limit_length(1.1)
	var even := PackedVector3Array()                             # 前後抹平，動作才不會一頓一頓
	even.resize(STEPS + 1)
	for i in range(1, STEPS):
		var side := Vector3(push[i].x, 0, push[i].z)
		var up := push[i].y
		for j in [i - 1, i + 1]:                                # 往上和往旁邊分開算：跳過去之後才往旁邊讓的那一刻，兩樣都要
			var v := Vector3(push[j].x, 0, push[j].z) * 0.8
			if v.length() > side.length():
				side = v
			up = maxf(up, push[j].y * 0.8)
		even[i] = side + Vector3(0, up, 0)
	path["push"] = even
	var lean := PackedFloat32Array()                             # 離旁邊的人多高，身體才能斜多少；貼著人的時候就站直
	lean.resize(STEPS + 1)
	for i in STEPS + 1:
		var at: Vector3 = pose(path, float(i) / STEPS)["at"]
		lean[i] = 1.0
		for s in others + [foe]:
			if Vector2(at.x - s["at"].x, at.z - s["at"].z).length() < s["r"] + me["r"]:
				lean[i] = minf(lean[i], asin(clampf((at.y - s["top"]) / me["r"], 0.0, 1.0)))
	path["lean"] = lean


## 從原位到落腳處的一條路；經過別人的地方要跳多高：身體當成前中後三個圓
static func _way(me: Dictionary, front: Vector3, spot: Dictionary, pull: Vector2, others: Array) -> Dictionary:
	var home: Vector3 = me["at"]
	var to: Vector3 = spot["to"]
	var span := Vector2(to.x - home.x, to.z - home.z).length()
	var path := {"from": home, "a": home + front * clampf(span * pull.x, 0.2, 2.6), "b": to + (spot["n"] as Vector3) * clampf(span * pull.y, 0.2, 3.2),
		"to": to, "yaw": spot["yaw"], "rise": 0.0, "power": 2.0, "push": PackedVector3Array()}
	path["a"].y = home.y
	path["b"].y = to.y
	var shape: Dictionary = me["shape"]
	var side: float = minf(float(shape["side"]), 0.62) * me["k"] * 0.9
	var spots := [0.0, maxf(float(shape["front"]) * me["k"] - side, 0.0), -maxf(float(shape["back"]) * me["k"] - side, 0.0)]
	var needs := PackedVector2Array()
	var length := 0.0
	var last := home
	for i in range(1, 19):
		var t := i / 18.0
		var p := curve(path, t)
		length += Vector2(p.x - last.x, p.z - last.z).length()
		var dir := Vector3(p.x - last.x, 0, p.z - last.z).normalized()
		last = p
		if i < 2 or i > 17:
			continue
		for s in others:
			if Vector2(p.x - s["at"].x, p.z - s["at"].z).length() > s["r"] + me["r"]:
				continue
			var high := -INF
			for off in spots:
				high = maxf(high, crest(s, p.x + dir.x * off, p.z + dir.z * off, side))
			if high + CLEAR > p.y:
				needs.append(Vector2(t, high + CLEAR - p.y))
	var h := rise(needs, 0.12)
	path["rise"] = minf(h["rise"], 4.6)
	path["power"] = h["power"]
	path["length"] = length
	return path


static func curve(path: Dictionary, t: float) -> Vector3:
	return (path["from"] as Vector3).bezier_interpolate(path["a"], path["b"], path["to"], t)


## 途中 t（0–1）的位置與水平方位；final 是命中時的方向
static func pose(path: Dictionary, t: float) -> Dictionary:
	var p := curve(path, t) + Vector3(0, path["rise"] * bump(t, path["power"]), 0)
	if path["push"].size() > 0:
		var f := clampf(t, 0.0, 1.0) * STEPS
		var i := mini(int(f), STEPS - 1)
		p += (path["push"][i] as Vector3).lerp(path["push"][i + 1], f - i)
	var d := (path["from"] as Vector3).bezier_derivative(path["a"], path["b"], path["to"], clampf(t, 0.01, 0.99))
	return {"at": p, "yaw": atan2(-d.x, -d.z)}


## 途中 t（0–1）身體最多可以斜多少（弧度）
static func lean(path: Dictionary, t: float) -> float:
	var all: PackedFloat32Array = path.get("lean", PackedFloat32Array())
	if all.is_empty():
		return 1.0
	var f := clampf(t, 0.0, 1.0) * STEPS
	var i := mini(int(f), STEPS - 1)
	return minf(all[i], all[i + 1])


# ---------------------------------------------------------------- 空位

## 在 near 附近找一塊放得下半徑 r 的空地（道具憑空出現時用）；離鏡頭太近的地方不要
static func free_spot(near: Vector3, r: float, solids: Array, limit: float) -> Vector3:
	var best := Vector3(near.x, 0.0, near.z)
	var least := INF
	for ring in 15:
		var d := ring * 0.35
		for i in (1 if ring == 0 else 16):
			var a := i * TAU / 16.0
			var p := Vector3(near.x + cos(a) * d, 0.0, near.z + sin(a) * d)
			var cost := d * 0.7
			if Vector2(p.x, p.z).length() + r > limit:
				cost += 4.0
			for s in solids:
				var lack: float = s["r"] + r - Vector2(p.x - s["at"].x, p.z - s["at"].z).length()
				if lack > 0.0:
					cost += 0.5 + lack * 6.0
			if cost < least:
				least = cost
				best = p
	return best

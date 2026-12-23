extends Node3D
## 立體地形物件：元素或瘟疫變強時，對應的物件從地面長出來；變弱時縮回地底。
## 每個玩家區域一個實例，由 Arena 每幀傳入平滑過的地形權重。

const MF := preload("res://scripts/battle/monster_factory.gd")

const PER_KEY := 9
const KEYS := ["fire", "water", "wood", "wind", "earth", "plague", "holy", "dark", "arcane"]

var zone := {}
var half_width := PI / 2
var props := {}          # key -> [{node, order, pos}]
static var hide_all := false
var rng := RandomNumberGenerator.new()
var t := 0.0


func setup(z: Dictionary, zone_count: int) -> void:
	zone = z
	half_width = PI / maxi(zone_count, 1)
	rng.seed = 1000 + int(z["seat"]) * 77


func update_weights(w: Dictionary, delta: float) -> void:
	if hide_all:
		return
	t += delta
	for key in KEYS:
		var v: float = w.get(key, 0.0)
		if v > 0.06 and not props.has(key):
			_spawn(key)
		if not props.has(key):
			continue
		for p in props[key]:
			var node: Node3D = p["node"]
			var need: float = 0.05 + 0.72 * p["order"] / PER_KEY
			var s := clampf((v - need) / 0.16, 0.0, 1.0)
			s = s * s * (3.0 - 2.0 * s)
			node.visible = s > 0.02
			if not node.visible:
				continue
			node.scale = Vector3.ONE * maxf(s, 0.02) * p["size"]
			node.position.y = p["pos"].y - (1.0 - s) * 0.25
			var spin := node.get_node_or_null("Spin") as Node3D
			if spin != null:
				spin.rotation.y += delta * p["spin"]
				spin.position.y = p["spin_y"] + sin(t * 1.4 + p["order"]) * 0.08


func _spawn(key: String) -> void:
	var list := []
	for i in PER_KEY:
		var pos = _find_spot()
		if pos == null:
			continue
		var node := _make(key)
		node.position = pos
		node.rotation.y = rng.randf() * TAU
		node.visible = false
		add_child(node)
		var spin := node.get_node_or_null("Spin") as Node3D
		list.append({"node": node, "order": i, "pos": pos, "size": rng.randf_range(0.8, 1.25),
			"spin": rng.randf_range(0.5, 1.3), "spin_y": spin.position.y if spin != null else 0.0})
	props[key] = list


## 在自己的扇形區域裡找空位：避開召喚位、英雄、裝置與其他物件
func _find_spot():
	var hero: Vector3 = zone["hero_pos"]
	for attempt in 80:
		var gap := 1.0 if attempt < 40 else 0.55
		var a: float = zone["angle"] + rng.randf_range(-half_width + 0.12, half_width - 0.12)
		var r := sqrt(rng.randf_range(3.4 * 3.4, 10.1 * 10.1))
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		if p.z > 8.6:                      # 太靠近鏡頭會擋住手牌
			continue
		if Vector2(p.x - hero.x, p.z - hero.z).length() < 2.1:
			continue
		var ok := true
		for s in zone["slots"]:
			if p.distance_to(s) < 1.35:
				ok = false
				break
		if ok:
			for d in zone["device_slots"]:
				if p.distance_to(d) < 1.1:
					ok = false
					break
		if ok:
			for key in props:
				for q in props[key]:
					if p.distance_to(q["pos"]) < gap:
						ok = false
						break
		if ok:
			return p
	return null


## 貼地的水窪／熔岩／毒池：不收也不投影子，避免條紋
static func _pool(n: Node3D, r: float, color: Color, emission: float, rough: float) -> void:
	var m := MF.mat(color, emission, rough).duplicate() as StandardMaterial3D
	m.disable_receive_shadows = true
	var mi := MF.part(n, MF.cyl(r, r * 1.06, 0.05, 18), m, Vector3(0, 0.03, 0))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _make(key: String) -> Node3D:
	var n := Node3D.new()
	match key:
		"fire":
			var rock := MF.mat(Color(0.13, 0.09, 0.09), 0.0, 0.95)
			for i in rng.randi_range(2, 4):
				var h := rng.randf_range(0.35, 0.95)
				MF.part(n, MF.cyl(0.05, rng.randf_range(0.16, 0.3), h, 5), rock,
					Vector3(rng.randf_range(-0.35, 0.35), h * 0.45, rng.randf_range(-0.35, 0.35)),
					Vector3(rng.randf_range(-22, 22), rng.randf_range(0, 360), rng.randf_range(-22, 22)))
			_pool(n, 0.4, Color(1.0, 0.35, 0.06), 2.6, 0.5)
			if rng.randf() < 0.6:
				var f := MF.particles(n, Color(1.0, 0.48, 0.12, 0.85), 9, 0.8, Vector3(0, 1.0, 0), 0.15, 0.3, Vector3(0, 0.5, 0), 0.14)
				f.position = Vector3(0, 0.2, 0)
		"water":
			_pool(n, 0.62, Color(0.16, 0.45, 0.85, 0.66), 0.2, 0.05)
			for i in rng.randi_range(2, 3):
				var h2 := rng.randf_range(0.3, 0.75)
				MF.part(n, MF.cyl(0.0, 0.1, h2, 5), MF.crystal(Color(0.35, 0.75, 1.0)),
					Vector3(rng.randf_range(-0.32, 0.32), h2 * 0.45, rng.randf_range(-0.32, 0.32)),
					Vector3(rng.randf_range(-18, 18), 0, rng.randf_range(-18, 18)))
			if rng.randf() < 0.5:
				MF.particles(n, Color(0.6, 0.85, 1.0, 0.7), 8, 0.9, Vector3(0, 1.7, 0), 0.12, 0.1, Vector3(0, -3.4, 0), 0.05).position = Vector3(0, 0.1, 0)
		"wood":
			if rng.randf() < 0.55:
				var trunk_h := rng.randf_range(0.5, 0.9)
				MF.part(n, MF.cyl(0.06, 0.11, trunk_h, 7), MF.mat(Color(0.32, 0.2, 0.11), 0.0, 0.95), Vector3(0, trunk_h * 0.5, 0))
				var leaf := MF.mat(Color(0.16, 0.42, 0.14).lerp(Color(0.35, 0.55, 0.15), rng.randf()), 0.0, 0.9)
				for i in 3:
					MF.part(n, MF.cyl(0.02, 0.42 - i * 0.1, 0.46, 7), leaf, Vector3(0, trunk_h + i * 0.27, 0), Vector3(0, i * 25, 0))
			else:
				var grass := MF.mat(Color(0.25, 0.55, 0.16), 0.0, 0.9)
				for i in 7:
					MF.part(n, MF.cyl(0.0, 0.035, rng.randf_range(0.25, 0.5), 4), grass,
						Vector3(rng.randf_range(-0.28, 0.28), 0.16, rng.randf_range(-0.28, 0.28)), Vector3(rng.randf_range(-24, 24), 0, rng.randf_range(-24, 24)))
				var petal := MF.mat([Color(1.0, 0.85, 0.35), Color(1.0, 0.55, 0.7), Color(0.95, 0.95, 1.0)][rng.randi_range(0, 2)], 0.6)
				for i in 2:
					MF.part(n, MF.sphere(0.06, 8), petal, Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(0.3, 0.42), rng.randf_range(-0.2, 0.2)))
		"wind":
			var spin := Node3D.new()
			spin.name = "Spin"
			spin.position = Vector3(0, 0.1, 0)
			n.add_child(spin)
			var air := MF.mat(Color(0.8, 1.0, 0.96, 0.32), 0.7, 0.4)
			for i in 5:
				var rr := 0.1 + i * 0.075
				MF.part(spin, MF.torus(rr, rr + 0.035), air, Vector3(sin(i * 1.3) * 0.05, 0.1 + i * 0.2, cos(i * 1.3) * 0.05), Vector3(rng.randf_range(-12, 12), 0, rng.randf_range(-12, 12)))
			MF.particles(n, Color(0.85, 1.0, 0.95, 0.5), 8, 1.2, Vector3(0.7, 0.8, 0), 0.5, 0.1, Vector3.ZERO, 0.3).position = Vector3(0, 0.3, 0)
		"earth":
			for i in rng.randi_range(2, 4):
				var h3 := rng.randf_range(0.45, 1.25)
				var c := Color(0.46, 0.34, 0.22).lerp(Color(0.6, 0.47, 0.32), rng.randf())
				MF.part(n, MF.cyl(0.03, rng.randf_range(0.16, 0.32), h3, 5), MF.mat(c, 0.0, 0.95),
					Vector3(rng.randf_range(-0.35, 0.35), h3 * 0.42, rng.randf_range(-0.35, 0.35)),
					Vector3(rng.randf_range(-20, 20), rng.randf_range(0, 360), rng.randf_range(-20, 20)))
			for i in 3:
				MF.part(n, MF.sphere(rng.randf_range(0.06, 0.13), 5), MF.mat(Color(0.5, 0.38, 0.26), 0.0, 1.0), Vector3(rng.randf_range(-0.55, 0.55), 0.05, rng.randf_range(-0.55, 0.55)))
		"plague":
			_pool(n, 0.48, Color(0.24, 0.46, 0.08, 0.85), 0.25, 0.15)
			var stem := MF.mat(Color(0.72, 0.74, 0.52), 0.0, 0.9)
			var cap := MF.mat([Color(0.46, 0.7, 0.16), Color(0.62, 0.32, 0.58), Color(0.7, 0.62, 0.2)][rng.randi_range(0, 2)], 0.22, 0.6)
			for i in rng.randi_range(2, 4):
				var h4 := rng.randf_range(0.2, 0.62)
				var px := rng.randf_range(-0.34, 0.34)
				var pz := rng.randf_range(-0.34, 0.34)
				MF.part(n, MF.cyl(0.035, 0.05, h4, 6), stem, Vector3(px, h4 * 0.5, pz))
				MF.part(n, MF.sphere(0.14 + h4 * 0.12, 10), cap, Vector3(px, h4, pz), Vector3(rng.randf_range(-14, 14), 0, rng.randf_range(-14, 14)), Vector3(1, 0.55, 1))
			MF.particles(n, Color(0.5, 0.95, 0.2, 0.42), 6, 1.8, Vector3(0, 0.45, 0), 0.25, 0.34, Vector3.ZERO, 0.25).position = Vector3(0, 0.2, 0)
		"holy":
			if rng.randf() < 0.45:
				var marble := MF.mat(Color(0.93, 0.9, 0.82), 0.05, 0.4)
				MF.part(n, MF.box(0.36, 0.12, 0.36), marble, Vector3(0, 0.06, 0))
				MF.part(n, MF.cyl(0.08, 0.11, 0.85, 8), marble, Vector3(0, 0.52, 0))
				MF.part(n, MF.sphere(0.11, 10), MF.mat(Color(1.0, 0.86, 0.45), 2.6, 0.3), Vector3(0, 1.06, 0))
			else:
				var stemg := MF.mat(Color(0.5, 0.62, 0.3), 0.0, 0.9)
				var gold := MF.mat(Color(1.0, 0.85, 0.42), 1.5, 0.4)
				for i in 5:
					var h5 := rng.randf_range(0.22, 0.5)
					var gx := rng.randf_range(-0.32, 0.32)
					var gz := rng.randf_range(-0.32, 0.32)
					MF.part(n, MF.cyl(0.012, 0.016, h5, 4), stemg, Vector3(gx, h5 * 0.5, gz))
					MF.part(n, MF.cyl(0.09, 0.02, 0.1, 6), gold, Vector3(gx, h5, gz))
		"dark":
			var k := rng.randf()
			var stone := MF.mat(Color(0.27, 0.24, 0.31), 0.0, 0.95)
			if k < 0.45:
				MF.part(n, MF.box(0.42, 0.55, 0.12), stone, Vector3(0, 0.27, 0), Vector3(rng.randf_range(-12, 6), 0, rng.randf_range(-9, 9)))
				MF.part(n, MF.cyl(0.21, 0.21, 0.12, 14), stone, Vector3(0, 0.55, 0), Vector3(90, 0, 0))
				MF.part(n, MF.box(0.05, 0.26, 0.02), MF.mat(Color(0.7, 0.3, 1.0), 2.2), Vector3(0, 0.38, -0.08))
				MF.part(n, MF.box(0.18, 0.05, 0.02), MF.mat(Color(0.7, 0.3, 1.0), 2.2), Vector3(0, 0.43, -0.08))
			elif k < 0.75:
				var bark := MF.mat(Color(0.15, 0.11, 0.17), 0.0, 1.0)
				MF.part(n, MF.cyl(0.04, 0.1, 0.95, 6), bark, Vector3(0, 0.46, 0), Vector3(6, 0, -8))
				for i in 4:
					MF.part(n, MF.cyl(0.008, 0.035, 0.5, 5), bark, Vector3(0.14 * (1 if i % 2 == 0 else -1), 0.6 + i * 0.12, 0), Vector3(rng.randf_range(-30, 30), 0, (-50 if i % 2 == 0 else 50)))
			else:
				MF.part(n, MF.cyl(0.05, 0.07, 0.22, 8), MF.mat(Color(0.8, 0.76, 0.66), 0.0, 0.9), Vector3(0, 0.11, 0))
				MF.part(n, MF.cyl(0.05, 0.06, 0.14, 8), MF.mat(Color(0.8, 0.76, 0.66), 0.0, 0.9), Vector3(0.18, 0.07, 0.08))
				MF.particles(n, Color(0.7, 0.35, 1.0, 0.95), 9, 0.7, Vector3(0, 0.8, 0), 0.12, 0.2, Vector3.ZERO, 0.04).position = Vector3(0, 0.26, 0)
		"arcane":
			var spin2 := Node3D.new()
			spin2.name = "Spin"
			spin2.position = Vector3(0, 0.6, 0)
			n.add_child(spin2)
			var s2 := MF.sphere(0.17, 6)
			s2.height = 0.7
			s2.rings = 2
			MF.part(spin2, s2, MF.crystal(Color(0.4, 0.58, 1.0)))
			for i in 2:
				var a := PI * i + 0.6
				var s3 := MF.sphere(0.06, 5)
				s3.height = 0.24
				s3.rings = 2
				MF.part(spin2, s3, MF.crystal(Color(0.65, 0.5, 1.0)), Vector3(cos(a) * 0.36, -0.1, sin(a) * 0.36))
			MF.part(n, MF.torus(0.3, 0.33), MF.mat(Color(0.45, 0.6, 1.0), 1.8), Vector3(0, 0.03, 0))
	return n

extends Node3D
## 立體地形物件：元素或瘟疫變強時，對應的東西頂開石磚長出來；變弱時縮回地底。
## 每個玩家區域一個實例，由 Arena 每幀傳入平滑過的地形權重。模型見 scripts/modelkit/effects.py 的 t_*。

const Ink := preload("res://scripts/battle/ink.gd")
const ModelLib := preload("res://scripts/battle/model_lib.gd")
const Space := preload("res://scripts/battle/space.gd")
const CreatureAnim := preload("res://scripts/battle/creature_anim.gd")

const PER_KEY := 8
const KEYS := ["fire", "water", "wood", "wind", "earth", "plague", "holy", "dark", "arcane", "trick", "dream", "fallen"]
const VARIANTS := {"fire": ["t_fire_a", "t_fire_b"], "water": ["t_water_a", "t_water_b"], "wood": ["t_wood_a", "t_wood_b"],
	"wind": ["t_wind"], "earth": ["t_earth_a", "t_earth_b"], "plague": ["t_plague_a", "t_plague_b"],
	"holy": ["t_holy_a", "t_holy_b"], "dark": ["t_dark_a", "t_dark_b"], "arcane": ["t_arcane_a", "t_arcane_b"],
	"trick": ["t_trick_a", "t_trick_b"], "dream": ["t_dream_a", "t_dream_b"], "fallen": ["t_fallen_a", "t_fallen_b"]}
const GLOWS := {"fire": "fire", "water": "water", "wood": "wood", "wind": "wind", "earth": "earth", "plague": "plague",
	"holy": "holy", "dark": "warlock", "arcane": "arcane", "trick": "trickster", "dream": "dream", "fallen": "fallen"}
## 這些模型沒有會動的部分
const STILL := ["t_wood_a", "t_wood_b", "t_earth_a", "t_earth_b", "t_plague_a", "t_holy_a", "t_holy_b", "t_dark_a", "t_water_a", "t_water_b", "t_trick_a", "t_trick_b", "t_fallen_a"]

var zone := {}
var half_width := PI / 2
var props := {}          # key -> [{node, order, pos, mats, anim}]
static var hide_all := false
var rng := RandomNumberGenerator.new()


func setup(z: Dictionary, zone_count: int) -> void:
	zone = z
	half_width = PI / maxi(zone_count, 1)
	rng.seed = 1000 + int(z["seat"]) * 77


func update_weights(w: Dictionary, _delta: float) -> void:
	if hide_all:
		return
	for key in KEYS:
		var v: float = w.get(key, 0.0)
		if v > 0.06 and not props.has(key):
			_spawn(key)
		if not props.has(key):
			continue
		for p in props[key]:
			var need: float = 0.05 + 0.72 * p["order"] / PER_KEY
			var s := clampf((v - need) / 0.16, 0.0, 1.0)
			if s == p["s"]:
				continue
			p["s"] = s
			s = s * s * (3.0 - 2.0 * s)
			var node: Node3D = p["node"]
			node.visible = s > 0.02
			if p["anim"] != null:
				(p["anim"] as Node).set_process(node.visible)
			if not node.visible:
				continue
			node.scale = Vector3.ONE * lerpf(0.55, 1.0, s) * p["size"]
			node.position.y = p["pos"].y - (1.0 - s) * 0.5
			ModelLib.set_param(p["mats"], "form", s)


func _spawn(key: String) -> void:
	var list := []
	var kinds: Array = VARIANTS[key]
	for i in PER_KEY:
		var pos = _find_spot()
		if pos == null:
			continue
		var id: String = kinds[i % kinds.size()]
		var d := ModelLib.make(id, GLOWS[key], 1.6)
		var node: Node3D = d["root"]
		ModelLib.set_param(d["mats"], "form_color", Ink.PALETTES[GLOWS[key]][2])
		node.position = pos
		node.rotation.y = rng.randf() * TAU
		node.visible = false
		add_child(node)
		var an: Node = null
		if not id in STILL:
			an = CreatureAnim.new()
			d["rig"] = "static"
			node.add_child(an)
			an.setup(d)
			an.set_process(false)
		list.append({"node": node, "order": i, "pos": pos, "size": rng.randf_range(0.8, 1.15), "mats": d["mats"], "anim": an, "s": -1.0, "box": (d["mesh"] as MeshInstance3D).mesh.get_aabb()})
	props[key] = list


## 已經長出來的物件佔的空間（見 space.gd）
func solids() -> Array:
	var out := []
	for key in props:
		for p in props[key]:
			if p["s"] > 0.35:
				var b: AABB = p["box"]
				var k: float = p["size"]
				out.append(Space.drum(p["pos"], maxf(b.size.x, b.size.z) * 0.42 * k, b.end.y * k))
	return out


## 在自己的扇形區域裡找空位：避開召喚位、英雄、裝置與其他物件
func _find_spot():
	var hero: Vector3 = zone["hero_pos"]
	var far := 8.5 if zone["angle"] != null and half_width > 1.2 else 10.1     # 雙人場地的圍欄比較小
	for attempt in 80:
		var gap := 1.0 if attempt < 40 else 0.6
		var a: float = zone["angle"] + rng.randf_range(-half_width + 0.12, half_width - 0.12)
		var r := sqrt(rng.randf_range(3.4 * 3.4, far * far))
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		if p.z > 7.4:                      # 太靠近鏡頭會擋住手牌
			continue
		if Vector2(p.x - hero.x, p.z - hero.z).length() < 1.9:
			continue
		var ok := true
		for s in zone["slots"]:
			if p.distance_to(s) < 1.65:
				ok = false
				break
		if ok:
			for d in zone["device_slots"]:
				if p.distance_to(d) < 1.05:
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

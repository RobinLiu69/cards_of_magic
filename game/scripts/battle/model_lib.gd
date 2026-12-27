extends RefCounted
## 載入烘焙好的模型，並依表面名稱套上對應材質。

const Ink := preload("res://scripts/battle/ink.gd")
const DIR := "res://assets/models/%s.glb"

static var _scenes := {}
static var _boxes := {}


static func has(id: String) -> bool:
	return ResourceLoader.exists(DIR % id)


## 模型的外框（沒有動作時）
static func box(id: String) -> AABB:
	if not _boxes.has(id):
		var d := make(id)
		_boxes[id] = (d["mesh"] as MeshInstance3D).mesh.get_aabb()
		(d["root"] as Node).free()
	return _boxes[id]


## 傳回 {root, skeleton, mesh, mats, height, rig, floating}
static func make(id: String, palette := "arcane", outline := 2.0) -> Dictionary:
	if not _scenes.has(id):
		_scenes[id] = load(DIR % id)
	var root: Node3D = (_scenes[id] as PackedScene).instantiate()
	var out := {"root": root, "skeleton": null, "mesh": null, "mats": []}
	var stack: Array = [root]
	var extras := {}
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.has_meta("extras"):
			extras = n.get_meta("extras")
		if n is Skeleton3D:
			out["skeleton"] = n
		if n is MeshInstance3D:
			out["mesh"] = n
		for c in n.get_children():
			stack.append(c)
	var h := float(extras.get("height", 1.0))
	out["height"] = h
	out["rig"] = str(extras.get("rig", "object"))
	out["floating"] = bool(extras.get("floating", false))
	out["extras"] = extras
	var mi: MeshInstance3D = out["mesh"]
	for i in mi.mesh.get_surface_count():
		var src := mi.mesh.surface_get_material(i)
		var kind := src.resource_name if src != null else "ink"
		var m := surface_material(kind, palette, outline)
		m.set_shader_parameter("form_height", h)
		if m.next_pass != null:
			(m.next_pass as ShaderMaterial).set_shader_parameter("form_height", h)
		mi.set_surface_override_material(i, m)
		out["mats"].append(m)
	root.set_meta("mats", out["mats"])      # 讓材質活得比網格久，釋放時引擎才不會抓到失效的材質
	return out


## 0＝完全散去、1＝成形。連同外框一起
static func set_param(mats: Array, key: String, v) -> void:
	for m in mats:
		(m as ShaderMaterial).set_shader_parameter(key, v)
		var np := (m as ShaderMaterial).next_pass
		if np != null:
			(np as ShaderMaterial).set_shader_parameter(key, v)


static func surface_material(kind: String, palette: String, outline: float) -> ShaderMaterial:
	if kind.contains("_"):                 # 例如 mana_fire：表面自己指定顏色組
		palette = kind.get_slice("_", 1)
		kind = kind.get_slice("_", 0)
	match kind:
		"mana":
			return Ink.mana(palette)
		"star":
			return Ink.star(palette)
	return Ink.ink(outline)

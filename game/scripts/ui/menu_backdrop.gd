extends Node3D
## 選單背景：競技場上五個派系的怪物，鏡頭緩慢環繞，偶爾互相施法。

const Arena := preload("res://scripts/battle/arena.gd")
const MF := preload("res://scripts/battle/monster_factory.gd")
const VFX := preload("res://scripts/battle/vfx.gd")

const CAST := [
	["patty", ["fire_spirit", "clay_spirit_king", "water_spirit"], {"fire": 0.8, "wood": 0.5, "water": 0.5, "earth": 0.4}],
	["lelaiye", ["imp", "underworld_king", "wraith"], {"dark": 1.0}],
	["ubuntu", ["plague_rat", "filth_pig", "stray_cat"], {"plague": 0.9}],
	["mule", ["guardian_beast", "angel_statue", "light_wisp"], {"holy": 1.0}],
]
const COLORS := [Color(1.0, 0.5, 0.15), Color(0.7, 0.25, 1.0), Color(0.45, 0.9, 0.2), Color(1.0, 0.85, 0.4)]

var arena
var vfx
var cam: Camera3D
var t := 0.0
var next_cast := 2.0
var heroes := []
var bobbing := []


func _ready() -> void:
	arena = Arena.new()
	add_child(arena)
	arena.build(4, 0, 4)
	vfx = VFX.new(self)
	for i in 4:
		var z: Dictionary = arena.zone_of(i)
		arena.set_terrain(i, CAST[i][2])
		var hero := MF.hero(CAST[i][0], CardDB.heroes[CAST[i][0]].get("faction"))
		_place(hero, z["hero_pos"], z["forward"], 1.15)
		heroes.append(hero)
		for k in 3:
			var m := MF.build(CAST[i][1][k])
			_place(m, (z["slots"][1 + k] as Vector3) + (z["outward"] as Vector3) * 0.5, z["forward"], 1.15)
	cam = Camera3D.new()
	cam.fov = 48.0
	add_child(cam)
	cam.current = true
	_process(0.0)


func _place(node: Node3D, pos: Vector3, forward: Vector3, s: float) -> void:
	add_child(node)
	node.position = pos
	node.scale = Vector3.ONE * s
	node.rotation.y = atan2(-forward.x, -forward.z)
	bobbing.append({"node": node, "y": pos.y, "phase": randf() * TAU, "float": bool(node.get_meta("float", false))})


func _process(delta: float) -> void:
	t += delta
	var a := t * 0.045 + 0.9
	cam.position = Vector3(cos(a) * 14.5, 6.6 + sin(t * 0.13) * 0.6, sin(a) * 14.5)
	cam.look_at(Vector3(0, 1.2, 0), Vector3.UP)
	# 焦點偏右，讓左側放選單
	cam.h_offset = -3.2
	for b in bobbing:
		var n: Node3D = b["node"]
		n.position.y = b["y"] + (sin(t * 1.8 + b["phase"]) * 0.09 if b["float"] else 0.0)
		if not b["float"]:
			n.scale.y = n.scale.x * (1.0 + sin(t * 2.1 + b["phase"]) * 0.015)
		_spin(n, delta)
	next_cast -= delta
	if next_cast <= 0.0:
		next_cast = randf_range(2.2, 4.2)
		_cast()


func _spin(n: Node, delta: float) -> void:
	for c in n.get_children():
		if c.name.begins_with("Spin"):
			(c as Node3D).rotation.y += delta * 1.2
		elif c is Node3D and c.get_child_count() > 0:
			_spin(c, delta)


func _cast() -> void:
	var i := randi() % 4
	var j := (i + 1 + randi() % 3) % 4
	var from: Vector3 = heroes[i].position + Vector3(0, 2.2, 0)
	var to: Vector3 = heroes[j].position + Vector3(0, 1.2, 0)
	vfx.magic_circle(heroes[i].position, COLORS[i], 1.5, 1.2)
	await get_tree().create_timer(0.45).timeout
	if not is_inside_tree():
		return
	await vfx.projectile(from, to, COLORS[i], 0.28, 0.9, 2.6)
	if not is_inside_tree():
		return
	vfx.bubble(to, Color(0.5, 0.75, 1.0), 1.5, 0.7)
	vfx.burst(to, COLORS[i], 34, 4.0, 0.2, 0.7)

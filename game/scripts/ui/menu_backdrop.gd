extends Node3D
## 選單背景：石堡學院的穿堂。蓋頓教授召來魔力聚成的豺狼，萊茵一次次把牠擊散。

const Arena := preload("res://scripts/battle/arena.gd")
const Hall := preload("res://scripts/battle/hall.gd")
const VFX := preload("res://scripts/battle/vfx.gd")
const ModelLib := preload("res://scripts/battle/model_lib.gd")
const CreatureAnim := preload("res://scripts/battle/creature_anim.gd")
const Ink := preload("res://scripts/battle/ink.gd")

const BEAST := Vector3(0.1, 0, -0.6)
const RHINE := Vector3(2.25, 0, 3.1)
const GAITON := Vector3(2.0, 0, -4.2)

var vfx
var cam: Camera3D
var t := 0.0
var rhine: Dictionary
var gaiton: Dictionary
var beast: Dictionary
var crowd: Array = []
var _murmur := 2.0


func _ready() -> void:
	RenderingServer.global_shader_parameter_set("paper_fade", Vector2(16, 36))
	var we := WorldEnvironment.new()
	we.environment = Arena.make_environment()
	add_child(we)
	var sun := DirectionalLight3D.new()                  # 陽光從左側高窗斜斜照進來
	sun.light_color = Color(1.0, 0.95, 0.85)
	sun.light_energy = 0.85
	sun.shadow_enabled = true
	sun.shadow_blur = 0.6
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 34.0
	sun.rotation_degrees = Vector3(-50, -52, 0)
	add_child(sun)
	_build_hall()
	vfx = VFX.new(self)
	rhine = _actor("rhine_maxwell", "arcane", RHINE, BEAST, 1.0)
	gaiton = _actor("gaiton", "arcane", GAITON, BEAST, 1.0)
	beast = _actor("arcane_jackal", "arcane", BEAST, RHINE, 1.35)
	VFX.ambient(self, "paper", 46, 6.0, Vector3(0.12, 0.06, 0.05), 0.045, Vector3.ZERO, 6.0, VFX.BLOB, 0.7).position = Vector3(0, 2.4, 0)
	cam = Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	cam.current = true
	_process(0.0)
	_story.call_deferred()


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("paper_fade", Vector2(13, 22))


func _build_hall() -> void:
	var mi := MeshInstance3D.new()
	var m := PlaneMesh.new()
	m.size = Vector2(90, 90)
	mi.mesh = m
	var fm := ShaderMaterial.new()
	fm.shader = preload("res://shaders/floor.gdshader")
	fm.set_shader_parameter("floor_tex", preload("res://assets/textures/floor.png"))
	fm.set_shader_parameter("noise_tex", preload("res://assets/textures/noise.png"))
	fm.set_shader_parameter("ring_r", 30.0)
	mi.material_override = fm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var z := 12.0
	var i := 0
	while z > -31.0:
		for sx in [-1.0, 1.0]:
			var yaw: float = -sx * PI / 2
			var w := Hall.prop(self, "wall_window" if i % 2 == 0 else "wall_plain", Vector3(sx * 6.2, 0, z), yaw)
			for g in w.find_children("*", "GeometryInstance3D", true, false):       # 牆不擋光，地上只留下柱子之間的光帶
				g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			Hall.prop(self, "pillar", Vector3(sx * 5.75, 0, z - 2.0), yaw)
			if i % 2 == 1:
				Hall.banner(self, Vector3(sx * 5.62, 6.4, z), yaw, Vector2(1.7, 4.5))
		Hall.prop(self, "nave_arch", Vector3(0, 0, z - 2.0))
		z -= 4.0
		i += 1
	Hall.wall(self, Vector3(0, 0, -33.0), PI, "WWW")
	for p in [[-4.6, -6.6], [4.7, -10.4], [-4.7, -14.4], [4.7, -18.4]]:
		Hall.prop(self, "lamp", Vector3(p[0], 0, p[1]), 0.0, Vector3.ONE * 1.15)
	Hall.prop(self, "wand_rack", Vector3(5.2, 0, -7.6), -PI / 2)
	# 下課的學生：三三兩兩靠在柱邊看熱鬧
	var spots := [[4.2, -1.4, 2], [4.75, -2.3, 0], [3.9, -7.6, 4], [-3.6, -5.4, 1], [-4.4, -4.6, 3], [-3.9, -9.8, 5], [-3.0, -10.4, 0], [1.4, -12.5, 2], [2.2, -13.1, 1], [-0.8, -17.5, 4], [0.1, -18.0, 3]]
	for s in spots:
		crowd.append(Hall.student(self, s[2], Vector3(s[0], 0, s[1]), BEAST, 0.96))


func _actor(id: String, pal: String, pos: Vector3, look: Vector3, scl: float) -> Dictionary:
	var d := ModelLib.make(id, pal, 1.9)
	var n: Node3D = d["root"]
	add_child(n)
	n.position = pos
	n.scale = Vector3.ONE * scl
	var f := look - pos
	n.rotation.y = atan2(-f.x, -f.z)
	ModelLib.set_param(d["mats"], "form_color", Ink.PALETTES[pal][2])
	var an := CreatureAnim.new()
	n.add_child(an)
	an.setup(d)
	d["anim"] = an
	return d


func _process(delta: float) -> void:
	t += delta
	# 緩慢地左右搖移，像翻開書頁時的視差；主體落在畫面右半，左側留給目錄
	cam.position = Vector3(0.9 + sin(t * 0.11) * 0.55, 2.35 + sin(t * 0.17) * 0.12, 9.6)
	cam.look_at(Vector3(-0.1, 2.05, -3.0), Vector3.UP)
	cam.h_offset = -2.0
	_murmur -= delta
	if _murmur <= 0.0:
		_murmur = randf_range(2.5, 5.0)
		_cheer(1)


func _cheer(n: int) -> void:
	for i in n:
		var c = crowd.pick_random()
		if c.action == "":
			c.play("cheer", randf_range(0.9, 1.5))


func _set_form(v: float) -> void:
	ModelLib.set_param(beast["mats"], "form", v)


func _pause(sec: float) -> bool:
	await get_tree().create_timer(sec).timeout
	return is_inside_tree()


## 一段反覆上演的小戲
func _story() -> void:
	var beast_root: Node3D = beast["root"]
	while is_inside_tree():
		if not await _pause(3.2):
			return
		beast["anim"].play("attack", 0.9)
		rhine["anim"].play("cast", 0.9)
		if not await _pause(0.35):
			return
		var wand: Vector3 = RHINE + Vector3(-0.35, 1.45, -0.6)
		var hit := BEAST + Vector3(0, 0.95, 0)
		vfx.volley(wand, [hit + Vector3(-0.3, 0.2, 0), hit + Vector3(0.3, -0.1, 0), hit], "arcane", 0.12, 0.17, 0.4)
		if not await _pause(1.3):
			return
		rhine["anim"].play("cast", 0.7)
		if not await _pause(0.3):
			return
		await vfx.crescent(wand, hit, "arcane", 1.3, 0.34)
		if not is_inside_tree():
			return
		vfx.explosion(hit, "arcane", 0.9)
		vfx.burst(hit, "arcane", 46, 4.4, 0.20, 1.1, Vector3(0, -2.5, 0), 180.0, Vector3.UP, 0.5, VFX.STAR)
		vfx.stain(BEAST, "arcane", 1.1, 3.0)
		_set_form(0.0)
		beast_root.visible = false
		_cheer(5)
		if not await _pause(3.0):
			return
		gaiton["anim"].play("cast", 1.4)
		vfx.magic_circle(BEAST, "arcane", 1.35, 2.4)
		vfx.soul_stream(GAITON + Vector3(-0.3, 1.9, 0.4), BEAST + Vector3(0, 0.7, 0), "arcane", 7, 1.0)
		if not await _pause(0.9):
			return
		beast_root.visible = true
		create_tween().tween_method(_set_form, 0.0, 1.0, 1.5)
		if not await _pause(3.4):
			return

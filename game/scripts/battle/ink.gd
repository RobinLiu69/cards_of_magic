extends RefCounted
## 材質工廠：銅版插畫（ink）、魔力身體（mana）、星圖（star）與外框墨線。

const INK := preload("res://shaders/ink.gdshader")
const OUTLINE := preload("res://shaders/ink_outline.gdshader")
const MANA := preload("res://shaders/mana.gdshader")
const STAR := preload("res://shaders/star.gdshader")

## 魔力的顏色組：deep / mid / bright / core
const PALETTES := {
	"arcane": [Color("0b1c4a"), Color("1f56b8"), Color("6fd0ff"), Color("f0ffff")],
	"holy": [Color("7a5a1c"), Color("d9a63a"), Color("ffe08a"), Color("fffbe6")],
	"warlock": [Color("0d0a14"), Color("2f1b47"), Color("8d4fd0"), Color("e6c8ff")],
	"plague": [Color("141c0c"), Color("3d5a1c"), Color("9ccf3a"), Color("efffc0")],
	"fire": [Color("7a1606"), Color("d8480f"), Color("ffac2e"), Color("fff3bf")],
	"water": [Color("0c3a63"), Color("1f7fb8"), Color("7fd8ee"), Color("f2ffff")],
	"wind": [Color("4f8f8a"), Color("8ccbbf"), Color("d5f5e6"), Color("ffffff")],
	"wood": [Color("24401a"), Color("5f9a35"), Color("b8e06a"), Color("f7ffe0")],
	"earth": [Color("3d2a14"), Color("a8742e"), Color("f0c060"), Color("fff3d0")],
	"blood": [Color("4a0d14"), Color("b8242c"), Color("ff8a6a"), Color("fff0e4")],
	"ink": [Color("120f1c"), Color("3d3548"), Color("8d8296"), Color("e9dfc8")],
	"paper": [Color("4a3a28"), Color("c9b488"), Color("f4ead0"), Color("ffffff")],
	"trickster": [Color("2c0b18"), Color("9c2340"), Color("ffb648"), Color("fff0c8")],
	"dream": [Color("191a4c"), Color("5a5fc0"), Color("c3b8ff"), Color("fff4fb")],
	"fallen": [Color("07231f"), Color("1f7a70"), Color("7cf2d0"), Color("f4fff2")],
	"epic": [Color("23093f"), Color("6d30b4"), Color("c98dff"), Color("faf0ff")],
	"seat0": [Color("10284a"), Color("2f6fb8"), Color("9fd0ff"), Color("f0faff")],
	"seat1": [Color("48120c"), Color("b83a2c"), Color("ff9a7a"), Color("fff2ea")],
	"seat2": [Color("163a14"), Color("3f8a3c"), Color("a6e08a"), Color("f4ffe8")],
	"seat3": [Color("4a3008"), Color("c98a1f"), Color("ffd877"), Color("fff8e0")],
	"mate2": [Color("0c3a44"), Color("2a93a6"), Color("93e2ec"), Color("effdff")],
	"mate3": [Color("4e2208"), Color("cf6a22"), Color("ffbb7e"), Color("fff5ea")],
}


static func palette_of(faction: String, element := "") -> String:
	if element != "" and PALETTES.has(element):
		return element
	return faction if PALETTES.has(faction) else "paper"


## 把 deep / mid / bright 寫進顏料、法陣、護盾類著色器
static func tones(m: ShaderMaterial, palette: String) -> ShaderMaterial:
	var p: Array = PALETTES.get(palette, PALETTES["paper"])
	m.set_shader_parameter("deep", p[0])
	m.set_shader_parameter("mid", p[1])
	m.set_shader_parameter("bright", p[2])
	return m


static func ink(outline := 2.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = INK
	if outline > 0.0:
		m.next_pass = line(outline)
	return m


static func line(width := 2.0, color := Color(0, 0, 0, 0)) -> ShaderMaterial:
	var o := ShaderMaterial.new()
	o.shader = OUTLINE
	o.set_shader_parameter("width", width)
	o.set_shader_parameter("line_color", color)
	return o


## 一般網格（方塊、圓柱…）用的墨線材質；網格沒有頂點色時以 color 著色
static func plain(color: Color, mat_id := 3, outline := 1.6) -> ShaderMaterial:
	var m := ink(outline)
	m.set_shader_parameter("raw_mesh", true)
	m.set_shader_parameter("raw_mat", float(mat_id))
	m.set_shader_parameter("tint", color)
	if m.next_pass != null:
		(m.next_pass as ShaderMaterial).set_shader_parameter("raw_mesh", true)
	return m


static func mana(palette: String) -> ShaderMaterial:
	var p: Array = PALETTES.get(palette, PALETTES["arcane"])
	var m := ShaderMaterial.new()
	m.shader = MANA
	m.set_shader_parameter("deep", p[0])
	m.set_shader_parameter("mid", p[1])
	m.set_shader_parameter("bright", p[2])
	m.set_shader_parameter("core", p[3])
	m.next_pass = line(2.0, Color(p[0].r * 0.6, p[0].g * 0.6, p[0].b * 0.6, 1.0))
	return m


static func star(palette: String) -> ShaderMaterial:
	var p: Array = PALETTES.get(palette, PALETTES["arcane"])
	var m := ShaderMaterial.new()
	m.shader = STAR
	m.set_shader_parameter("color", p[3])
	m.set_shader_parameter("line_col", p[2])
	return m

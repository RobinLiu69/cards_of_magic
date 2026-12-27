shader_type spatial;
// 由魔力凝成的身體：剪影裡是一片流動的星空，邊緣發亮，尾端像煙一樣逸散。
// 頂點色是資料：R 明度、G 逸散、B 紋路
render_mode cull_back, unshaded, shadows_disabled;

uniform vec3 deep : source_color = vec3(0.05, 0.10, 0.30);
uniform vec3 mid : source_color = vec3(0.10, 0.34, 0.75);
uniform vec3 bright : source_color = vec3(0.45, 0.85, 1.0);
uniform vec3 core : source_color = vec3(0.93, 1.0, 1.0);
uniform float form : hint_range(0.0, 1.0) = 1.0;
uniform float form_height = 1.5;
uniform vec3 flash_color : source_color = vec3(1.0, 0.3, 0.2);
uniform float flash = 0.0;
uniform float star_density = 1.0;
uniform bool raw_mesh = false;                         // 沒有頂點資料的一般網格（光束）
#include "res://shaders/ink_common.gdshaderinc"
#include "res://shaders/cut.gdshaderinc"
varying vec3 rest;
varying vec3 data;
varying vec3 whole;                                    // 還沒被切開時的位置

void vertex() {
	rest = vec3(UV2.x, UV.y, UV2.y);
	data = vertex_data(COLOR.rgb);
	if (raw_mesh) {
		rest = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		data = vec3(0.92, 0.12, 0.2);
	}
	float w = data.g;
	vec3 q = rest * 5.0 + vec3(0.0, -TIME * 1.7, TIME * 0.6);
	VERTEX += (vec3(noise3(q), noise3(q + 9.0), noise3(q + 21.0)) - 0.5) * w * 0.10;
	whole = VERTEX;
	VERTEX = cut_move(VERTEX);
}

void fragment() {
	if (!(dot(NORMAL, NORMAL) > 0.25)) NORMAL = VIEW;
	float n = noise3(rest * 7.0 + vec3(0.0, -TIME * 1.3, TIME * 0.4)) * 0.65 + noise3(rest * 17.0 + vec3(0.0, -TIME * 2.4, 0.0)) * 0.35;
	if (form < 0.999) {
		float h = clamp(rest.y / max(form_height, 0.1), 0.0, 1.0);
		if (form * 1.9 - 0.1 - h * 0.9 - n * 0.8 < 0.0) discard;
	}
	float wisp = data.g;
	if (n < (wisp - 0.52) * 1.35) discard;
	float f = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y * 0.5 + 0.5;
	float t = data.r * 0.55 + up * 0.30 + (n - 0.5) * 0.35;
	// 分階上色，保持版畫感
	vec3 c = mix(deep, mid, smoothstep(0.30, 0.36, t) * 0.65 + smoothstep(0.52, 0.56, t) * 0.35);
	c = mix(c, bright, smoothstep(0.70, 0.74, t));
	c = mix(c, bright, smoothstep(0.52, 0.60, f) * 0.85);
	c = mix(c, core, smoothstep(0.76, 0.84, f) * 0.8);
	// 視空間的細星點
	vec2 sp = SCREEN_UV * VIEWPORT_SIZE / 5.0;
	vec3 cell = vec3(floor(sp), 3.0);
	float s = step(0.965, hash3(cell * 1.37 + floor(rest.y * 3.0))) * smoothstep(0.5, 0.1, length(fract(sp) - 0.5));
	c += core * s * (0.5 + 0.5 * sin(TIME * 3.0 + hash3(cell) * 40.0)) * star_density * (1.0 - f);
	c = mix(c, bright, wisp * wisp * 0.6);
	if (cut_info_a.x + cut_info_b.x > 0.0) {
		vec4 k = cut_light(whole, n);
		c = mix(c + cut_mid * k.w * 0.6, cut_color(k), k.x);
	}
	ALBEDO = c + flash_color * flash;
}

shader_type spatial;
// 銅版插畫質感：分階明暗、陰影處以排線表現、遠處淡入羊皮紙。
// 頂點資料由 scripts/modelkit 寫入：COLOR = 顏色 + 遮蔽，UV = (材質編號+參數, 靜止 y)，UV2 = 靜止 (x, z)
render_mode cull_back, specular_disabled, ambient_light_disabled;

uniform float form : hint_range(0.0, 1.0) = 1.0;      // 0 = 完全散去
uniform float form_height = 1.5;
uniform vec3 form_color : source_color = vec3(0.3, 0.7, 1.0);
uniform vec3 flash_color : source_color = vec3(1.0, 0.3, 0.2);
uniform float flash = 0.0;
uniform float desat = 0.0;
uniform float hatch = 1.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform bool raw_mesh = false;                         // 沒有 UV2 的一般網格：直接用頂點位置
uniform float raw_mat = 3.0;

#include "res://shaders/ink_common.gdshaderinc"
#include "res://shaders/cut.gdshaderinc"

varying vec3 rest;
varying vec3 wpos;
varying vec3 whole;                                    // 還沒被切開時的位置
varying float mat_id;
varying float param;
varying float v_hatch;
varying float v_flat;

void vertex() {
	if (raw_mesh) {
		rest = VERTEX;
		mat_id = raw_mat;
		param = 0.0;
	} else {
		rest = vec3(UV2.x, UV.y, UV2.y);
		mat_id = floor(UV.x + 0.01);
		param = UV.x - mat_id;
	}
	whole = VERTEX;
	VERTEX = cut_move(VERTEX);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (!(dot(NORMAL, NORMAL) > 0.25)) NORMAL = VIEW;     // 內插後長度為零的法線會變成 NaN，被光暈放大成白點
	// 凝聚／散去
	if (form < 0.999) {
		float n = noise3(rest * 9.0) * 0.55 + noise3(rest * 23.0) * 0.25;
		float h = clamp(rest.y / max(form_height, 0.1), 0.0, 1.0);
		float cut = form * 1.9 - 0.1 - h * 0.9 - n * 0.8;
		if (cut < 0.0) discard;
		EMISSION += form_color * smoothstep(0.16, 0.0, cut) * 1.6;
	}
	vec3 c = vertex_linear(COLOR.rgb);
	c *= tint;
	float ao = clamp(COLOR.a, 0.0, 1.0);
	float g = noise3(rest * 7.0) - 0.5;
	int id = int(mat_id + 0.5);
	v_flat = 0.0;
	if (id == 3) {                                     // 石：斑駁與細裂紋
		float n2 = noise3(rest * 26.0);
		c *= 1.0 + g * 0.35 + (n2 - 0.5) * 0.18;
		float cr = abs(noise3(rest * 3.1 + 7.0) - 0.5);
		c *= 1.0 - 0.45 * smoothstep(0.018, 0.004, cr) * step(0.55, noise3(rest * 1.3));
	} else if (id == 4) {                              // 木紋
		float gr = noise3(vec3(rest.x * 38.0, rest.y * 2.2, rest.z * 38.0));
		c *= 0.86 + 0.32 * smoothstep(0.32, 0.62, gr);
	} else if (id == 5) {                              // 毛：短筆觸
		float f1 = noise3(vec3(rest.x * 44.0, rest.y * 44.0, rest.z * 13.0));
		c *= 0.93 + 0.13 * smoothstep(0.35, 0.65, f1);
	} else if (id == 10) {                             // 皮膚：不均勻的血色
		c *= 1.0 + (noise3(rest * 34.0) - 0.5) * vec3(0.05, 0.10, 0.10) + g * 0.05;
		ao = mix(ao, 1.0, 0.35);
		v_flat = -1.0;
	} else if (id == 9) {                              // 紙頁
		c *= 0.88 + 0.12 * step(0.35, fract(rest.y * 70.0 + rest.x * 30.0));
	} else {
		c *= 1.0 + g * 0.14;
	}
	if (id == 1) {                                     // 金屬：兩道硬反光
		float r = dot(NORMAL, normalize(vec3(-0.35, 0.75, 0.6)));
		c = mix(c * 0.62, c * 1.25, smoothstep(0.35, 0.42, r));
		c = mix(c, vec3(1.0, 0.95, 0.82), smoothstep(0.86, 0.9, r) * 0.85);
	} else if (id == 8) {
		float r = dot(NORMAL, normalize(vec3(-0.35, 0.75, 0.6)));
		c = mix(c, vec3(0.9), smoothstep(0.93, 0.96, r) * 0.7);
	}
	float lum = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(c, vec3(lum), desat);
	// 排線（給光照函式用）
	v_hatch = pack_hatch(rest);
	float fade = paper_amount(wpos);
	if (id == 2) {                                     // 發光體
		EMISSION += c * (0.75 + param * 1.1);
		c *= 0.15;
		v_flat = 1.0;
	}
	// 環境光（自己算，讓暗部帶一點墨藍）
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y * 0.5 + 0.5;
	EMISSION += c * ambient_color.rgb * mix(0.75, 1.1, up) * mix(0.45, 1.0, ao);
	EMISSION += flash_color * flash;
	ALBEDO = c * mix(0.55, 1.0, ao) * (1.0 - fade);
	EMISSION = mix(EMISSION, paper_color.rgb * mix(0.93, 1.0, clamp(lum * 2.5, 0.0, 1.0)), fade);
	if (cut_info_a.x + cut_info_b.x > 0.0) {
		vec4 k = cut_light(whole, noise3(rest * 13.0));
		EMISSION = mix(EMISSION + cut_mid * k.w, cut_color(k), k.x);
		ALBEDO *= 1.0 - k.x;
	}
	ROUGHNESS = 1.0;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL && v_flat < -0.5) {
		DIFFUSE_LIGHT += skin_light(ndl, ATTENUATION, v_hatch) * LIGHT_COLOR;
	} else if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += engrave(ndl, ATTENUATION, v_hatch, hatch * (1.0 - max(v_flat, 0.0))) * LIGHT_COLOR;
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (0.35 + 0.65 * smoothstep(0.0, 0.08, ndl)) * 0.32;
	}
}

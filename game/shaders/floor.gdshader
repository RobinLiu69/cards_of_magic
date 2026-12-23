shader_type spatial;
// 決鬥場地板：刻線石磚。每位玩家的扇形區域會依戰況被「重新描繪」。
render_mode specular_disabled, ambient_light_disabled;
#include "res://shaders/ink_common.gdshaderinc"

uniform sampler2D floor_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 zone_a[4];      // 火 水 木 風
uniform vec4 zone_b[4];      // 土 瘟疫 聖 暗
uniform vec4 zone_c[4];      // 奧術 行動中 淘汰
uniform vec4 zone_color[4];
uniform float zone_angle[4];
uniform int zone_count = 0;
uniform float ring_r = 9.2;
uniform float plague_global = 0.0;
uniform float circle_power = 0.6;
uniform float circle_dir = 1.0;
uniform vec3 stone_a : source_color = vec3(0.47, 0.455, 0.455);
uniform vec3 stone_b : source_color = vec3(0.70, 0.665, 0.60);

varying vec3 wpos;
varying float v_hatch;

float adiff(float a, float b) { return abs(mod(a - b + PI, TAU) - PI); }
float edge(float n, float th, float px) { return smoothstep(px, 0.0, abs(n - th) / max(fwidth(n), 1e-5)); }

void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

// 窗光：地上斜斜的尖拱窗影
float window_light(vec2 p) {
	float s = 0.0;
	for (int i = 0; i < 3; i++) {
		vec2 q = p - vec2(-6.4 + float(i) * 6.2, -3.4 + float(i) * 0.5);
		q = mat2(vec2(0.86, 0.50), vec2(-0.50, 0.86)) * q;
		q.x += q.y * 0.25;
		float hw = 0.95; float top = 2.0;
		float d = abs(q.x) - hw;
		float arch = length(vec2(abs(q.x) + hw, max(q.y - top, 0.0))) - hw * 2.0;
		float m = max(q.y > top ? arch : d, -q.y - 2.6);
		float bars = min(abs(q.x) - 0.05, abs(q.y - top + 0.2) - 0.05);
		bars = min(bars, abs(q.y + 0.4) - 0.03);
		s = max(s, smoothstep(0.03, -0.03, m) * smoothstep(-0.02, 0.03, bars));
	}
	return s;
}

void fragment() {
	vec2 p = wpos.xz;
	float r = length(p);
	float th = atan(p.y, p.x);
	vec4 A = vec4(0.0); vec4 B = vec4(0.0); vec4 C = vec4(0.0); vec4 TC = vec4(0.0);
	float ws = 0.0;
	float half_w = PI / float(max(zone_count, 1));
	for (int i = 0; i < 4; i++) {
		if (i >= zone_count) { break; }
		float w = 1.0 - smoothstep(half_w - 0.20, half_w + 0.20, adiff(th, zone_angle[i]));
		A += zone_a[i] * w; B += zone_b[i] * w; C += zone_c[i] * w; TC += zone_color[i] * w; ws += w;
	}
	if (ws > 0.0) { A /= ws; B /= ws; C /= ws; TC /= ws; }
	vec3 N1 = texture(noise_tex, p / 9.0).rgb;
	vec3 N2 = texture(noise_tex, p / 4.1 + 0.37).rgb;
	float zm = smoothstep(2.4, 3.0, r + (N1.g - 0.5) * 0.8) * (1.0 - smoothstep(ring_r - 0.5, ring_r + 0.3, r));
	A *= zm; B *= zm; C *= zm;

	vec3 T = texture(floor_tex, p / 26.0 + 0.5).rgb;
	float ln = T.g;
	vec3 col = mix(stone_a, stone_b, T.r);
	col *= 0.90 + 0.2 * N2.b;
	vec3 emit = vec3(0.0);
	float line_dark = ln * 0.82;
	vec3 inkc = ink_color.rgb;

	// 土：翻起的泥地
	float e = N1.r + (N2.b - 0.5) * 0.25;
	float em = smoothstep(1.02 - B.x * 0.75, 1.05 - B.x * 0.75, e) * step(0.02, B.x);
	vec3 dirt = mix(vec3(0.20, 0.115, 0.055), vec3(0.34, 0.21, 0.11), step(0.5, N2.g));
	dirt *= 1.0 - 0.45 * step(0.78, N2.b);
	col = mix(col, dirt, em);
	col = mix(col, inkc, edge(e, 1.03 - B.x * 0.75, 1.6) * step(0.02, B.x) * 0.9);
	line_dark *= 1.0 - em * 0.8;
	// 木：苔與草葉筆觸
	float mo = N1.g * 0.8 + ln * 0.25 + (N2.b - 0.5) * 0.2;
	float mth = 1.0 - A.z * 0.68;
	float mm = smoothstep(mth, mth + 0.02, mo) * step(0.02, A.z);
	vec3 moss = mix(vec3(0.035, 0.085, 0.025), vec3(0.10, 0.19, 0.05), smoothstep(0.42, 0.46, N2.g));
	moss = mix(moss, vec3(0.30, 0.38, 0.12), step(0.80, N2.b) * 0.7);
	col = mix(col, moss, mm);
	col = mix(col, inkc, edge(mo, mth, 1.5) * step(0.02, A.z) * 0.8);
	// 水：墨線勾邊的水窪
	float wv = N1.r * 0.7 + texture(noise_tex, p / 13.0 + 0.6).g * 0.3 + sin(TIME * 0.9 + p.x * 1.3) * 0.006;
	float wth = 0.98 - A.y * 0.62;
	float wm = smoothstep(wth, wth + 0.012, wv) * step(0.02, A.y);
	float rip = abs(fract((wv - wth) * 9.0 - TIME * 0.18) - 0.5);
	vec3 wat = mix(vec3(0.018, 0.10, 0.21), vec3(0.045, 0.21, 0.34), smoothstep(wth, wth + 0.22, wv));
	wat = mix(wat, vec3(0.50, 0.74, 0.78), smoothstep(0.06, 0.03, rip) * step(0.45, N2.g) * 0.75);
	col = mix(col, wat, wm);
	line_dark *= 1.0 - wm * 0.75;
	col = mix(col, inkc, edge(wv, wth, 2.0) * step(0.02, A.y));
	emit += vec3(0.7, 0.9, 0.95) * edge(wv, wth + 0.03, 1.2) * step(0.02, A.y) * 0.35;
	// 火：焦黑，裂縫透出餘燼
	float ch = N1.g * 0.6 + N2.r * 0.4;
	float fth = 0.95 - A.x * 0.65;
	float fm = smoothstep(fth - 0.06, fth + 0.06, ch) * step(0.02, A.x);
	col = mix(col, vec3(0.045, 0.030, 0.030) * (0.6 + N2.b), fm * 0.9);
	float pulse = 0.65 + 0.35 * sin(TIME * 2.0 + N1.r * 14.0);
	emit += mix(vec3(0.95, 0.16, 0.02), vec3(1.0, 0.62, 0.12), ln) * smoothstep(0.25, 0.7, ln) * A.x * fm * pulse * 1.5;
	emit += vec3(1.0, 0.34, 0.05) * edge(ch, fth, 2.0) * step(0.02, A.x) * 0.7;
	line_dark *= 1.0 - fm * A.x;
	// 風：白粉筆般的氣流
	float wn = p.y * 0.9 + N1.r * 3.2 + sin(p.x * 0.7) * 0.5;
	float st = abs(fract(wn * 1.1) - 0.5);
	float run = smoothstep(0.35, 0.75, fract(p.x * 0.11 + floor(wn * 1.1) * 0.37 - TIME * 0.22));
	float wl = smoothstep(0.045, 0.02, st) * run * A.w;
	col = mix(col, vec3(0.86, 0.95, 0.90), wl * 0.95);
	col = mix(col, col * vec3(0.93, 1.05, 1.02) + 0.02, A.w * 0.6);
	// 暗影：沿著接縫暈開的墨
	float dk = ln * 0.55 + N1.g * 0.55 + (N2.b - 0.5) * 0.3;
	float dth = 1.0 - B.w * 0.62;
	float dm = smoothstep(dth - 0.05, dth + 0.03, dk) * step(0.02, B.w);
	col = mix(col, vec3(0.018, 0.012, 0.032), dm * 0.94);
	emit += vec3(0.42, 0.13, 0.75) * edge(dk, dth + 0.05, 1.6) * step(0.02, B.w) * (0.6 + 0.4 * sin(TIME * 1.3 + p.x * 2.0));
	// 瘟疫：點刻的銅綠黴斑
	float pl = clamp(B.y + plague_global * 0.12 * zm, 0.0, 1.0);
	float pn = N1.b * 0.35 + N1.g * 0.65 + sin(TIME * 0.7 + p.y) * 0.008;
	float pth = 0.94 - pl * 0.55;
	float pm = smoothstep(pth, pth + 0.015, pn) * step(0.02, pl);
	vec3 mould = mix(vec3(0.055, 0.085, 0.02), vec3(0.15, 0.20, 0.045), smoothstep(pth + 0.05, pth + 0.07, pn));
	vec2 dc = fract(p * 7.0) - 0.5;
	mould = mix(mould, vec3(0.38, 0.46, 0.12), smoothstep(0.24, 0.18, length(dc)) * step(0.5, N2.r));
	col = mix(col, mould, pm);
	col = mix(col, inkc, edge(pn, pth, 1.8) * step(0.02, pl) * 0.9);
	// 聖光：石縫填金、放射細線
	float gold = smoothstep(0.35, 0.7, ln) * B.z;
	col = mix(col, vec3(0.86, 0.55, 0.13), gold);
	line_dark *= 1.0 - B.z;
	emit += vec3(0.75, 0.50, 0.14) * gold * (0.35 + 0.35 * sin(TIME * 1.6 - r * 1.5));
	float ray = smoothstep(0.46, 0.5, abs(fract(th * 28.0 / TAU) - 0.5)) * step(0.4, fract(r * 0.45 - 0.1));
	col = mix(col, vec3(0.95, 0.78, 0.36), ray * B.z * 0.55);
	col *= mix(vec3(1.0), vec3(1.12, 1.07, 0.92), B.z);
	// 奧術：石縫裡流動的魔力與構圖線
	float flow = smoothstep(0.35, 1.0, sin(r * 2.2 - TIME * 2.4 + N1.r * 6.0) * 0.5 + 0.5);
	emit += vec3(0.10, 0.45, 1.0) * smoothstep(0.3, 0.7, ln) * C.x * (0.35 + 0.9 * flow);
	line_dark *= 1.0 - C.x * 0.7;
	float arcs = edge(fract(r * 0.8) , 0.5, 1.2) + edge(fract(th * 16.0 / TAU), 0.5, 1.2) * step(0.5, fract(r * 0.4));
	col = mix(col, vec3(0.55, 0.82, 1.0), clamp(arcs, 0.0, 1.0) * C.x * 0.5);

	col = mix(col, inkc, line_dark);

	// 中央法陣：平時是黃銅鑲線，魔力沿著瘟疫傳遞方向流動
	float cl = T.b * step(r, 2.6);
	float sweep = pow(fract((th * circle_dir) / TAU * 2.0 - TIME * 0.12), 3.0);
	col = mix(col, vec3(0.62, 0.42, 0.15), cl);
	emit += mix(vec3(0.14, 0.52, 1.0), vec3(0.55, 0.78, 0.12), plague_global) * cl * circle_power * (0.25 + 1.6 * sweep);

	// 行動中的玩家區域微微提亮；淘汰的區域褪成素描
	col *= 1.0 + C.y * 0.10;
	float lum = dot(col, vec3(0.33));
	col = mix(col, vec3(lum) * vec3(0.95, 0.9, 0.85) * 0.75, C.z);
	emit *= 1.0 - C.z * 0.9;

	float sunw = window_light(p) * (1.0 - smoothstep(ring_r - 0.4, ring_r + 1.5, r) * 0.5);
	col *= 1.0 + sunw * vec3(0.34, 0.28, 0.14);

	v_hatch = pack_hatch(wpos * vec3(1.0, 0.0, 1.0));
	float fade = paper_amount(wpos);
	ALBEDO = col * (1.0 - fade);
	EMISSION = mix(emit + col * ambient_color.rgb, mix(paper_color.rgb, inkc, ln * 0.35 * (1.0 - smoothstep(0.7, 1.0, fade))), fade);
	ROUGHNESS = 1.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += engrave(1.0, ATTENUATION, v_hatch, 0.85) * LIGHT_COLOR;
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * 0.32;
	}
}

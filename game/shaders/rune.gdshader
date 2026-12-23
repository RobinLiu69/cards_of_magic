shader_type spatial;
// 地上的法陣：像有一支看不見的筆沿著圓周把它畫出來，再被擦去
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 deep : source_color = vec3(0.1, 0.1, 0.3);
uniform vec3 mid : source_color = vec3(0.2, 0.4, 0.8);
uniform vec3 bright : source_color = vec3(0.8, 0.95, 1.0);
uniform float draw : hint_range(0.0, 1.0) = 1.0;     // 畫了多少
uniform float erase : hint_range(0.0, 1.0) = 0.0;
uniform float spin = 0.0;
uniform int style = 0;                               // 0 六芒 1 衝擊環 2 墨漬
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
float ln(float d, float w) { float f = max(fwidth(d), 1e-4); return smoothstep(w + f, w - f * 0.3, abs(d)); }
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float n = n2(p * 7.0 + 3.0);
	float v = 0.0;
	float glow = 0.0;
	if (style == 1) {
		float R = draw * 0.92;
		float w = 0.10 * (1.0 - draw) + 0.012;
		float d = abs(r - R + (n - 0.5) * 0.07) - w;
		float f = max(fwidth(d), 1e-4);
		v = smoothstep(f, -f, d);
		glow = smoothstep(-w * 0.35, -w, d);
		v *= step(erase, n * 0.8 + 0.2);
	} else if (style == 2) {
		float blot = 0.62 + 0.22 * n2(vec2(cos(a), sin(a)) * 2.2 + 4.0) + 0.10 * sin(a * 9.0 + n * 6.0);
		float d = r - blot * draw;
		float f = max(fwidth(d), 1e-4);
		v = smoothstep(f, -f, d) * step(erase, n2(p * 11.0) * 0.9 + 0.1);
		ALBEDO = mix(deep, mid, smoothstep(-0.12, -0.02, d) * 0.6);
		ALPHA = v * 0.72;
	}
	if (style == 0) {
		float b = a + spin;
		float ring = ln(r - 0.93, 0.016) + ln(r - 0.84, 0.007) + ln(r - 0.66, 0.010) + ln(r - 0.26, 0.008);
		float seg = fract(b * 30.0 / TAU);
		float cell = floor(b * 30.0 / TAU);
		float gl = h2(vec2(mod(cell, 30.0), 2.0));
		float band = step(0.855, r) * step(r, 0.915);
		float rr = (r - 0.855) / 0.06;
		float glyph = max(step(abs(seg - 0.35), 0.09), step(abs(rr - gl), 0.16) * step(abs(seg - 0.45), 0.25)) * band;
		float tri = 0.0;
		for (int k = 0; k < 6; k++) {
			float ang = float(k) * TAU / 3.0 + (k >= 3 ? PI / 3.0 : 0.0) - spin * 0.6;
			tri += ln(dot(p, vec2(cos(ang), sin(ang))) - 0.33, 0.007) * step(r, 0.665);
		}
		for (int k = 0; k < 6; k++) {
			float ang = float(k) * TAU / 6.0 + PI / 6.0 - spin * 0.6;
			vec2 c = vec2(cos(ang), sin(ang)) * 0.75;
			ring += ln(length(p - c) - 0.055, 0.008);
		}
		v = clamp(ring + tri + glyph, 0.0, 1.0);
		float ph = fract((a + PI) / TAU + 0.25);
		v *= smoothstep(draw * 1.08, draw * 1.08 - 0.05, ph + n * 0.03);
		v *= step(erase, n * 0.85 + 0.12);
		glow = clamp(glyph + ln(r - 0.93, 0.008), 0.0, 1.0);
		// 筆尖
		float tip = smoothstep(0.03, 0.0, abs(ph - draw)) * step(draw, 0.97) * ln(r - 0.93, 0.05);
		v = max(v, tip); glow = max(glow, tip);
		float under = smoothstep(0.95, 0.2, r) * 0.13 * draw * (1.0 - erase) * step(r, 0.95);
		ALBEDO = mix(mix(mid, deep, 0.35), bright, glow * 0.75);
		ALPHA = max(v * 0.95, under);
	} else if (style == 1) {
		ALBEDO = mix(deep, bright, glow);
		ALPHA = v;
	}
}

shader_type spatial;
// 課本插圖的底：羊皮紙、一抹水彩、與派系或元素有關的刻線
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
uniform int kind = 7;                                  // 0火 1水 2木 3風 4土 5術士 6聖職 7秘法 8瘟疫 9元素 10無 11詐術 12夢境 13隕落
uniform vec3 deep : source_color = vec3(0.1, 0.1, 0.3);
uniform vec3 mid : source_color = vec3(0.3, 0.4, 0.8);
uniform vec3 bright : source_color = vec3(0.8, 0.9, 1.0);
uniform float seed = 0.0;
uniform float wash = 1.0;
#include "res://shaders/ink_common.gdshaderinc"

float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
float fb(vec2 p) { float v = 0.0; float a = 0.5; for (int i = 0; i < 4; i++) { v += a * n2(p); p = p * 2.03 + 3.7; a *= 0.5; } return v; }
float ln(float d, float w) { float f = max(fwidth(d), 1e-4); return smoothstep(w + f, w - f * 0.4, abs(d)); }
float seg(vec2 p, vec2 a, vec2 b) { vec2 pa = p - a; vec2 ba = b - a; return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0)); }
float iso(float v, float n, float w) { float x = v * n; float f = max(fwidth(x), 1e-3); float d = abs(fract(x) - 0.5); return smoothstep(w + f, w - f * 0.4, 0.5 - d); }

void fragment() {
	vec2 p = (UV - 0.5) * vec2(3.142, 2.0);
	vec2 q = p + (vec2(n2(p * 5.0 + seed), n2(p * 5.0 + 9.0 + seed)) - 0.5) * 0.030;    // 手抖
	float r = length(q);
	float a = atan(q.y, q.x);
	float v = 0.0;
	if (kind == 0) {                                   // 火：往上竄的焰紋
		float f = fb(vec2(q.x * 2.1 + seed * 9.0, q.y * 0.9 + 4.0 + seed)) + (q.y * 0.30) - abs(q.x) * 0.10;
		v = iso(f, 9.0, 0.10) * smoothstep(-1.1, 0.4, q.y);
	} else if (kind == 1) {                            // 水：層層波線
		float w = q.y * 7.0 + sin(q.x * 3.2 + seed * 6.0) * 0.8 + sin(q.x * 7.0 + q.y * 3.0) * 0.28;
		v = iso(w, 1.0, 0.075) * step(0.32, n2(vec2(q.x * 2.0, floor(w) * 3.7) + seed));
	} else if (kind == 2) {                            // 木：年輪與葉脈
		vec2 c = q - vec2(0.55, -0.35);
		v = iso(length(c) + fb(c * 1.7 + seed * 5.0) * 0.55, 8.0, 0.085);
	} else if (kind == 3) {                            // 風：渦旋
		float s = a / 6.28318 * 3.0 + log(r + 0.12) * 1.7;
		v = iso(s + fb(q * 1.5) * 0.35, 1.0, 0.05) * step(0.30, n2(vec2(s * 0.8, r * 4.0) + seed * 7.0)) * smoothstep(0.08, 0.3, r);
	} else if (kind == 4) {                            // 土：岩層與裂紋
		float s = q.y * 5.0 + fb(q * vec2(0.9, 1.4) + seed * 7.0) * 3.0 + floor(q.x * 1.3 + seed * 3.0 + q.y * 0.5) * 0.55;
		v = max(iso(s, 1.0, 0.07), ln(fract(q.x * 1.3 + seed * 3.0 + q.y * 0.5) - 0.02, 0.012));
	} else if (kind == 5) {                            // 術士：煙一樣的墨
		vec2 w = vec2(fb(q * 1.6 + seed * 8.0), fb(q * 1.6 + 5.2 + seed * 3.0));
		v = iso(fb(q * 1.3 + w * 2.4), 11.0, 0.11);
	} else if (kind == 6) {                            // 聖職：放射的光
		vec2 c = q + vec2(0.0, 0.15);
		float ra = atan(c.y, c.x) / 6.28318;
		float l = length(c);
		v = iso(ra, 56.0, 0.09) * smoothstep(0.50 + 0.30 * step(0.5, fract(ra * 28.0)), 0.60 + 0.30 * step(0.5, fract(ra * 28.0)), l);
		v = max(v, max(ln(l - 0.46, 0.008), ln(l - 0.42, 0.004)));
	} else if (kind == 7) {                            // 秘法：星圖與圓規線
		float n = 5.0 + floor(seed * 3.0);
		v = max(max(ln(r - 0.90, 0.007), ln(r - 0.82, 0.004)), ln(r - 0.40, 0.004));
		for (int i = 0; i < 8; i++) {
			if (float(i) >= n) break;
			float a1 = float(i) * 6.28318 / n + seed * 5.0; float a2 = a1 + 6.28318 * 2.0 / n;
			v = max(v, ln(seg(q, vec2(cos(a1), sin(a1)) * 0.82, vec2(cos(a2), sin(a2)) * 0.82), 0.005));
		}
		v = max(v, step(0.86, sin(a * 48.0)) * ln(r - 0.86, 0.035));
		v = max(v, ln(q.x, 0.003) * step(0.9, r)); v = max(v, ln(q.y, 0.003) * step(0.9, r));
		for (int i = 0; i < 12; i++) {
			vec2 c = vec2(h2(vec2(float(i), seed)) * 3.0 - 1.5, h2(vec2(seed, float(i))) * 1.9 - 0.95);
			vec2 d = abs(q - c);
			v = max(v, step(d.x * d.y * 900.0 + (d.x + d.y) * 6.0, 0.35));
		}
	} else if (kind == 8) {                            // 瘟疫：孢子與霉圈
		for (int i = 0; i < 16; i++) {
			float fi = float(i);
			vec2 c = vec2(h2(vec2(fi, seed + 1.0)) * 3.2 - 1.6, h2(vec2(seed, fi)) * 2.0 - 1.0);
			float br = 0.06 + 0.24 * pow(h2(vec2(fi, 7.0 + seed)), 2.0);
			float d = length(q - c) + (n2(q * 9.0 + fi) - 0.5) * 0.03;
			v = max(v, ln(d - br, 0.006)); v = max(v, ln(d - br * 0.62, 0.004) * step(0.12, br));
			v = max(v, step(d, 0.012));
		}
	} else if (kind == 9) {                            // 元素：五個相連的圓
		for (int i = 0; i < 5; i++) {
			float a1 = float(i) * 1.25664 - 1.5708; vec2 c = vec2(cos(a1), sin(a1)) * 0.68;
			float a2 = a1 + 2.51327;
			v = max(v, max(ln(length(q - c) - 0.26, 0.007), ln(length(q - c) - 0.21, 0.004)));
			v = max(v, ln(seg(q, c, vec2(cos(a2), sin(a2)) * 0.68), 0.004) * step(0.26, length(q - c)));
		}
	} else if (kind == 11) {                           // 詐術：斜斜的菱格，有幾格被換了花樣
		vec2 g = vec2(q.x * 0.94 + q.y * 0.62, q.x * 0.94 - q.y * 0.62) * 3.4 + seed * 4.0 + (fb(q * 1.3) - 0.5) * 0.35;
		vec2 id = floor(g); vec2 f = abs(fract(g) - 0.5);
		float d = 0.5 - max(f.x, f.y); float w = max(fwidth(g.x), fwidth(g.y));
		v = smoothstep(0.030 + w, 0.030, d);
		float pick = h2(id + floor(seed * 50.0));
		v = max(v, step(0.62, pick) * smoothstep(0.022 + w, 0.022, abs(d - 0.12)));
		float hx = fract((g.x + g.y) * 4.0); float hw = max(fwidth((g.x + g.y) * 4.0), 1e-3);
		v = max(v, step(0.84, pick) * step(0.12, d) * smoothstep(0.16 + hw, 0.16, abs(hx - 0.5)));
	} else if (kind == 12) {                           // 夢境：捲雲、月相與小星星
		for (int i = 0; i < 7; i++) {
			float fi = float(i);
			vec2 c = vec2(-1.45 + fi * 0.48 + (h2(vec2(fi, seed)) - 0.5) * 0.3, 0.55 - 0.45 * sin(fi * 1.7 + seed * 6.0) + (h2(vec2(seed, fi)) - 0.5) * 0.35);
			float R = 0.24 + 0.14 * h2(vec2(fi, 3.0 + seed));
			vec2 e = q - c; float l = length(e); float t = atan(e.y, e.x) / 6.28318;
			float sp = l / R * 2.4 - t * (mod(fi, 2.0) < 0.5 ? 1.0 : -1.0);
			v = max(v, iso(sp, 1.0, 0.055) * step(l, R));
			v = max(v, ln(l - R, 0.007));
		}
		vec2 mc = vec2(0.72 - 1.44 * step(0.5, fract(seed * 7.0)), -0.52);
		float m1 = length(q - mc) - 0.27; float m2 = length(q - mc - vec2(0.12, -0.03)) - 0.225;
		v = max(v, max(ln(max(m1, -m2), 0.008), ln(m1 - 0.06, 0.003)));
		for (int i = 0; i < 14; i++) {
			vec2 c = vec2(h2(vec2(float(i), seed + 2.0)) * 3.0 - 1.5, -0.95 + 1.0 * h2(vec2(seed + 2.0, float(i))));
			vec2 d = abs(q - c);
			v = max(v, step(d.x * d.y * 900.0 + (d.x + d.y) * 6.0, 0.35));
		}
	} else if (kind == 13) {                           // 隕落：地平線上一整排沒有人拿的矛與破旗，上面飄著魂煙
		vec2 w = vec2(fb(q * vec2(1.1, 2.2) + seed * 8.0), fb(q * vec2(1.1, 2.2) + 4.1));
		v = iso(q.y * 0.62 + fb(vec2(q.x * 0.9 + seed * 3.0, q.y * 1.8) + w * 1.3) * 0.75, 7.0, 0.060) * smoothstep(0.25, -0.35, q.y) * 0.75;
		float front = 0.0;
		for (int i = 0; i < 22; i++) {
			float fi = float(i);
			float k = h2(vec2(fi, seed + 4.0));
			float x = -1.62 + fi * 0.155 + (h2(vec2(seed, fi)) - 0.5) * 0.11;
			float top = 0.02 - 0.62 * k * k - 0.10 * sin(fi * 1.3);
			vec2 a0 = vec2(x, 0.72); vec2 b0 = vec2(x + (h2(vec2(fi, 9.0)) - 0.5) * 0.20, top);
			vec2 dr = normalize(b0 - a0); vec2 e = q - b0;
			float al = dot(e, dr); float ac = abs(dot(e, vec2(-dr.y, dr.x)));
			front = max(front, ln(seg(q, a0, b0), 0.0065));
			float hd = max(ac - 0.030 * (1.0 - al / 0.11), -al);                     // 矛頭
			if (al < 0.0) { hd = max(ac - 0.030 * (1.0 + al / 0.035), -al - 0.035); }
			front = max(front, smoothstep(0.004, -0.004, hd));
			if (i % 4 == 1) {                              // 破旗：三道往風裡撕開的布
				vec2 g = q - (b0 - dr * 0.05); float sd = 0.44 + 0.2 * k;
				float t = clamp(g.x / sd, 0.0, 1.0);
				float wav = 0.035 * sin(t * 7.0 + fi) * t;
				float hh = 0.24 * (1.0 - t * 0.35);
				float yy = (g.y - wav - 0.02) / hh;
				float tear = 1.0 - 0.45 * abs(fract(yy * 3.0) - 0.5) * 2.0;
				float inside = step(0.0, g.x) * step(t, 0.96 * tear) * step(0.0, yy) * step(yy, 1.0) * step(g.x, sd);
				front = max(front, inside * smoothstep(0.30, 0.16, abs(fract((g.x - g.y * 0.5) * 26.0) - 0.5)));
			}
		}
		v = max(v, front);
		v = max(v, iso(q.y + fb(q * vec2(1.6, 0.8) + seed * 5.0) * 0.28, 12.0, 0.10) * smoothstep(0.52, 0.66, q.y));
	} else {
		v = iso(q.y + fb(q * 0.8 + seed * 3.0) * 0.4, 7.0, 0.05) * 0.5;
	}
	// 水彩：中間濃、邊緣有一圈水痕
	float m = 1.18 - length(p * vec2(0.66, 0.95)) + (fb(p * 2.2 + seed * 13.0) - 0.5) * 0.95;
	float body = smoothstep(0.02, 0.35, m);
	float rim = smoothstep(0.0, 0.05, m) * smoothstep(0.16, 0.05, m);
	float gran = 0.86 + 0.28 * fb(p * 14.0);
	vec3 paper = paper_color.rgb * (0.97 + 0.07 * fb(p * 5.0 + 2.0));
	vec3 pig = mix(mid, bright, 0.42);
	vec3 col = mix(paper, paper * mix(vec3(1.0), pig * 1.35, 0.85), clamp(body * 0.62 * gran + rim * 0.22, 0.0, 1.0) * wash);
	col = mix(col, mix(deep, ink_color.rgb, 0.25), v * (0.30 + 0.24 * body));
	// 底部：地面的橫刻線
	float g = smoothstep(0.35, 1.0, p.y);
	col = mix(col, ink_color.rgb, iso(p.y + (n2(p * vec2(2.0, 9.0)) - 0.5) * 0.02, 22.0, 0.16 * g) * g * 0.45);
	// 邊角壓暗
	col *= 1.0 - 0.20 * smoothstep(0.8, 1.9, length(p * vec2(0.8, 1.1)));
	ALBEDO = col;
}

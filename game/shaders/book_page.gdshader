shader_type spatial;
// 大課本的一頁紙。turn 0 躺在右邊、1 躺在左邊；中間整張紙會捲起來再落下。
// 網格只有 UV：x 從書溝到書口，y 從頁頂到頁尾，形狀全部在 vertex() 裡算。
// 正面（右頁）印 a，背面（左頁）印 b；spread 是橫跨兩頁、會發光的大插圖。
render_mode cull_disabled, specular_disabled, ambient_light_disabled;

const int N = 26;
uniform vec2 half_size = vec2(1.88, 1.363);            // 單頁的寬、半高
uniform float turn = 0.0;
uniform float lift = 0.0;
uniform float peel = 0.30;                             // 書口先掀起來，書溝晚一點才跟上
uniform float roll = 0.34;                             // 書溝先落下，書口最後才攤平
uniform float twist = 0.10;                            // 下角先動
uniform float wave = 0.0;
uniform float recv = 1.0;                              // 接不接受影子（飛著的紙不接，免得影子投在自己身上）
uniform float seed = 0.0;

uniform sampler2D a_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D b_tex : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 a_art = vec4(0.0);                        // 版型、亂數、有沒有插圖、顏料的濃淡
uniform vec4 b_art = vec4(0.0);

uniform sampler2D spread_tex : source_color, filter_linear_mipmap_anisotropic;
uniform float spread = 0.0;                            // 墨線從中間往外畫開
uniform float spread_gone = 0.0;                       // 圖裡的東西走出去了：墨線散掉
uniform vec3 spread_color : source_color = vec3(0.4, 0.8, 1.0);
uniform float heat = 0.0;                              // 書溝透出來的光
uniform vec3 heat_color : source_color = vec3(0.5, 0.8, 1.0);

#include "res://shaders/ink_common.gdshaderinc"

varying vec2 page;
varying vec3 rest;
varying float v_hatch;

float bow(float a) { return 0.170 * sin(PI * pow(clamp(a, 0.0, 1.0), 0.42)); }

vec2 profile(float q, float t) {
	vec2 p = vec2(0.0);
	for (int i = 0; i < N; i++) {
		float q0 = float(i) / float(N);
		if (q0 >= q) break;
		float q1 = min(q0 + 1.0 / float(N), q);
		float a0 = pow(q0, 1.6), a1 = pow(q1, 1.6);
		vec2 d = vec2((a1 - a0) * half_size.x, bow(a1) - bow(a0));
		float am = (a0 + a1) * 0.5;
		float k = clamp((t - peel * (1.0 - am)) / (1.0 - (peel + roll) * (1.0 - am)), 0.0, 1.0);
		k = k * k * k * (k * (k * 6.0 - 15.0) + 10.0) * 0.55 + k * k * (3.0 - 2.0 * k) * 0.45;
		float th = atan(d.y, d.x);
		th = mix(th, PI - th, k) + wave * sin(am * 7.0 - t * 11.0 + seed) * am * sin(PI * t) * (1.0 - smoothstep(0.6, 0.85, t));
		p += length(d) * vec2(cos(th), sin(th));
	}
	return p;
}

vec3 place(vec2 uv) {
	float lead = (uv.y - 0.5) * twist * 4.0 * turn * (1.0 - turn);
	vec2 p = profile(uv.x, clamp(turn + lead, 0.0, 1.0));
	return vec3(p.x, p.y + 0.136 + lift, (uv.y * 2.0 - 1.0) * half_size.y);
}

void vertex() {
	page = vec2(pow(UV.x, 1.6), UV.y);
	vec3 p = place(UV);
	float e = 0.02;
	vec3 du = place(vec2(min(UV.x + e, 1.0), UV.y)) - place(vec2(max(UV.x - e, 0.0), UV.y));
	vec3 dv = place(vec2(UV.x, min(UV.y + e, 1.0))) - place(vec2(UV.x, max(UV.y - e, 0.0)));
	NORMAL = normalize(cross(dv, du));
	VERTEX = p;
	rest = vec3(page.x * half_size.x, 0.0, (page.y - 0.5) * 2.0 * half_size.y) + seed;
}

float tone(sampler2D s, vec2 uv) { return dot(sqrt(textureLod(s, uv, 0.8).rgb), vec3(0.30, 0.59, 0.11)); }

float box(vec2 p, vec2 c, vec2 h) { vec2 d = abs(p - c) - h; return max(d.x, d.y); }
float stroke(float d, float w) { float f = fwidth(d) + 1e-5; return 1.0 - smoothstep(w, w + f, abs(d)); }

// 一行行咒文：字與字之間有空隙，筆畫用雜訊切碎
float words(vec2 p, float seed_, float x0, float x1, float y0, float y1) {
	float step_ = 0.082;
	float row = floor((p.y - y0) / step_);
	if (p.y < y0 || y0 + (row + 1.0) * step_ > y1 + 0.001) return 0.0;
	float v = fract((p.y - y0) / step_);
	float last = step(y1 - step_ * 1.6, y0 + row * step_);
	float end = mix(x1, mix(x0, x1, 0.35 + 0.4 * hash3(vec3(seed_, row, 5.0))), last);
	if (p.x < x0 || p.x > end) return 0.0;
	float u = p.x / 0.115 + hash3(vec3(row, seed_, 2.0)) * 7.0;
	float gap = smoothstep(0.0, 0.10, abs(fract(u) - 0.5 - 0.42 * (hash3(vec3(floor(u), row, seed_)) - 0.5)) - 0.05);
	float body = smoothstep(0.24, 0.32, v) * smoothstep(0.78, 0.70, v);
	float px = fwidth(p.x) * 90.0;
	float strokes = step(0.34, noise3(vec3(p.x * 90.0, v * 5.0 + row * 9.0, seed_)));
	return gap * body * mix(strokes, 0.62, smoothstep(0.5, 1.4, px)) * 0.86;
}

// 圓環與星芒的圖解
float diagram(vec2 p, float seed_) {
	float r = length(p), a = atan(p.y, p.x);
	float ink = max(stroke(r - 0.46, 0.005), stroke(r - 0.42, 0.003));
	ink = max(ink, stroke(r - 0.20, 0.003));
	float n = 5.0 + floor(hash3(vec3(seed_, 1.0, 1.0)) * 4.0);
	for (int j = 0; j < 2; j++) {
		float s = TAU / n, b = mod(a + float(j) * s * 0.5, s) - s * 0.5;
		ink = max(ink, stroke(r * cos(b) - 0.42 * cos(s * 0.5) * (j == 0 ? 1.0 : 0.72), 0.003) * step(r, 0.42));
	}
	ink = max(ink, step(0.55, fract(a * 9.0)) * step(0.43, r) * step(r, 0.45) * 0.8);
	return ink;
}

void fragment() {
	bool left = !FRONT_FACING;                          // 背面朝上：現在是左頁
	vec2 p = vec2(left ? 1.0 - page.x : page.x, page.y) * vec2(half_size.x, half_size.y * 2.0);      // 讀的方向：左上角是原點
	vec2 full = vec2(half_size.x, half_size.y * 2.0);
	vec4 art = left ? b_art : a_art;
	float gx = page.x * full.x;                         // 離書溝多遠
	vec2 c0 = vec2(left ? full.x * 0.46 : full.x * 0.54, full.y * 0.5);
	vec2 hf = vec2(full.x * 0.385, full.y * 0.440);
	vec3 paper = vec3(0.80, 0.70, 0.50);
	float g = noise3(vec3(p * 5.0, art.y)) - 0.5;
	paper *= 1.0 + g * 0.10 + (noise3(vec3(p * vec2(60.0, 14.0), 3.0)) - 0.5) * 0.05;
	float rim = min(min(p.x, full.x - p.x), min(p.y, full.y - p.y));
	paper *= mix(vec3(0.80, 0.70, 0.55), vec3(1.0), smoothstep(-0.02, 0.22, rim + g * 0.12));      // 舊書的黃邊

	// 印在紙上的內容
	float ink = max(stroke(box(p, c0, hf), 0.006), stroke(box(p, c0, hf - 0.035), 0.002)) * 0.75;
	vec3 col = paper;
	float x0 = c0.x - hf.x + 0.10, x1 = c0.x + hf.x - 0.10, y0 = c0.y - hf.y + 0.11, y1 = c0.y + hf.y - 0.09;
	float kind = art.x;
	vec2 pic = vec2(x1 - x0, (x1 - x0) / 1.571);
	vec2 at = vec2(x0, kind > 1.5 ? y1 - pic.y : y0 + 0.20);
	if (kind < 2.5 && art.z > 0.5) {                    // 插圖在上半頁或下半頁
		vec2 q = (p - at) / pic;
		if (q.x > 0.0 && q.x < 1.0 && q.y > 0.0 && q.y < 1.0) {
			vec2 z = (q - 0.5) / 1.22 + vec2(0.5, 0.51);  // 主角放大一點
			vec3 t = left ? textureGrad(b_tex, z, dFdx(p) / pic, dFdy(p) / pic).rgb : textureGrad(a_tex, z, dFdx(p) / pic, dFdy(p) / pic).rgb;
			float lum = dot(sqrt(t), vec3(0.30, 0.59, 0.11));
			col = mix(paper, t * vec3(0.98, 0.90, 0.74), art.w);
			col = mix(col, ink_color.rgb, smoothstep(0.66, 0.22, lum) * mix(0.85, 0.35, art.w));
		}
		ink = max(ink, stroke(box(p, at + pic * 0.5, pic * 0.5), 0.005) * 0.8);
	}
	float ty0 = y0 + 0.17, ty1 = y1;
	if (kind < 0.5) ty0 = at.y + pic.y + 0.07;
	else if (kind < 1.5) ty0 = y0 + 0.20;
	else if (kind < 2.5) ty1 = at.y - 0.05;
	else {
		ink = max(ink, diagram(p - vec2(c0.x, y0 + 0.72), art.y));
		ty0 = y0 + 1.27;
	}
	if (kind < 1.5 && kind > 0.5) {                     // 整頁文字：開頭一個大字母
		ink = max(ink, step(box(p, vec2(x0 + 0.13, ty0 + 0.12), vec2(0.12)), 0.0) * 0.62 * step(0.30, noise3(vec3(p * 26.0, art.y))));
		ink = max(ink, words(p, art.y, p.y < ty0 + 0.245 ? x0 + 0.29 : x0, x1, ty0, ty1));
	} else {
		ink = max(ink, words(p, art.y, x0, x1, ty0, ty1));
	}
	vec2 hd = abs(p - vec2(c0.x, y0 + 0.06));            // 標題與花飾
	ink = max(ink, step(hd.x, 0.24 + 0.12 * hash3(vec3(art.y, 3.0, 8.0))) * step(hd.y, 0.040) * step(0.36, noise3(vec3(p.x * 42.0, p.y * 30.0, art.y))));
	ink = max(ink, step(abs(hd.x - 0.50) + abs(p.y - y0 - 0.06), 0.032) * 0.85);
	ink *= 1.0 - smoothstep(0.0, 0.5, spread);
	col = mix(col, paper, smoothstep(0.0, 0.5, spread));
	col = mix(col, ink_color.rgb, clamp(ink, 0.0, 1.0) * 0.86);

	// 跨頁的大插圖
	// 跨頁沉進夜色，圖只剩發光的線條
	vec3 glow = vec3(0.0);
	if (spread > 0.001) {
		vec2 s = vec2((left ? -page.x : page.x) * full.x, p.y - full.y * 0.5) / vec2(4.05, 2.58) + vec2(0.5, 0.515);
		float r = length((s - 0.5) * vec2(1.35, 1.0));
		float n = noise3(vec3(p * 4.0, 2.0)) * 0.55 + noise3(vec3(p * 13.0, 5.0)) * 0.25;
		float drawn = smoothstep(0.0, 0.10, spread * 1.25 - r - n * 0.35) * smoothstep(0.0, 0.12, 1.0 - spread_gone * 1.25 - n * 0.3 + r * 0.2);
		col = mix(col, vec3(0.030, 0.032, 0.090) * (0.8 + g), 0.94 * smoothstep(0.0, 0.10, spread * 1.25 - r + 0.10 - n * 0.35) * (1.0 - smoothstep(0.25, 0.9, spread_gone)));
		if (s.x > 0.0 && s.x < 1.0 && s.y > 0.0 && s.y < 1.0) {
			vec2 o = vec2(1.0, 1.571) / 330.0;
			float dx = tone(spread_tex, s + vec2(o.x, 0.0)) - tone(spread_tex, s - vec2(o.x, 0.0));
			float dy = tone(spread_tex, s + vec2(0.0, o.y)) - tone(spread_tex, s - vec2(0.0, o.y));
			float edge = smoothstep(0.0, 0.16, min(min(s.x, 1.0 - s.x), min(s.y, 1.0 - s.y)));
			float line = smoothstep(0.06, 0.30, length(vec2(dx, dy)));
			float fill = smoothstep(0.70, 0.35, tone(spread_tex, s)) * 0.16;
			glow += spread_color * (line * 1.30 * mix(1.0, 0.40, smoothstep(0.24, 0.52, r)) + fill) * drawn * edge;      // 背景的紋路淡一點，主角才跳出來
		}
		float front = spread * 1.25 - r - n * 0.35;      // 墨線正在畫開的那一圈特別亮
		glow += spread_color * smoothstep(0.09, 0.0, abs(front - 0.02)) * step(spread, 0.995) * 0.9;
	}

	float gutter = exp(-gx * 5.5);
	col *= 1.0 - 0.55 * gutter;
	float e = min(min(1.0 - page.x, 1.0) * full.x, min(page.y, 1.0 - page.y) * full.y);
	col = mix(ink_color.rgb, col, smoothstep(0.6, 1.8, e / (fwidth(e) + 1e-5)));       // 紙邊的墨線
	glow += heat_color * heat * (exp(-gx * 3.2) * 1.1 + 0.06) * mix(1.0, 0.38, smoothstep(0.1, 0.6, spread) * (1.0 - spread_gone));
	v_hatch = pack_hatch(rest);
	EMISSION = col * ambient_color.rgb * 0.9 + glow;
	ALBEDO = col;
	ROUGHNESS = 1.0;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += engrave(max(ndl, -0.15) * 0.75 + 0.25, mix(1.0, ATTENUATION, recv), v_hatch, 0.55) * LIGHT_COLOR;      // 紙會透光，背面不會全黑
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (0.45 + 0.55 * smoothstep(-0.1, 0.3, ndl)) * 0.32;
	}
}

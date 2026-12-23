// 共用：雜訊、排線、分階光照。
global uniform vec4 paper_color : source_color;
global uniform vec4 ink_color : source_color;
global uniform vec4 shade_color : source_color;
global uniform vec4 ambient_color : source_color;
global uniform vec2 paper_fade;      // 由世界中心往外開始、完全變成紙的半徑

float hash3(vec3 p) { p = fract(p * 0.3183 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float noise3(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

vec3 to_linear(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)); }
vec3 to_srgb(vec3 c) { return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c)); }

// 頂點色在兩種渲染器裡的色彩空間不同：這裡統一
// （多重取樣時邊緣像素會外插出負值，先夾住，否則 pow 會變成 NaN 並被光暈放大）
vec3 vertex_linear(vec3 c) {
	c = clamp(c, 0.0, 1.0);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return to_linear(c);
#endif
}
vec3 vertex_data(vec3 c) {
	c = clamp(c, 0.0, 1.0);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return to_srgb(c);
#else
	return c;
#endif
}

// 遠處淡入羊皮紙的程度
float paper_amount(vec3 w) {
	float r = length(vec3(w.x, max(w.y - 3.0, 0.0) * 1.5, w.z));
	return smoothstep(paper_fade.x, paper_fade.y, r + (noise3(w * 0.9) - 0.5) * 3.0);
}

// 等寬排線：依螢幕上的大小自動換疏密，遠近看起來一樣細。回傳 0（線中央）到 1（線與線之間）
float hatch_line(vec3 p, vec3 dir, float px) {
	float u = dot(p, dir) * 46.0;
	float w = length(vec2(dFdx(u), dFdy(u))) + 1e-6;
	float lv = log2(w * px);
	float f = floor(lv);
	float s1 = abs(fract(u * exp2(-f)) - 0.5) * 2.0;
	float s2 = abs(fract(u * exp2(-f - 1.0)) - 0.5) * 2.0;
	return 1.0 - mix(s1, s2, smoothstep(0.55, 1.0, lv - f));
}

float pack_hatch(vec3 p) {
	float h1 = hatch_line(p, vec3(0.62, 0.74, 0.27), 7.5);
	float h2 = hatch_line(p, vec3(-0.70, 0.62, 0.35), 7.5);
	return min(h1, 0.99) + floor(h2 * 63.0) * 2.0;
}

// 平行光：受光面平塗、半影刻斜線、暗部交叉線
vec3 engrave(float ndl, float atten, float packed, float strength) {
	float l = (ndl * 0.5 + 0.5) * mix(0.42, 1.0, atten);
	float h1 = mod(packed, 2.0);
	float h2 = floor(packed * 0.5) / 63.0;
	float lit = smoothstep(0.55, 0.60, l);
	float half_t = smoothstep(0.34, 0.38, l);
	float t1 = clamp((0.66 - l) * 2.0, 0.0, 0.60);
	float ln = smoothstep(t1 + 0.12, t1 - 0.06, h1) * step(0.02, t1);
	float t2 = clamp((0.42 - l) * 2.0, 0.0, 0.50);
	ln = max(ln, smoothstep(t2 + 0.12, t2 - 0.06, h2) * step(0.02, t2));
	float v = mix(mix(0.12, 0.46, half_t), 1.0, lit);
	vec3 col = mix(shade_color.rgb * 1.7, vec3(1.0), clamp(v * 1.15, 0.0, 1.0)) * v;
	col *= 1.0 - ln * 0.80 * strength;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	col *= 0.62;                     // 這個渲染器會在 sRGB 空間疊加光照，看起來較亮
#endif
	return col * 0.32;
}


// 皮膚：柔和的明暗，暗部偏暖，幾乎不用排線，頭髮投下的影子也放輕——臉才不會被線條切碎
vec3 skin_light(float ndl, float atten, float packed) {
	float l = (ndl * 0.5 + 0.5) * mix(0.66, 1.0, atten);
	float v = mix(0.42, 1.0, smoothstep(0.26, 0.74, l));
	v = mix(v, mix(0.52, 1.0, smoothstep(0.47, 0.56, l)), 0.45);
	vec3 col = mix(vec3(0.86, 0.50, 0.47), vec3(1.0), smoothstep(0.40, 0.95, v)) * v;
	float h1 = mod(packed, 2.0);
	float t1 = clamp((0.36 - l) * 2.0, 0.0, 0.45);
	col *= 1.0 - smoothstep(t1 + 0.12, t1 - 0.06, h1) * step(0.02, t1) * 0.45;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	col *= 0.62;
#endif
	return col * 0.32;
}

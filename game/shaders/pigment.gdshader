shader_type spatial;
// 特效粒子：一滴滴顏料。邊緣有墨線、內部分階上色，生命將盡時被紙吃掉，而不是淡出。
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 deep : source_color = vec3(0.1, 0.1, 0.3);
uniform vec3 mid : source_color = vec3(0.2, 0.4, 0.8);
uniform vec3 bright : source_color = vec3(0.8, 0.95, 1.0);
uniform int shape = 0;            // 0 顏料滴 1 星 2 速度線 3 葉 4 水滴 5 煙團 6 羽毛
uniform float opacity = 1.0;
varying float seed;
varying float life;
varying float al;

float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	seed = fract(float(INSTANCE_ID) * 0.6180339);
	life = INSTANCE_CUSTOM.y;
	al = COLOR.a;
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), 1.0);
	vec3 x = INV_VIEW_MATRIX[0].xyz;
	vec3 y = INV_VIEW_MATRIX[1].xyz;
	if (shape == 2 || shape == 4) {              // 沿速度方向拉長
		y = normalize(MODEL_MATRIX[1].xyz);
		x = normalize(cross(y, INV_VIEW_MATRIX[2].xyz) + vec3(1e-4, 0.0, 0.0));
	} else {
		float a = INSTANCE_CUSTOM.x + seed * 6.28;
		if (shape == 1) { a = seed * 0.6; }
		vec3 x0 = x;
		x = x0 * cos(a) + y * sin(a);
		y = y * cos(a) - x0 * sin(a);
	}
	vec3 w = o + x * VERTEX.x * sc.x + y * VERTEX.y * sc.y;
	MODELVIEW_MATRIX = VIEW_MATRIX;
	VERTEX = w;
	NORMAL = INV_VIEW_MATRIX[2].xyz;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float n = n2(p * 2.6 + seed * 40.0);
	float d;
	if (shape == 1) {                            // 四芒星
		vec2 q = abs(p);
		d = pow(q.x, 0.52) + pow(q.y, 0.52) - 0.96;
		d = min(d, r - 0.20);
	} else if (shape == 2) {
		d = abs(p.x) - 0.20 * (1.0 - p.y * p.y) - 0.02;
	} else if (shape == 3) {
		d = abs(p.x) - 0.42 * (1.0 - pow(abs(p.y), 1.6)) + 0.03;
	} else if (shape == 4) {
		float t = clamp(p.y * 0.5 + 0.5, 0.0, 1.0);
		d = abs(p.x) - 0.55 * sqrt(max(t * (1.0 - t) * 2.2, 0.0)) * (1.0 - 0.55 * t);
	} else if (shape == 5) {
		d = r - 0.80 + (n - 0.5) * 0.55 + 0.06 * sin(a * 5.0 + seed * 20.0);
	} else if (shape == 6) {
		d = abs(p.x) - 0.26 * (1.0 - pow(abs(p.y), 2.2)) + 0.05 * step(0.6, fract(p.y * 7.0 + abs(p.x) * 3.0));
	} else {
		d = r - 0.68 + (n - 0.5) * 0.5;
	}
	// 從裡面被啃掉
	float bite = smoothstep(0.35, 1.0, life);
	float e = n2(p * 3.2 + seed * 17.0 + 5.0);
	d = max(d, (bite * 1.25 - e) * 0.6);
	float w = max(fwidth(d), 0.001);
	float inside = smoothstep(w, -w, d);
	if (inside * al < 0.02) discard;
	float rim = smoothstep(-0.02 - w * 2.2, -0.02 - w * 0.6, d);
	float tone = -d * 1.5 + 0.25 * (p.y * -1.0) + (n - 0.5) * 0.5;
	vec3 c = mix(mid, bright, smoothstep(0.42, 0.50, tone));
	if (shape == 3 || shape == 6) { c = mix(c, deep, smoothstep(0.05, 0.0, abs(p.x)) * 0.6); }
	c = mix(c, deep, rim);
	ALBEDO = c;
	ALPHA = inside * clamp(al * 1.6, 0.0, 1.0) * opacity;
}

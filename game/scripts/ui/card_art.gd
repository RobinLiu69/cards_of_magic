extends RefCounted
## 法術、任務等沒有 3D 模型的卡圖，以及所有卡圖的背景：依元素或派系以著色器繪製。

const KINDS := {"fire": 0, "water": 1, "wood": 2, "wind": 3, "earth": 4, "warlock": 5, "holy": 6, "arcane": 7, "plague": 8, "elemental": 9}

const SHADER := """
shader_type canvas_item;
uniform int kind = 7;
uniform vec3 tint : source_color = vec3(0.5, 0.5, 1.0);
uniform float seed = 0.0;
uniform float strength = 1.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) { float v = 0.0; float a = 0.5; for (int i = 0; i < 4; i++) { v += a * noise(p); p = p * 2.03 + 3.7; a *= 0.5; } return v; }
float ring(float r, float at, float w) { return smoothstep(w, 0.0, abs(r - at)); }
float seg(vec2 p, vec2 a, vec2 b) { vec2 pa = p - a; vec2 ba = b - a; float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0); return length(pa - ba * h); }
void fragment() {
	vec2 uv = UV;
	vec2 p = (uv - 0.5) * vec2(1.571, 1.0) * 2.0;   // 中心為原點，高度 -1..1
	float r = length(p);
	float a = atan(p.y, p.x);
	float t = TIME * 0.6 + seed * 17.0;
	vec3 dark = tint * 0.10;
	vec3 col = mix(tint * 0.55, dark, smoothstep(0.1, 1.5, r));
	vec3 hot = mix(tint, vec3(1.0), 0.55);
	if (kind == 0) {
		float n = fbm(vec2(p.x * 2.2 + seed * 9.0, p.y * 1.7 + t * 1.6));
		float f = n + (p.y * 0.55 + 0.1) - abs(p.x) * 0.28;
		col = mix(vec3(0.10, 0.02, 0.01), vec3(0.85, 0.18, 0.03), smoothstep(0.35, 0.65, f));
		col = mix(col, vec3(1.0, 0.62, 0.12), smoothstep(0.62, 0.85, f));
		col = mix(col, vec3(1.0, 0.95, 0.6), smoothstep(0.85, 1.1, f));
	} else if (kind == 1) {
		col = mix(vec3(0.02, 0.08, 0.22), vec3(0.08, 0.35, 0.7), uv.y);
		for (int i = 0; i < 5; i++) {
			float fi = float(i);
			float y = -0.55 + fi * 0.36 + sin(p.x * (2.2 + fi * 0.4) + t * (1.0 + fi * 0.2) + fi * 1.9 + seed * 6.0) * 0.13;
			col += vec3(0.25, 0.6, 0.95) * smoothstep(0.05, 0.0, abs(p.y - y)) * 0.75;
			col = mix(col, vec3(0.07, 0.3, 0.68), smoothstep(y, y + 0.5, p.y) * 0.25);
		}
	} else if (kind == 2) {
		col = mix(vec3(0.03, 0.12, 0.03), vec3(0.16, 0.42, 0.1), fbm(p * 2.0 + seed * 5.0));
		for (int i = 0; i < 6; i++) {
			float an = float(i) * 1.0472 + seed * 3.0 + sin(t * 0.4) * 0.06;
			vec2 d = vec2(cos(an), sin(an));
			vec2 q = vec2(dot(p, d), dot(p, vec2(-d.y, d.x)));
			float leaf = smoothstep(0.03, 0.0, abs(q.y) - 0.24 * sin(clamp((q.x - 0.12) / 0.85, 0.0, 1.0) * 3.14159));
			leaf *= step(0.12, q.x) * step(q.x, 0.97);
			col = mix(col, mix(vec3(0.2, 0.62, 0.18), vec3(0.65, 0.95, 0.35), q.x), leaf * 0.85);
			col = mix(col, vec3(0.1, 0.35, 0.1), leaf * smoothstep(0.02, 0.0, abs(q.y)));
		}
	} else if (kind == 3) {
		float s = sin(a * 3.0 + log(r + 0.08) * 5.5 + t * 2.2);
		col = mix(vec3(0.05, 0.16, 0.19), vec3(0.28, 0.56, 0.56), fbm(p * 1.8 + t * 0.2));
		col += vec3(0.7, 1.0, 0.95) * smoothstep(0.72, 1.0, s) * smoothstep(1.5, 0.2, r) * 0.8;
	} else if (kind == 4) {
		vec2 g = p * 2.4 + seed * 7.0; vec2 ip = floor(g); vec2 fp = fract(g);
		float d1 = 9.0; float d2 = 9.0; vec2 idm = vec2(0.0);
		for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y)); vec2 c = o + vec2(hash(ip + o), hash(ip + o + 31.7)) - fp; float d = dot(c, c);
			if (d < d1) { d2 = d1; d1 = d; idm = ip + o; } else if (d < d2) { d2 = d; }
		}
		float edge = sqrt(d2) - sqrt(d1);
		col = mix(vec3(0.34, 0.24, 0.14), vec3(0.66, 0.5, 0.32), hash(idm)) * (0.55 + 0.6 * smoothstep(0.0, 0.5, edge));
		col += vec3(1.0, 0.7, 0.3) * smoothstep(0.07, 0.0, edge) * (0.4 + 0.2 * sin(t * 2.0));
		col *= 1.15 - r * 0.45;
	} else if (kind == 5) {
		float s = sin(a * 2.0 - log(r + 0.05) * 5.0 - t * 1.6 + fbm(p * 2.5 + seed * 8.0) * 3.5);
		col = mix(vec3(0.05, 0.01, 0.09), vec3(0.4, 0.1, 0.62), smoothstep(-0.2, 1.0, s) * smoothstep(1.6, 0.1, r));
		col += vec3(0.75, 0.3, 1.0) * smoothstep(0.85, 1.0, s) * 0.5;
		col = mix(col, vec3(0.02, 0.0, 0.04), smoothstep(0.34, 0.1, r));
		col += vec3(0.8, 0.35, 1.0) * ring(r, 0.36, 0.05) * 0.8;
	} else if (kind == 6) {
		vec2 c = p + vec2(0.0, 0.25);
		float ra = atan(c.y, c.x);
		float rays = pow(abs(sin(ra * 7.0 + seed * 4.0 + sin(t * 0.3) * 0.3)), 6.0) + 0.5 * pow(abs(sin(ra * 13.0 - t * 0.2)), 8.0);
		float l = length(c);
		col = mix(vec3(0.95, 0.75, 0.32), vec3(0.24, 0.14, 0.08), smoothstep(0.0, 1.55, l));
		col += vec3(1.0, 0.9, 0.55) * rays * smoothstep(1.7, 0.2, l) * 0.42;
		col += vec3(1.0, 0.97, 0.85) * smoothstep(0.42, 0.0, l) * 0.7;
	} else if (kind == 7) {
		col = mix(vec3(0.10, 0.14, 0.42), vec3(0.015, 0.02, 0.09), smoothstep(0.0, 1.5, r));
		float star = step(0.985, hash(floor(uv * vec2(70.0, 45.0)) + seed));
		col += vec3(0.7, 0.8, 1.0) * star * (0.4 + 0.4 * sin(t * 3.0 + hash(floor(uv * 60.0)) * 9.0));
		float lines = ring(r, 0.86, 0.025) + ring(r, 0.74, 0.018) + ring(r, 0.36, 0.018);
		float n = 5.0 + floor(seed * 3.0);
		for (int i = 0; i < 8; i++) {
			if (float(i) >= n) break;
			float a1 = float(i) * 6.28318 / n + t * 0.15; float a2 = a1 + 6.28318 * 2.0 / n;
			lines += smoothstep(0.02, 0.0, seg(p, vec2(cos(a1), sin(a1)) * 0.74, vec2(cos(a2), sin(a2)) * 0.74));
		}
		lines += step(0.8, sin(a * 28.0 - t)) * smoothstep(0.05, 0.02, abs(r - 0.80));
		col += vec3(0.45, 0.62, 1.0) * lines * 0.85;
	} else if (kind == 8) {
		col = mix(vec3(0.04, 0.09, 0.02), vec3(0.24, 0.42, 0.06), fbm(p * 1.8 + vec2(0.0, t * 0.3) + seed * 6.0));
		for (int i = 0; i < 9; i++) {
			float fi = float(i);
			vec2 c = vec2(hash(vec2(fi, seed + 1.0)) * 2.8 - 1.4, 1.2 - fract(hash(vec2(seed, fi)) + t * (0.06 + 0.05 * hash(vec2(fi, 4.0)))) * 2.5);
			float br = 0.08 + 0.2 * hash(vec2(fi, 7.0 + seed));
			float d = length(p - c);
			col = mix(col, vec3(0.42, 0.78, 0.12), smoothstep(br, br - 0.03, d) * 0.5);
			col += vec3(0.7, 1.0, 0.35) * ring(d, br, 0.03) * 0.6;
			col += vec3(0.9, 1.0, 0.8) * smoothstep(0.05, 0.0, length(p - c + br * 0.4)) * 0.6;
		}
	} else {
		float k = mod(a / 6.28318 * 5.0 + t * 0.12, 5.0);
		vec3 c0 = vec3(0.95, 0.35, 0.1); vec3 c1 = vec3(0.2, 0.5, 0.95); vec3 c2 = vec3(0.3, 0.75, 0.25); vec3 c3 = vec3(0.6, 0.95, 0.88); vec3 c4 = vec3(0.68, 0.5, 0.28);
		vec3 m = k < 1.0 ? mix(c0, c1, k) : k < 2.0 ? mix(c1, c2, k - 1.0) : k < 3.0 ? mix(c2, c3, k - 2.0) : k < 4.0 ? mix(c3, c4, k - 3.0) : mix(c4, c0, k - 4.0);
		col = m * (0.35 + 0.6 * fbm(p * 2.0 + t * 0.2)) * (1.25 - r * 0.5);
		col += vec3(1.0) * ring(r, 0.6, 0.02) * 0.5;
	}
	col = mix(dark, col, strength);
	col *= 1.0 - 0.35 * smoothstep(0.7, 1.7, r);
	COLOR = vec4(col, 1.0);
}
"""

static var _shader: Shader
static var _mats := {}


## background = true 時調暗，作為模型肖像的背景
static func material(id: String, background := false) -> ShaderMaterial:
	var key := "%s|%s" % [id, background]
	if _mats.has(key):
		return _mats[key]
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var d: Dictionary = CardDB.card(id)
	var el := str(d.get("element", ""))
	var kind := str(d.get("faction", ""))
	if el != "" and KINDS.has(el):
		kind = el
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("kind", int(KINDS.get(kind, 7)))
	m.set_shader_parameter("tint", CardDB.card_color(id))
	m.set_shader_parameter("seed", float(absi(hash(id)) % 1000) / 1000.0)
	m.set_shader_parameter("strength", 0.5 if background else 1.0)
	_mats[key] = m
	return m

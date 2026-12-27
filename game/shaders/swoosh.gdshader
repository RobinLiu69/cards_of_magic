shader_type spatial;
// 刀光：刀刃掃過的那片扇形。外緣亮、往內拖成一絲一絲的刻線，舊的先被紙吃掉。
// UV.x 沿著刀走的方向 0→1，UV.y 從刀柄 0 到刀尖 1
render_mode unshaded, cull_disabled, shadows_disabled;
uniform vec3 deep : source_color = vec3(0.1, 0.1, 0.3);
uniform vec3 mid : source_color = vec3(0.2, 0.4, 0.8);
uniform vec3 bright : source_color = vec3(0.8, 0.95, 1.0);
uniform vec3 core : source_color = vec3(1.0);
uniform float head = 0.0;                            // 刀現在在哪裡
uniform float tail = 0.6;                            // 拖多長
uniform float erase = 0.0;
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
void fragment() {
	float age = (head - UV.x) / max(tail, 0.01);
	if (age < 0.0 || age > 1.0) discard;
	float s = n2(vec2(UV.y * 34.0, UV.x * 2.5 + 3.0));        // 沿著弧線的細絲
	float inner = mix(0.30, 0.93, pow(age, 0.62));            // 越舊的地方越薄
	float d = UV.y - inner - (s - 0.5) * 0.42 * (0.35 + age);
	float edge = 1.0 - UV.y;
	if (d < 0.0 || s * 0.75 + 0.2 * (1.0 - age) < erase) discard;
	float w = fwidth(UV.y) * 1.6;
	vec3 c = mix(mid, bright, smoothstep(0.10, 0.13, d + (s - 0.5) * 0.12));
	c = mix(c, core, smoothstep(0.20, 0.24, d) * smoothstep(0.75, 0.35, age));
	c = mix(c, deep, max(smoothstep(w * 1.5, w * 0.5, edge), smoothstep(0.03, 0.01, d)));
	ALBEDO = c;
}

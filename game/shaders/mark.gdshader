shader_type spatial;
// 單位腳下的記號：隊伍色的墨圈；可行動、可選取時外圈轉亮；嘲諷時多一圈盾釘
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 team : source_color = vec3(0.2, 0.4, 0.7);
uniform vec4 hi = vec4(0.0);          // rgb + 強度
uniform float taunt = 0.0;
uniform float gone = 0.0;
uniform vec3 ink : source_color = vec3(0.094, 0.082, 0.137);
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
float band(float r, float a, float b) { float f = max(fwidth(r), 1e-4); return smoothstep(a - f, a + f, r) * smoothstep(b + f, b - f, r); }
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p) + (n2(p * 5.0) - 0.5) * 0.016;
	float a = atan(p.y, p.x);
	vec3 c = ink;
	float al = smoothstep(0.62, 0.0, r) * 0.30;                        // 腳下的墨影
	float k = band(r, 0.555, 0.660);
	c = mix(c, ink, k); al = max(al, k);
	float t = band(r, 0.575, 0.640);
	c = mix(c, team, t);
	if (taunt > 0.5) {
		float s = fract(a * 10.0 / TAU + 0.5) - 0.5;
		float w = 0.33 - max(r - 0.80, 0.0) * 2.6;
		float n = step(abs(s), w) * band(r, 0.68, 0.885);
		float m = step(abs(s), w - 0.085) * band(r, 0.705, 0.850);
		c = mix(c, ink, n); al = max(al, n);
		c = mix(c, mix(vec3(0.57, 0.32, 0.05), vec3(0.93, 0.68, 0.22), step(s, 0.0)), m);
	}
	if (hi.a > 0.01) {
		float dash = step(0.18, fract(a * 9.0 / TAU + TIME * 0.12));
		float o = band(r, 0.90, 1.0) * dash;
		float i = band(r, 0.918, 0.982) * step(0.21, fract(a * 9.0 / TAU + TIME * 0.12)) * step(fract(a * 9.0 / TAU + TIME * 0.12), 0.97);
		c = mix(c, ink, o); al = max(al, o * hi.a);
		c = mix(c, hi.rgb * (1.05 + 0.25 * sin(TIME * 5.0)), i);
		float wash = band(r, 0.0, 0.90) * (0.16 + 0.05 * sin(TIME * 5.0)) * hi.a;
		c = mix(hi.rgb, c, clamp(al * 1.2, 0.0, 1.0));
		al = max(al, wash);
	}
	ALBEDO = c;
	ALPHA = al * step(gone, n2(p * 9.0) * 0.85 + 0.12) * step(gone, 0.99);
}

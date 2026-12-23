shader_type spatial;
// 木板內側的奧術結界：平時只有淡淡的構圖線，被波及時從落點盪開
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 color : source_color = vec3(0.30, 0.66, 1.0);
uniform float height = 4.0;
uniform vec4 hits[4];          // xyz 落點、w 經過時間（<0 無）
varying vec3 wpos;
float edge(float d, float px) { return smoothstep(px, 0.0, abs(d) / max(fwidth(d), 1e-5)); }
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float h = clamp(wpos.y / height, 0.0, 1.0);
	float a = atan(wpos.z, wpos.x);
	float u = a * 36.0 / TAU;
	float v = wpos.y * 1.1;
	// 菱形網格
	float g = max(edge(fract(u + v) - 0.5, 1.1), edge(fract(u - v) - 0.5, 1.1));
	float flick = 0.5 + 0.5 * sin(TIME * 0.8 + a * 5.0 + wpos.y);
	float al = g * 0.16 * flick * (1.0 - h) + 0.05 * (1.0 - h) + smoothstep(0.05, 0.0, h) * 0.4;
	for (int i = 0; i < 4; i++) {
		if (hits[i].w < 0.0) { continue; }
		float d = distance(wpos, hits[i].xyz);
		float t = hits[i].w;
		float ring = smoothstep(0.5, 0.0, abs(d - t * 7.0)) * (1.0 - t);
		al += ring * (0.35 + g * 0.8) + g * (1.0 - t) * smoothstep(4.0, 0.0, d) * 0.6;
	}
	ALBEDO = mix(color, vec3(0.85, 0.97, 1.0), clamp(al * 1.2, 0.0, 1.0));
	ALPHA = clamp(al, 0.0, 0.85);
}

shader_type spatial;
// 護盾與結界：玻璃罩般的薄殼，邊緣有墨線與刻度，表面是緩緩轉動的構圖線
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled;
uniform vec3 deep : source_color = vec3(0.05, 0.12, 0.3);
uniform vec3 mid : source_color = vec3(0.12, 0.34, 0.72);
uniform vec3 bright : source_color = vec3(0.6, 0.9, 1.0);
uniform float alpha = 1.0;
uniform float grow = 1.0;
float ln(float d, float px) { return smoothstep(px, 0.0, abs(d) / max(fwidth(d), 1e-5)); }
void fragment() {
	float f = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float u = UV.x * 12.0 + TIME * 0.12;
	float v = UV.y * 8.0;
	float g = max(ln(fract(u + v) - 0.5, 1.4), ln(fract(u - v) - 0.5, 1.4)) * smoothstep(0.02, 0.2, UV.y);
	float up = 1.0 - UV.y;
	if (up > grow + 0.02) discard;
	float front = smoothstep(0.05, 0.0, abs(up - grow)) * step(grow, 0.99);
	float edge = smoothstep(0.80, 0.86, f);
	float line = smoothstep(0.93, 0.95, f);
	vec2 q = NORMAL.xy;
	float glint = smoothstep(0.05, 0.0, abs(length(q - vec2(-0.12, 0.10)) - 0.62)) * step(q.x, -0.18) * step(0.12, q.y);
	vec3 c = mix(mid, bright, clamp(edge + g * 0.6 + glint + front, 0.0, 1.0));
	c = mix(c, deep, line);
	ALBEDO = c;
	ALPHA = clamp(0.02 + f * f * 0.30 + g * (0.10 + f * 0.40) + edge * 0.5 + line + glint * 0.8 + front, 0.0, 1.0) * alpha;
}

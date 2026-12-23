shader_type spatial;
// 浮在魔力身體表面的星圖連線與眼睛
render_mode cull_back, unshaded, shadows_disabled;
uniform vec3 color : source_color = vec3(0.92, 1.0, 1.0);
uniform vec3 line_col : source_color = vec3(0.55, 0.88, 1.0);
uniform float form = 1.0;
uniform float form_height = 1.5;
uniform float energy = 1.35;
varying vec3 rest;
void vertex() { rest = vec3(UV2.x, UV.y, UV2.y); }
void fragment() {
	if (form * 1.4 - 0.2 < rest.y / max(form_height, 0.1)) discard;
	float tw = 0.8 + 0.2 * sin(TIME * 2.5 + rest.x * 9.0 + rest.y * 13.0 + rest.z * 7.0);
	ALBEDO = mix(line_col, color * energy * tw, smoothstep(0.85, 0.95, COLOR.r));
}

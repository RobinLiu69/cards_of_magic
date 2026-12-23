shader_type spatial;
// 插圖的地面：只留下影子與一點石磚的顏色，往外淡進紙裡
render_mode cull_back, specular_disabled, ambient_light_disabled, depth_draw_never;
uniform vec3 color : source_color = vec3(0.72, 0.64, 0.50);
uniform float radius = 2.0;
#include "res://shaders/ink_common.gdshaderinc"
varying vec3 w;
varying float hh;
void vertex() { w = VERTEX; }
void fragment() {
	float r = length(w.xz) / radius + (noise3(w * 2.2) - 0.5) * 0.35;
	hh = pack_hatch(w);
	ALBEDO = color * (0.92 + 0.2 * noise3(w * 9.0));
	EMISSION = color * ambient_color.rgb * 0.9;
	ALPHA = smoothstep(1.0, 0.45, r) * 0.80;
	ROUGHNESS = 1.0;
}
void light() { DIFFUSE_LIGHT += engrave(dot(NORMAL, LIGHT), ATTENUATION, hh, 1.0) * LIGHT_COLOR; }

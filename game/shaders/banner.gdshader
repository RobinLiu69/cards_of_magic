shader_type spatial;
// 掛旗：貼圖提供圖案與燕尾外形，布面緩緩擺動
render_mode cull_disabled, specular_disabled, ambient_light_disabled;
#include "res://shaders/ink_common.gdshaderinc"
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float phase = 0.0;
varying vec3 wpos;
varying vec3 rest;
varying float v_hatch;
void vertex() {
	float k = UV.y * UV.y;
	float s = sin(TIME * 1.1 + phase + UV.y * 3.0) * 0.10 + sin(TIME * 1.9 + phase * 2.0 + UV.x * 4.0 + UV.y * 5.0) * 0.04;
	VERTEX.z += s * k + sin(UV.x * 9.4) * 0.035;
	NORMAL = normalize(vec3(-cos(UV.x * 9.4) * 0.30, 0.0, 1.0));
	rest = vec3(UV * vec2(1.4, 4.0), 0.0);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec4 t = texture(tex, UV);
	if (t.a < 0.5) { discard; }
	float rim = smoothstep(0.985, 0.75, t.a);
	vec3 c = mix(t.rgb, ink_color.rgb, rim);
	v_hatch = pack_hatch(rest);
	float fade = paper_amount(wpos);
	ALBEDO = c * (1.0 - fade);
	EMISSION = mix(c * ambient_color.rgb, paper_color.rgb * 0.97, fade);
	ROUGHNESS = 1.0;
}
void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += engrave(dot(NORMAL, LIGHT) * 1.0, ATTENUATION, v_hatch, 0.8) * LIGHT_COLOR;
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * 0.2;
	}
}

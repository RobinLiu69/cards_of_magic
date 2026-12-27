shader_type spatial;
// 墨線外框：把背面往外推一點點。線條粗細微微抖動，像手工刻線
render_mode unshaded, cull_front, shadows_disabled, ambient_light_disabled;

uniform float width = 2.0;                              // 1080p 下的像素
uniform vec4 line_color : source_color = vec4(0.0);     // a>0 時取代墨色
uniform float form = 1.0;
uniform float form_height = 1.5;
uniform bool raw_mesh = false;
uniform float energy = 1.0;
#include "res://shaders/ink_common.gdshaderinc"
#include "res://shaders/cut.gdshaderinc"
varying vec3 rest;
varying vec3 wpos;

void vertex() {
	rest = raw_mesh ? VERTEX : vec3(UV2.x, UV.y, UV2.y);
	VERTEX = cut_move(VERTEX);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	vec3 n = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL + vec3(0.0, 0.0, 1e-5));
	float px = width * VIEWPORT_SIZE.y / 1080.0;
	px *= clamp(13.0 / max(clip.w, 0.5), 0.55, 1.7);    // 遠的線細一點
	px *= 0.72 + 0.6 * noise3(rest * 5.0);
	vec2 d = n.xy / max(length(n.xy), 0.2);
	if (!raw_mesh && floor(UV.x + 0.01) == 10.0) px *= 0.62;
	clip.xy += d * px * 2.0 / VIEWPORT_SIZE * clip.w;
	// 五官與小飾物（非發光材質而參數大於 0.5）不描邊，否則遠看臉會糊成一團
	float mat_id = floor(UV.x + 0.01);
	if (!raw_mesh && mat_id != 2.0 && UV.x - mat_id > 0.5) clip = vec4(2.0, 2.0, 2.0, 1.0);
	POSITION = clip;
}

void fragment() {
	if (form < 0.999) {
		float n = noise3(rest * 9.0) * 0.55 + noise3(rest * 23.0) * 0.25;
		float h = clamp(rest.y / max(form_height, 0.1), 0.0, 1.0);
		if (form * 1.9 - 0.1 - h * 0.9 - n * 0.8 < 0.0) discard;
	}
	float fade = smoothstep(paper_fade.x, paper_fade.y * 1.15, length(vec3(wpos.x, max(wpos.y - 3.0, 0.0) * 1.5, wpos.z)));
	if (fade > 0.85 - noise3(wpos * 2.0) * 0.45) discard;
	vec3 c = mix(ink_color.rgb, line_color.rgb, line_color.a) * energy;
	ALBEDO = mix(c, paper_color.rgb, fade * 0.85);
}

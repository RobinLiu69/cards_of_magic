shader_type spatial;
// 召喚大廳裡的肖像：還沒遇見的英雄只有夜色底上的淡金線稿，遇見之後顏料才從中間暈開
render_mode unshaded, cull_disabled, shadows_disabled;

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform float met : hint_range(0.0, 1.0) = 0.0;
uniform float dim : hint_range(0.0, 1.0) = 0.80;
uniform vec3 night : source_color = vec3(0.075, 0.075, 0.17);
uniform vec3 line : source_color = vec3(0.80, 0.68, 0.42);
uniform vec3 rim : source_color = vec3(0.45, 0.80, 1.0);

float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n2(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec3 c = texture(tex, UV).rgb;
	float g = dot(sqrt(c), vec3(0.30, 0.59, 0.11));
	vec3 sketch = mix(night, line, smoothstep(0.62, 0.18, g) * 0.42);
	float d = length((UV - 0.5) * vec2(1.57, 1.0)) * 0.95 + (n2(UV * 9.0) - 0.5) * 0.30;
	float k = met * 1.35 - d;
	float in_ = smoothstep(-0.01, 0.02, k);
	ALBEDO = mix(sketch, c * dim, in_) + rim * smoothstep(0.10, 0.0, abs(k)) * step(0.001, met) * step(met, 0.999);
}

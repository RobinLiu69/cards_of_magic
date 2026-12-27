shader_type canvas_item;
// 衝擊格：最重的一擊落下時，畫面有一瞬間變回還沒上色的銅版——只剩墨與紙，刻線從命中點往外放射
uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform vec4 paper : source_color = vec4(0.90, 0.84, 0.71, 1.0);
uniform vec4 ink : source_color = vec4(0.11, 0.10, 0.15, 1.0);
uniform vec4 glow : source_color = vec4(1.0, 0.88, 0.54, 1.0);
uniform vec2 at = vec2(0.5);
uniform float amount = 1.0;
float h(float x) { return fract(sin(x * 127.1) * 43758.5453); }
void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	vec2 v = (SCREEN_UV - at) * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	float r = length(v);
	float a = atan(v.y, v.x) / TAU + 0.5;
	float k = floor(a * 150.0);
	float ray = smoothstep(0.5, 0.42, abs(fract(a * 150.0) - 0.5) * 2.0 / (0.25 + 0.75 * h(k))) * step(0.20 + 0.30 * h(k + 7.0), r);
	float hatch = step(0.5, fract((FRAGCOORD.x + FRAGCOORD.y) / 7.0));
	float tone = smoothstep(0.30, 0.34, l + (hatch - 0.5) * 0.22);
	tone = min(tone, 1.0 - ray * 0.85);
	vec3 o = mix(ink.rgb, paper.rgb, tone);
	float sat = max(c.r, max(c.g, c.b)) - min(c.r, min(c.g, c.b));
	o = mix(o, glow.rgb, smoothstep(0.42, 0.50, sat) * step(0.45, l) * smoothstep(0.45, 0.30, r));
	COLOR = vec4(o, amount);
}

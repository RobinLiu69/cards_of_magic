shader_type canvas_item;
// 卡牌四周的光：貼著邊緣的暈、往外轉的光芒，以及掃過牌面的一道反光。疊在卡牌上面
render_mode blend_add, unshaded;

uniform vec4 color : source_color = vec4(0.4, 0.7, 1.0, 1.0);
uniform vec4 core : source_color = vec4(1.0);
uniform float power = 1.0;
uniform float rays : hint_range(0.0, 1.0) = 0.0;
uniform float sweep : hint_range(0.0, 1.0) = 0.0;
uniform vec2 area = vec2(400.0, 480.0);              // 這塊畫布的大小（像素）
uniform vec2 card = vec2(224.0, 325.0);
uniform float seed = 0.0;

float h1(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float n1(float x) { float i = floor(x); float f = fract(x); f = f * f * (3.0 - 2.0 * f); return mix(h1(i), h1(i + 1.0), f); }

void fragment() {
	vec2 p = (UV - 0.5) * area;
	vec2 q = abs(p) - card * 0.5 + 12.0;
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 12.0;
	float t = TIME + seed * 10.0;
	float v = 0.0;
	float w = 0.0;
	if (d > 0.0) {
		float reach = min(area.x - card.x, area.y - card.y) * 0.5;
		float edge = smoothstep(reach, reach * 0.55, d);
		v = exp(-d / (reach * 0.16)) * (0.85 + 0.15 * sin(t * 2.4));
		w = exp(-d / 5.0) * 0.7;
		float a = atan(p.y, p.x) / 6.2831853 + 0.5;
		// 兩層光芒往相反方向轉；取整數倍才接得起來
		float r1 = pow(n1(mod(a * 26.0 + t * 0.35, 26.0)), 3.0);
		float r2 = pow(n1(mod(a * 41.0 - t * 0.55 + 50.0, 41.0) + 60.0), 4.0);
		v += (r1 + r2) * rays * smoothstep(reach, 0.0, d) * 1.25;
		v *= edge;
		w *= edge;
	} else {
		float s = fract(t * 0.32) * 3.4 - 1.2;
		float k = (UV.x - 0.5) * area.x / card.x + 0.5 + (UV.y - 0.5) * 0.45;
		v = smoothstep(0.13, 0.0, abs(k - s)) * sweep * 0.5;
		v += exp(d / 9.0) * 0.45;
	}
	COLOR = vec4((color.rgb * v + core.rgb * w) * power, 1.0);
}

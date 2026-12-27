shader_type canvas_item;
// 還沒遇見的英雄：插圖褪成一張淡淡的鉛筆底稿
uniform vec3 paper : source_color = vec3(0.925, 0.878, 0.776);
uniform vec3 pencil : source_color = vec3(0.45, 0.42, 0.40);

void fragment() {
	float g = dot(texture(TEXTURE, UV).rgb, vec3(0.30, 0.59, 0.11));
	COLOR.rgb = mix(pencil, paper, smoothstep(0.02, 0.62, g) * 0.8 + 0.1);
}

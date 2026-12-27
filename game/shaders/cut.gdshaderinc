// 切口：刀刃切進身體時，身體沿著刀走過的面錯開、從裂縫裡發光，冷下來變成一道墨痕再消失。
// 由 unit_node.gd 的 cut() 設定。位置是模型座標，長度都換算成公尺（cut_k）。最多同時兩道。
// 兩道切口各自展開寫（不用迴圈去索引陣列：有些驅動編譯會出錯）。
uniform vec4 cut_plane_a = vec4(0.0);                  // 切面：法線、位置；貫穿的孔則是孔心
uniform vec4 cut_dir_a = vec4(0.0);                    // 刀往哪裡走、已經走到哪裡
uniform vec4 cut_info_a = vec4(0.0);                   // 亮度、兩半錯開多遠、孔的半徑（0 是切面）、裂縫多寬
uniform vec4 cut_plane_b = vec4(0.0);
uniform vec4 cut_dir_b = vec4(0.0);
uniform vec4 cut_info_b = vec4(0.0);
uniform vec3 cut_hot : source_color = vec3(1.0);
uniform vec3 cut_mid : source_color = vec3(1.0);
uniform vec3 cut_deep : source_color = vec3(0.0);
uniform float cut_k = 1.0;

float cut_far(vec4 plane, vec4 dir, vec4 info, vec3 p) {
	vec3 q = (p - plane.xyz) * cut_k;
	float hole = max(length(q - dir.xyz * dot(q, dir.xyz)) - info.z, 0.0);
	return info.z > 0.0 ? hole : (dot(p, plane.xyz) - plane.w) * cut_k;
}

// 刀已經走過這裡了嗎
float cut_past(vec4 dir, vec3 p) {
	return smoothstep(-0.02, 0.10, dir.w - dot(p, dir.xyz) * cut_k);
}

vec3 cut_shift(vec4 plane, vec4 dir, vec4 info, vec3 p) {
	float d = cut_far(plane, dir, info, p);
	float s = sign(d) * smoothstep(0.0, 0.03, abs(d)) * cut_past(dir, p) * step(info.z, 0.0);
	return (plane.xyz + dir.xyz * 0.55) * s * info.y / cut_k;
}

vec3 cut_move(vec3 p) {
	vec3 v = p;
	if (cut_info_a.y != 0.0) v += cut_shift(cut_plane_a, cut_dir_a, cut_info_a, p);
	if (cut_info_b.y != 0.0) v += cut_shift(cut_plane_b, cut_dir_b, cut_info_b, p);
	return v;
}

// 一道切口：(墨邊, 有顏色的火, 白熱的芯, 照在旁邊皮膚上的光)
// face：這一小塊表面的法線。表面和刀面快要平行時，離刀面很近的範圍會很大，要換算成沿著表面走的距離，裂縫才不會糊成一片
vec4 cut_one(vec4 plane, vec4 dir, vec4 info, vec3 p, vec3 face, float n) {
	float g = info.x * cut_past(dir, p);
	float slope = info.z > 0.0 ? 1.0 : max(length(cross(face, plane.xyz)), 0.28);
	float d = abs(cut_far(plane, dir, info, p)) / slope + (n - 0.5) * 0.045;
	float w = info.w * smoothstep(0.0, 0.8, g);
	return vec4(
		(1.0 - smoothstep(w * 1.75 + 0.010, w * 1.75 + 0.026, d)) * smoothstep(0.0, 0.12, g),
		(1.0 - smoothstep(w * 1.4 - 0.006, w * 1.4 + 0.004, d)) * smoothstep(0.10, 0.35, g),
		(1.0 - smoothstep(w * 0.62 - 0.006, w * 0.62 + 0.004, d)) * smoothstep(0.30, 0.65, g),
		exp(-d * d / 0.035) * g * 0.55);
}

vec4 cut_light(vec3 p, float n) {
	vec3 u = dFdx(p); vec3 v = dFdy(p);
	vec3 face = cross(u, v) / max(length(cross(u, v)), 1e-12);
	vec4 a = vec4(0.0);
	if (cut_info_a.x > 0.0) a = cut_one(cut_plane_a, cut_dir_a, cut_info_a, p, face, n);
	if (cut_info_b.x > 0.0) a = max(a, cut_one(cut_plane_b, cut_dir_b, cut_info_b, p, face, n));
	return a;
}

vec3 cut_color(vec4 l) { return mix(mix(cut_deep * 0.5, cut_mid, l.y), cut_hot * 1.35, l.z); }

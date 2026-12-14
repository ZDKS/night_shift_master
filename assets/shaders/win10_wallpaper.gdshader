shader_type canvas_item;

// 仿 Windows 10 经典深海蓝光束桌面壁纸 (Hero Blue)
void fragment() {
	vec2 uv = UV;

	// 深蓝渐变基底
	vec3 top_col = vec3(0.035, 0.145, 0.285);
	vec3 bot_col = vec3(0.015, 0.065, 0.155);
	vec3 col = mix(top_col, bot_col, smoothstep(0.0, 1.0, uv.y));

	// 经典斜向柔和光束（右侧聚焦）
	vec2 center = vec2(0.68, 0.46);
	vec2 d = uv - center;
	float glow = exp(-dot(d * vec2(1.4, 2.2), d * vec2(1.4, 2.2)) * 3.8);
	col += vec3(0.08, 0.36, 0.62) * glow * 0.85;

	// 两条柔和斜向蓝青玻璃折射光带
	float beam1 = exp(-pow((uv.y - (0.72 - uv.x * 0.48)) * 7.5, 2.0));
	float beam2 = exp(-pow((uv.y - (0.34 + uv.x * 0.26)) * 9.0, 2.0));
	col += vec3(0.10, 0.46, 0.78) * beam1 * 0.28 * smoothstep(0.15, 0.85, uv.x);
	col += vec3(0.14, 0.56, 0.86) * beam2 * 0.22 * smoothstep(0.25, 0.95, uv.x);

	// 极淡的 Windows 风格透视窗格光影（右中）
	vec2 p = uv - vec2(0.66, 0.48);
	float box_mask = smoothstep(0.22, 0.0, abs(p.x)) * smoothstep(0.24, 0.0, abs(p.y));
	float cross_gap = smoothstep(0.004, 0.012, abs(p.x)) * smoothstep(0.005, 0.014, abs(p.y));
	col += vec3(0.20, 0.66, 0.96) * box_mask * cross_gap * 0.24;

	COLOR = vec4(col, 1.0);
}

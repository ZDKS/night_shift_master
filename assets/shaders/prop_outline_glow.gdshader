shader_type canvas_item;

// 针对透明 PNG 物件贴图的真实轮廓边缘高亮着色器（绝非矩形方框！）
uniform float glow_strength : hint_range(0.0, 1.0) = 0.0;
uniform vec4 glow_color : source_color = vec4(0.45, 0.94, 0.90, 1.0);
uniform float outline_width : hint_range(1.0, 10.0) = 3.5;

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	if (glow_strength <= 0.001) {
		COLOR = base;
	} else {
		vec2 px = TEXTURE_PIXEL_SIZE * outline_width;
		float a_max = 0.0;
		a_max = max(a_max, texture(TEXTURE, UV + vec2(px.x, 0.0)).a);
		a_max = max(a_max, texture(TEXTURE, UV + vec2(-px.x, 0.0)).a);
		a_max = max(a_max, texture(TEXTURE, UV + vec2(0.0, px.y)).a);
		a_max = max(a_max, texture(TEXTURE, UV + vec2(0.0, -px.y)).a);
		a_max = max(a_max, texture(TEXTURE, UV + vec2(px.x, px.y)).a);
		a_max = max(a_max, texture(TEXTURE, UV + vec2(-px.x, px.y)).a);
		a_max = max(a_max, texture(TEXTURE, UV + vec2(px.x, -px.y)).a);
		a_max = max(a_max, texture(TEXTURE, UV + vec2(-px.x, -px.y)).a);

		// 外部轮廓发光 + 内部轻微提亮
		float edge = clamp(a_max - base.a, 0.0, 1.0);
		vec3 lit = base.rgb + vec3(0.08) * glow_strength * base.a;
		vec3 final_rgb = mix(lit, glow_color.rgb, edge * glow_strength);
		float final_a = max(base.a, edge * glow_color.a * glow_strength);
		COLOR = vec4(final_rgb, final_a);
	}
}

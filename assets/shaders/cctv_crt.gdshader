shader_type canvas_item;

uniform float scanline_intensity : hint_range(0.0, 1.0) = 0.22;
uniform float scanline_count : hint_range(60.0, 600.0) = 240.0;
uniform float noise_intensity : hint_range(0.0, 0.5) = 0.07;
uniform float interference_strength : hint_range(0.0, 1.0) = 0.08;
uniform float vignette_strength : hint_range(0.0, 1.5) = 0.45;
uniform vec4 tint_color : source_color = vec4(0.84, 0.96, 0.93, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

void fragment() {
	vec2 uv = UV;

	// 60Hz horizontal interference band jitter
	float band = sin(uv.y * 28.0 + TIME * 18.0) * sin(uv.y * 7.0 - TIME * 5.0);
	float glitch_mask = step(0.86 - interference_strength * 0.35, fract(sin(floor(TIME * 12.0) * 19.19) * 43758.5));
	float jitter = (hash(vec2(floor(uv.y * 80.0), floor(TIME * 30.0))) - 0.5) * 0.025 * interference_strength * (0.4 + glitch_mask);
	uv.x = clamp(uv.x + jitter + band * 0.002 * interference_strength, 0.0, 1.0);

	// Subtle chromatic aberration on high interference
	float ca = 0.0025 * interference_strength;
	float r = texture(TEXTURE, clamp(uv + vec2(ca, 0.0), 0.0, 1.0)).r;
	float g = texture(TEXTURE, uv).g;
	float b = texture(TEXTURE, clamp(uv - vec2(ca, 0.0), 0.0, 1.0)).b;
	vec3 col = vec3(r, g, b) * tint_color.rgb;

	// Scanlines
	float scan = sin(uv.y * scanline_count * 3.14159265) * 0.5 + 0.5;
	col *= 1.0 - scanline_intensity * (1.0 - scan);

	// Static grain + 60Hz snow bar
	float n = hash(uv * vec2(640.0, 360.0) + vec2(TIME * 113.0, TIME * 47.0));
	col += (n - 0.5) * (noise_intensity + interference_strength * 0.14);

	float snow_bar = smoothstep(0.92, 1.0, sin(uv.y * 10.0 - TIME * 4.5) * 0.5 + 0.5);
	col += vec3(0.75, 0.92, 0.88) * snow_bar * interference_strength * 0.18 * n;

	// Vignette
	vec2 centered = uv * 2.0 - 1.0;
	float vig = 1.0 - dot(centered, centered) * vignette_strength * 0.42;
	col *= clamp(vig, 0.25, 1.0);

	COLOR = vec4(col, 1.0);
}

shader_type canvas_item;

// 将实时电脑界面 (ViewportTexture / Texture2D) 透视映射到稍稍斜侧的显示器屏幕四边形区域
// 四角 UV 坐标可在脚本/检视器中精确对齐显示器贴图的屏幕四角
uniform vec2 tl = vec2(0.11, 0.08);
uniform vec2 tr = vec2(0.89, 0.14);
uniform vec2 br = vec2(0.88, 0.72);
uniform vec2 bl = vec2(0.10, 0.75);
uniform float glass_glare : hint_range(0.0, 0.5) = 0.10;
uniform float hover_boost : hint_range(0.0, 0.4) = 0.0;

// 2D 叉积
float cross2d(vec2 a, vec2 b) {
	return a.x * b.y - a.y * b.x;
}

// 逆双线性插值：将屏幕上的像素位置 p 映射回标准 [0,1]^2 纹理 UV
vec2 inv_bilinear(vec2 p, vec2 a, vec2 b, vec2 c, vec2 d) {
	vec2 e = b - a;
	vec2 f = d - a;
	vec2 g = a - b + c - d;
	vec2 h = p - a;

	float k2 = cross2d(g, f);
	float k1 = cross2d(e, f) + cross2d(h, g);
	float k0 = cross2d(h, e);

	float v = 0.0;
	if (abs(k2) < 0.0001) {
		v = -k0 / k1;
	} else {
		float w = k1 * k1 - 4.0 * k0 * k2;
		if (w < 0.0) {
			return vec2(-1.0);
		}
		w = sqrt(w);
		float v1 = (-k1 - w) / (2.0 * k2);
		float v2 = (-k1 + w) / (2.0 * k2);
		v = (v1 >= 0.0 && v1 <= 1.0) ? v1 : v2;
	}
	vec2 denom = e + g * v;
	float u = (abs(denom.x) > abs(denom.y)) ? (h.x - f.x * v) / denom.x : (h.y - f.y * v) / denom.y;
	return vec2(u, v);
}

void fragment() {
	vec2 uv = inv_bilinear(UV, tl, tr, br, bl);
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		COLOR = vec4(0.0);
	} else {
		vec4 scr = texture(TEXTURE, uv);
		// 极细微显示器扫描线 + 玻璃斜向微反光
		float scan = 0.96 + 0.04 * sin(uv.y * 220.0 * 3.14159);
		float glare = smoothstep(0.65, 1.0, 1.0 - abs(uv.x - uv.y * 0.7 - 0.18)) * glass_glare;
		vec3 col = scr.rgb * scan + vec3(0.75, 0.90, 1.0) * (glare + hover_boost * 0.18);
		COLOR = vec4(col, 1.0);
	}
}

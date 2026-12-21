shader_type spatial;
// 魔法陣・拘束リング・衝撃波に使う光の輪（板 1 枚に極座標で描く）。文字のような刻みは架空の模様。見た目だけ。
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 color = vec3(1.0, 0.76, 0.28);
uniform float amount = 1.0;
uniform float radius = 0.86;    // 輪の中心の半径（板の半分を 1 とする）
uniform float width = 0.10;     // 帯の幅
uniform float glyphs = 1.0;     // 刻みの量（0 で線だけ。衝撃波用）
uniform float glyph_count = 36.0;
uniform float inner = 0.0;      // 内側の図形（星と細い輪。空の魔法陣用）
uniform float spin = 0.0;       // 模様の回転（ラジアン）

float hash(float n) {
	return fract(sin(n * 91.345) * 47453.5453);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) + spin;
	float half_w = width * 0.5;
	float band = smoothstep(half_w, half_w - 0.01, abs(r - radius));
	// 帯の両縁の線
	float edge = smoothstep(0.012, 0.0, abs(abs(r - radius) - half_w));
	float g = 0.0;
	if (glyphs > 0.01) {
		// 帯の中に、区画ごとに違う刻みを置く
		float t = a / 6.28318 * glyph_count;
		float id = floor(t);
		vec2 c = vec2(fract(t) - 0.5, (r - radius) / half_w);
		float kind = hash(id);
		float bar_v = smoothstep(0.08, 0.04, abs(c.x)) * smoothstep(0.75, 0.6, abs(c.y));
		float bar_h = smoothstep(0.12, 0.06, abs(c.y - (hash(id + 3.0) - 0.5))) * smoothstep(0.38, 0.3, abs(c.x));
		float dot_m = smoothstep(0.16, 0.08, length(c * vec2(1.0, 0.5)));
		float box = smoothstep(0.3, 0.26, max(abs(c.x), abs(c.y) * 0.5)) - smoothstep(0.2, 0.16, max(abs(c.x), abs(c.y) * 0.5));
		g = kind < 0.3 ? max(bar_v, bar_h) : (kind < 0.55 ? bar_h + dot_m * 0.0 : (kind < 0.8 ? box : dot_m));
		g *= band * glyphs;
	}
	float fig = 0.0;
	if (inner > 0.01) {
		// 内側の細い輪と、線でつないだ星形
		fig += smoothstep(0.008, 0.0, abs(r - radius * 0.72));
		fig += smoothstep(0.006, 0.0, abs(r - radius * 0.40));
		float k = 3.14159 / 3.0;
		float sa = mod(a - spin * 1.7, 2.0 * k) - k;
		float star = abs(r * cos(sa) - radius * 0.72 * cos(k));
		fig += smoothstep(0.008, 0.0, star) * step(r, radius * 0.72);
		float sb = mod(a - spin * 1.7 + k, 2.0 * k) - k;
		float star2 = abs(r * cos(sb) - radius * 0.72 * cos(k));
		fig += smoothstep(0.008, 0.0, star2) * step(r, radius * 0.72);
		fig *= inner;
	}
	float glow = edge * 0.9 + band * 0.10 + g * 0.85 + fig * 0.7;
	// 帯の外へ少しにじむ光
	glow += smoothstep(half_w + 0.10, half_w, abs(r - radius)) * 0.08;
	vec3 col = color * glow * amount;
	ALBEDO = pow(max(col, vec3(0.0)), vec3(2.2));
}

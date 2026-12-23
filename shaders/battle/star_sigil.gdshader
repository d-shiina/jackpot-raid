shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_add, depth_draw_never, fog_disabled;
// メテオの魔法陣。外周 → 星図 → 中心の順に描き上がる。progress 0〜1 で描き始めから消えるまで。
uniform vec3 tint = vec3(0.35, 0.62, 1.0);
uniform vec3 gold = vec3(1.0, 0.78, 0.36);
uniform float progress = 0.0;
uniform float power = 1.0;
uniform float draw_time = 0.45;   // 描き上がるまでの割合

float band(float x, float at, float w) { return smoothstep(w, 0.0, abs(x - at)); }
vec2 rot(vec2 p, float a) { return vec2(p.x * cos(a) - p.y * sin(a), p.x * sin(a) + p.y * cos(a)); }
float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }

// k 本おきに頂点を結ぶ正 n 角形の線
float poly(vec2 p, float n, float at, float w) {
	float a = atan(p.x, p.y);
	float s = TAU / n;
	return band(cos(floor(0.5 + a / s) * s - a) * length(p), at, w);
}

// 帯の中に並ぶ刻み文字（格子を 1 つおきに塗る）
float runes(float r, float a, float inner, float outer, float n) {
	if (r < inner || r > outer) return 0.0;
	float id = floor(a / TAU * n);
	vec2 c = vec2(fract(a / TAU * n), (r - inner) / (outer - inner));
	vec2 g = floor(c * vec2(4.0, 5.0));
	float on = step(0.45, hash(id * 13.0 + g.x + g.y * 4.0)) * step(0.5, g.x) * step(0.5, g.y);
	return on * step(g.x, 2.5) * step(g.y, 3.5);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.y, p.x) + PI;
	float open = clamp(progress / draw_time, 0.0, 1.0);
	float t = TIME;
	// 外周: 二重の輪と刻み文字
	float sweep = step(fract(a / TAU + 0.25), smoothstep(0.0, 0.55, open));
	float outer = (band(r, 0.95, 0.012) + band(r, 0.80, 0.009)) * sweep;
	outer += runes(r, mod(a + t * 0.25, TAU), 0.825, 0.925, 26.0) * 0.8 * sweep;
	// 星図: 逆に回る六角と、その頂点の星
	float mid_on = smoothstep(0.35, 0.75, open);
	vec2 q = rot(p, -t * 0.45);
	float mid = (poly(q, 3.0, 0.39, 0.010) + poly(-q, 3.0, 0.39, 0.010)) * step(r, 0.79);
	vec2 h = rot(p, t * 0.3);
	mid += poly(h, 8.0, 0.60, 0.007) * step(r, 0.79) * 0.7;
	float s8 = TAU / 8.0;
	float k = floor(0.5 + atan(h.x, h.y) / s8) * s8;
	float star = length(h - vec2(sin(k), cos(k)) * 0.65);
	mid += exp(-star * star * 900.0) * 2.0 + band(star, 0.055, 0.008);
	// 中心: 三日月と、脈打つ光
	float in_on = smoothstep(0.65, 1.0, open);
	float moon = smoothstep(0.012, 0.0, length(p) - 0.21) * smoothstep(0.0, 0.012, length(p - rot(vec2(0.085, 0.0), t * 0.3)) - 0.17);
	float core = band(r, 0.27, 0.010) + moon * 0.8 + exp(-r * r * 26.0) * (0.35 + 0.15 * sin(t * 9.0));
	float fade = 1.0 - smoothstep(0.86, 1.0, progress);
	vec3 col = tint * (outer + mid * mid_on) + gold * (core * in_on + (outer * 0.35 + mid * 0.25) * mid_on);
	col += tint * exp(-r * r * 3.2) * 0.12 * open;
	ALBEDO = pow(max(col * power * fade, vec3(0.0)), vec3(2.2));
}

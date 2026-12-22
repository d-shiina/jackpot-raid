shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_add, depth_draw_never, fog_disabled;
// 変異した敵の足元の印。ゆっくり回る輪と、変異ごとに形の違う刻み（kind = 一覧の番号）。
uniform vec3 tint = vec3(1.0, 0.3, 0.2);
uniform float kind = 0.0;
uniform float spin = 0.3;
uniform float power = 1.0;

float band(float x, float at, float w) { return smoothstep(w, 0.0, abs(x - at)); }

// n 角形の縁までの距離
float poly(vec2 p, float n) {
	float a = atan(p.y, p.x);
	float s = TAU / n;
	return cos(floor(0.5 + a / s) * s - a) * length(p);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float t = TIME * spin;
	vec2 q = mat2(vec2(cos(t), sin(t)), vec2(-sin(t), cos(t))) * p;
	float ang = atan(q.y, q.x);
	float n = 3.0 + mod(kind, 6.0);
	float a = band(r, 0.94, 0.022) + band(r, 0.72, 0.012) * 0.7;
	a += band(poly(q, n), 0.70 * cos(PI / n), 0.014) * step(r, 0.72) * 0.9;
	a += step(0.77, r) * step(r, 0.89) * smoothstep(0.35, 0.6, sin(ang * n * 4.0 + kind)) * 0.55;
	float beat = 0.72 + 0.28 * sin(TIME * (2.0 + mod(kind, 3.0)));
	a *= beat * power;
	a += exp(-pow((r - 0.62) * 3.2, 2.0)) * 0.30 * power * step(r, 1.0);
	a *= 1.0 - smoothstep(0.96, 1.0, r);
	ALBEDO = pow(max(tint * a * 1.35, vec3(0.0)), vec3(2.2));
}

shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix, depth_draw_never, fog_disabled;
// 六角の障壁。外枠・内枠・六角の網目・当たった所から広がる波紋・亀裂。
uniform vec3 tint : source_color = vec3(0.42, 0.80, 1.0);
uniform float power = 1.0;
uniform float wave = 0.0;
uniform float crack = 0.0;
uniform float seed = 0.0;

float hex(vec2 p) {
	p = abs(p);
	return max(p.x, p.x * 0.5 + p.y * 0.8660254);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float grid(vec2 p) {
	vec2 r = vec2(1.0, 1.7320508);
	vec2 a = mod(p, r) - r * 0.5;
	vec2 b = mod(p - r * 0.5, r) - r * 0.5;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	return smoothstep(0.42, 0.49, hex(g));
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float d = hex(p) / 0.92;
	float inside = 1.0 - smoothstep(0.985, 1.0, d);
	float rim = smoothstep(0.925, 0.945, d) * inside;
	float inner = smoothstep(0.80, 0.81, d) * (1.0 - smoothstep(0.825, 0.835, d));
	float net = grid(p * 5.0) * (0.22 + 0.5 * d);
	float ring = exp(-pow((length(p) - wave * 1.1) * 9.0, 2.0)) * (1.0 - wave);
	// 中心から走る亀裂
	float ang = atan(p.y, p.x) / TAU + 0.5;
	float len = length(p);
	float n = 9.0;
	float cell = floor(ang * n);
	float bend = (hash(vec2(cell, floor(len * 6.0) + seed)) - 0.5) * 0.5;
	float line = abs(fract(ang * n) - 0.5 - bend * min(len * 2.0, 1.0)) * len / n * TAU;
	float cr = crack * (1.0 - smoothstep(0.008, 0.022, line)) * step(len, 0.45 + 0.45 * hash(vec2(cell, seed)));
	float a = clamp(0.10 + net * 0.45 + rim + inner * 0.7 + ring * 0.8 + cr, 0.0, 1.0) * inside * power;
	ALBEDO = mix(tint, vec3(1.0), clamp(rim * 0.5 + cr + ring * 0.6, 0.0, 1.0)) * 1.25;
	ALPHA = a;
}

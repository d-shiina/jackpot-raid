shader_type spatial;
// RUSH 中のボタンの水晶・レバーの玉を黄金に変える膜（部品の material_overlay）。中でエネルギーが揺れる。見た目だけ。
render_mode blend_mix, unshaded, cull_back, depth_draw_never, shadows_disabled;

uniform float amount = 0.0;
uniform float energy = 1.0;     // 内部の光の強さ（押した瞬間などに上げる）
uniform float clear = 0.0;      // 1 なら、中の文字（J / K / L）が読めるように上の面を透かし、縁だけを黄金にする
varying vec3 lp;
varying vec3 np;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	lp = VERTEX;
	np = NORMAL;
}

void fragment() {
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fres = pow(1.0 - ndv, 2.0);
	float n = noise(lp * 22.0 + vec3(0.0, TIME * 0.8, TIME * 0.5));
	float core = pow(ndv, 3.0) * (0.5 + 0.5 * n) * energy;
	vec3 deep = vec3(0.93, 0.50, 0.08);
	vec3 bright = vec3(1.0, 0.90, 0.45);
	vec3 col = mix(deep, bright, clamp(core + fres * 0.6, 0.0, 1.0));
	col += vec3(1.0, 0.95, 0.8) * core * 0.35;
	ALBEDO = pow(col, vec3(2.2));
	float top = smoothstep(0.55, 0.95, normalize(np).y) * clear;
	ALPHA = amount * mix(0.86, 0.10, top);
}

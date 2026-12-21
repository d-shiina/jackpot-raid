shader_type spatial;
// 黄金の雷（縦長の板に折れ線を描く）。見た目だけ。
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float amount = 0.0;
uniform float seed = 0.0;

float hash(float n) {
	return fract(sin(n * 91.345 + seed * 13.7) * 47453.5453);
}

float wobble(float y) {
	float i = floor(y);
	float f = fract(y);
	return mix(hash(i), hash(i + 1.0), f) - 0.5;
}

void fragment() {
	float x = UV.x - 0.5 - wobble(UV.y * 9.0) * 0.5 - wobble(UV.y * 31.0) * 0.12;
	float core = smoothstep(0.035, 0.0, abs(x));
	float glow = smoothstep(0.30, 0.0, abs(x)) * 0.25;
	vec3 col = (vec3(1.0, 0.97, 0.85) * core + vec3(1.0, 0.75, 0.25) * glow) * amount;
	ALBEDO = pow(col, vec3(2.2));
}

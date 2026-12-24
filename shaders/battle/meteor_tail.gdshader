shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// 隕石の尾（円錐）。UV.y = 尾の先 0 → 岩 1
uniform vec3 hot = vec3(1.0, 0.45, 0.12);
uniform vec3 cold = vec3(0.36, 0.50, 1.0);
uniform float power = 1.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p, float wrap) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float x1 = mod(i.x + 1.0, wrap);
	i.x = mod(i.x, wrap);
	return mix(mix(hash(i), hash(vec2(x1, i.y)), f.x), mix(hash(i + vec2(0, 1)), hash(vec2(x1, i.y + 1.0)), f.x), f.y);
}

void fragment() {
	float h = 1.0 - UV.y;
	float n = vnoise(vec2(UV.x * 8.0, h * 3.0 - TIME * 7.0), 8.0) * 0.6 + vnoise(vec2(UV.x * 20.0, h * 7.0 - TIME * 12.0), 20.0) * 0.4;
	float a = smoothstep(h * 0.95, h * 0.95 + 0.30, n + 0.22) * smoothstep(1.0, 0.72, h);
	float side = smoothstep(0.0, 0.6, abs(dot(normalize(NORMAL), VIEW)));
	vec3 col = mix(hot, cold, smoothstep(0.25, 0.9, h)) + vec3(1.0, 0.85, 0.5) * smoothstep(0.7, 1.0, n) * (1.0 - h) * 0.8;
	ALBEDO = pow(max(col * a * side * power, vec3(0.0)), vec3(2.2));
}

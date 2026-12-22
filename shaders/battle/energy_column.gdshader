shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// 立ちのぼる気・炎の柱（円筒）。UV.y = 上 0 → 下 1
uniform vec3 tint = vec3(0.4, 1.0, 0.85);
uniform float progress = 0.0;
uniform float power = 1.0;
uniform float seed = 0.0;
uniform float speed = 2.4;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed) * 43758.5453); }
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
	float n = vnoise(vec2(UV.x * 9.0, h * 2.6 - TIME * speed), 9.0) * 0.62 + vnoise(vec2(UV.x * 22.0, h * 6.0 - TIME * speed * 1.9), 22.0) * 0.38;
	float top = smoothstep(0.0, 0.18, progress) * 1.05;
	float body = smoothstep(top, top - 0.55, h + (n - 0.5) * 0.5);
	float cut = smoothstep(h * 0.75, h * 0.75 + 0.28, n);
	float side = abs(dot(normalize(NORMAL), VIEW));
	float rim = smoothstep(0.0, 0.45, side) * (0.55 + 0.45 * (1.0 - side));   // 円筒の縁は溶かす
	float fade = 1.0 - smoothstep(0.55, 1.0, progress);
	float a = body * cut * rim * fade;
	vec3 col = mix(tint, vec3(1.0), smoothstep(0.62, 0.95, n) * (1.0 - h) * 0.7) * a * 1.25;
	ALBEDO = pow(max(col * power, vec3(0.0)), vec3(2.2));
}

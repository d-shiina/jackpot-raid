shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// 斬撃の弧（立体の帯）。UV.x = 振り始め 0 → 振り終わり 1、UV.y = 内側 0 → 外側（刃先）1。progress で刃が走り、尾がちぎれて消える。
uniform vec3 tint = vec3(0.4, 1.0, 0.85);
uniform float progress = 0.0;
uniform float power = 1.0;
uniform float seed = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float x = UV.x;
	float y = UV.y;
	float head = min(progress * 3.4, 1.06);          // 刃は最初の 3 割で走り切る
	float late = smoothstep(0.22, 1.0, progress);
	float behind = head - x;
	float body = smoothstep(0.0, 0.012, behind) * smoothstep(0.0, 0.10, x) * smoothstep(1.0, 0.93, x);
	// 太さ: 真ん中が太く、両端は針のように細い。消えるときは外側の縁だけが残る
	float w = pow(max(sin(x * 3.14159), 0.0), 0.65) * mix(1.0, 0.22, late);
	float inner = 1.0 - w;
	float shape = smoothstep(inner, inner + 0.34 * w + 0.02, y);
	// 走る筋とちぎれ
	float streak = vnoise(vec2(x * 5.0 - progress * 4.0, y * 34.0));
	float tear = vnoise(vec2(x * 16.0 - progress * 7.0, y * 7.0));
	shape *= mix(1.0, smoothstep(late * 1.15 - 0.25, late * 1.15 + 0.10, tear), step(0.001, late));
	float edge = smoothstep(0.80, 0.97, y) * smoothstep(1.0, 0.985, y);
	float hot = exp(-behind * 9.0) * step(0.0, behind);
	float a = body * shape;
	vec3 col = tint * (0.14 + 0.66 * streak) * (0.25 + 0.65 * y);
	col += mix(tint, vec3(1.0), 0.45) * edge * (1.0 - 0.7 * late) * 1.0;
	col += mix(tint, vec3(1.0), 0.55) * hot * 0.55 * y * y;
	ALBEDO = pow(max(col * a * power * (1.0 - smoothstep(0.6, 1.0, progress)), vec3(0.0)), vec3(2.2));
}

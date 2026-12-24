shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled;
// 魔法陣（仮）。同心円と目盛り、独自の文字に見立てた記号の列を手続き的に描く。
// 本番は assets/art/textures/magic_circle.png に差し替える想定。

uniform vec3 color : source_color = vec3(0.25, 1.0, 0.85);
uniform float energy = 0.25;
uniform float spin = 0.0;

float ring(float r, float at, float w) {
	return smoothstep(w, 0.0, abs(r - at));
}

float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) + spin;
	float v = 0.0;
	v += ring(r, 0.96, 0.012) + ring(r, 0.90, 0.006) + ring(r, 0.70, 0.008) + ring(r, 0.42, 0.006) + ring(r, 0.20, 0.006);
	// 目盛り
	float ticks = smoothstep(0.42, 0.5, abs(fract(a / 6.2831853 * 72.0) - 0.5));
	v += ticks * step(0.90, r) * step(r, 0.96) * 0.6;
	// 文字の帯: 区画ごとに違う縦横の線の組み合わせ
	float seg = floor((a - spin * 2.0) / 6.2831853 * 24.0);
	float fa = fract((a - spin * 2.0) / 6.2831853 * 24.0);
	float fr = (r - 0.74) / 0.13;
	if (fr > 0.0 && fr < 1.0) {
		float g = 0.0;
		g += step(hash(seg), 0.6) * smoothstep(0.06, 0.0, abs(fa - 0.5));
		g += step(hash(seg + 9.0), 0.5) * smoothstep(0.10, 0.0, abs(fr - 0.3)) * step(0.25, fa) * step(fa, 0.75);
		g += step(hash(seg + 17.0), 0.5) * smoothstep(0.10, 0.0, abs(fr - 0.75)) * step(0.3, fa) * step(fa, 0.7);
		g += step(hash(seg + 31.0), 0.35) * smoothstep(0.05, 0.0, abs(fa - 0.28)) * step(0.4, fr);
		v += g * 0.8;
	}
	// 内側の星形
	float star = abs(cos(a * 3.0 + spin)) * 0.22 + 0.20;
	v += ring(r, star, 0.006) * step(r, 0.44);
	v *= step(r, 1.0);
	ALBEDO = color * v * energy;
}

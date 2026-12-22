shader_type spatial;
// PERFECT 魔法陣の幾何学模様: 大小 2 つの六芒星、頂点を結ぶ六角形、重ねた正方形、同心円、頂点の光。見た目だけ。
render_mode blend_premul_alpha, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://shaders/sigil/sigil_common.gdshaderinc"

uniform float radius = 0.92;     // 大きい六芒星の頂点の半径
uniform float detail = 1.0;      // 内側の細かい模様の量
uniform float inner_turn = 0.0;  // 内側の六芒星だけの回転（ラジアン）
uniform float squeeze = 0.0;     // 中央へ圧縮される度合い（光の波が内へ走る）

varying vec2 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xy - origin.xy;
}

mat2 rot(float a) { return mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))); }

// 正 n 角形を skip 個おきに結んだ星。x: 線までの距離、y: 線に沿った位置 0〜1、z: 頂点までの距離
vec3 star(vec2 p, float n, float skip, float rad) {
	float s = TAU_ / n;
	float best = 9.0;
	float at = 0.0;
	float a0 = atan(p.x, p.y);
	float k0 = floor(a0 / s);
	// 線は中心角 skip*s の弦。近い弦だけ調べる
	for (int i = -1; i <= 2; i++) {
		float k = k0 + float(i) - floor(skip * 0.5);
		vec2 a = vec2(sin(k * s), cos(k * s)) * rad;
		vec2 b = vec2(sin((k + skip) * s), cos((k + skip) * s)) * rad;
		vec2 ba = b - a;
		float h = clamp(dot(p - a, ba) / dot(ba, ba), 0.0, 1.0);
		float d = length(p - a - ba * h);
		if (d < best) { best = d; at = h; }
	}
	float kn = floor(a0 / s + 0.5);
	return vec3(best, at, length(p - vec2(sin(kn * s), cos(kn * s)) * rad));
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float fw = length(vec2(dFdx(p.x), dFdy(p.x))) + 1e-5;
	vec2 bits = shatter(p, 6.0);
	float r = length(p);
	if (r > radius + 0.07 || bits.x < 0.002) discard;
	float g = 0.0;
	float c = 0.0;
	float hot = 0.0;
	float glow = 0.0;
	// 線は両端の頂点から伸びて、真ん中でつながる
	float grow = draw * 0.56;
	float d1 = clamp(draw * 2.0, 0.0, 1.0);

	vec3 s = star(p, 6.0, 2.0, radius);
	float on = step(min(s.y, 1.0 - s.y), grow);
	c += line(s.x, 0.0050, fw) * on;
	glow += halo(s.x, 0.022) * on;
	hot += line(s.x, 0.0050, fw) * on * pow(fract(s.y * 1.0 - clock * 0.9), 9.0) * flow * 1.8;
	hot += (halo(s.z, 0.012) * 1.6 + line(s.z, 0.010, fw)) * d1;
	vec3 hx = star(p, 6.0, 1.0, radius);
	g += line(hx.x, 0.0026, fw) * step(min(hx.y, 1.0 - hx.y), grow);

	vec2 pi = rot(inner_turn) * p;
	float r2 = radius * 0.735;
	vec3 s2 = star(pi, 6.0, 2.0, r2);
	float on2 = step(min(s2.y, 1.0 - s2.y), draw * 0.75 - 0.18);
	c += line(s2.x, 0.0036, fw) * on2 * 0.9;
	glow += halo(s2.x, 0.016) * on2 * 0.7;
	hot += halo(s2.z, 0.010) * 1.3 * smoothstep(0.25, 0.6, draw);
	vec3 h2_ = star(pi, 6.0, 1.0, r2);
	g += line(h2_.x, 0.0020, fw) * on2 * 0.8;
	c += line(abs(r - r2), 0.0022, fw) * step(fract(atan(p.x, p.y) / TAU_), draw * 1.2);

	if (detail > 0.01) {
		// 12 の星（時計の 12 時を結ぶ）と、重ねた正方形、中央の輪
		vec3 s3 = star(rot(-inner_turn * 1.6) * p, 12.0, 5.0, radius * 0.56);
		float on3 = smoothstep(0.55, 0.9, draw) * detail;
		c += line(s3.x, 0.0020, fw) * on3 * 0.65;
		hot += halo(s3.z, 0.007) * on3 * 0.7;
		vec3 q1 = star(rot(inner_turn * 0.7) * p, 8.0, 2.0, radius * 0.34);
		g += line(q1.x, 0.0026, fw) * on3;
		g += (line(abs(r - radius * 0.56), 0.0018, fw) + line(abs(r - radius * 0.36), 0.0030, fw)) * on3;
		float tk = abs(fract(atan(p.x, p.y) / TAU_ * 72.0) - 0.5) / 72.0 * TAU_ * r;
		g += line(tk, 0.0014, fw) * step(radius * 0.52, r) * step(r, radius * 0.56) * on3;
		// 中央の術式: 三角を 2 つ重ねた小さな印
		vec3 q2 = star(rot(-inner_turn * 2.2) * p, 6.0, 2.0, radius * 0.15);
		c += line(q2.x, 0.0024, fw) * on3;
		g += line(abs(r - radius * 0.15), 0.0022, fw) * on3;
		c += line(abs(r - radius * 0.18), 0.0016, fw) * on3 * 0.8;
	}
	// 圧縮: 光の輪が外から中央へ吸い込まれ続ける
	if (squeeze > 0.001) {
		float wave = fract(clock * 0.8 + r / radius);
		float pull = pow(wave, 7.0) * squeeze;
		hot += (c + g) * pull * 1.6;
		glow += pull * 0.30 * smoothstep(radius, radius * 0.6, r);
	}
	vec3 col = teal * (c + glow * 0.20) + gold * g + mix(teal, vec3(1.0), 0.75) * hot;
	col += teal * bits.y * 1.4;
	float seen = bits.x * keep_clear(wp);
	ALBEDO = to_linear(col * energy * seen);
	float disc = smoothstep(radius, radius - 0.02, hx.x < 9.0 ? r : r) * draw;
	float cover = max(disc * backing * 0.55, clamp(c + g, 0.0, 1.0) * 0.8 * step(0.001, backing));
	ALPHA = clamp(cover * seen * min(energy, 1.0), 0.0, 1.0);
}

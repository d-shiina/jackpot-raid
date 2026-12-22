shader_type spatial;
// リール窓の縁に集まる魔力（第 2 停止のあと「あと 1 回」を伝える）。窓の中と停止ボタンには光を置かない。見た目だけ。
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled;
#include "res://shaders/sigil/sigil_common.gdshaderinc"

uniform float charge : hint_range(0.0, 1.0) = 0.0;

varying vec2 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xy - origin.xy;
}

void fragment() {
	vec2 p = wp - window.xy;
	float d = rect_sd(p, window.zw, 0.03);
	if (d < 0.0 || d > 0.42 || energy < 0.003) discard;
	float fw = length(vec2(dFdx(p.x), dFdy(p.x))) + 1e-5;
	float a = atan(p.x, p.y) / TAU_;
	// 縁の線。魔力が左右から回り込む
	float edge = line(abs(d - 0.018), 0.0045, fw) + 0.5 * line(abs(d - 0.034), 0.0016, fw);
	float run = pow(fract(a * 2.0 - clock * 0.7), 6.0) + pow(fract(-a * 2.0 - clock * 0.7), 6.0);
	// 外から縁へ縮んでいく輪（充填が進むほど速く、縁に近づく）
	float x = d / 0.40;
	float rush = pow(fract(x + clock * (0.9 + 1.4 * charge)), 8.0) * (1.0 - x) * (1.0 - x);
	float glow = exp(-d * mix(16.0, 9.0, charge)) * (0.22 + 0.55 * charge);
	vec3 col = gold * edge * (0.7 + 0.6 * charge) + mix(teal, vec3(1.0), 0.5) * edge * run * 1.3;
	col += teal * (glow + rush * (0.25 + 0.45 * charge));
	ALBEDO = to_linear(col * energy * keep_clear(wp) * (1.0 - smoothstep(0.32, 0.42, d)));
}

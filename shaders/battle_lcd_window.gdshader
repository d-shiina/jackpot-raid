shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// リールの手前にある液晶の面。背景と同じ映像を画面の座標で出し、リールの窓だけを抜く。
// 窓のふちは、液晶の黒い縁取りと、ガラスの切り口の屈折で段差を見せる。

#include "res://shaders/battle_lcd.gdshaderinc"

uniform vec4 window;         // 中央の窓の中心と半分の大きさ（板の座標）
uniform float pitch = 0.4955;
uniform float corner = 0.026;
uniform float margin = 0.055;
varying vec2 local;

void vertex() {
	local = VERTEX.xy;
}

float window_sdf(vec2 p) {
	p.x -= clamp(floor(p.x / pitch + 0.5), -1.0, 1.0) * pitch;
	vec2 q = abs(p - window.xy) - window.zw + corner;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - corner;
}

void fragment() {
	float d = window_sdf(local);
	if (d < 0.002 || d > margin) {
		discard;
	}
	vec2 e = vec2(0.001, 0.0);
	vec2 n = normalize(vec2(window_sdf(local + e.xy) - window_sdf(local - e.xy), window_sdf(local + e.yx) - window_sdf(local - e.yx)) + 1e-6);
	float cut = smoothstep(0.034, 0.012, d) * video;
	vec3 c = lcd_color(SCREEN_UV + n * vec2(1.0, -1.0) * cut * 0.012, FRAGCOORD.xy, VIEWPORT_SIZE);
	c *= 1.0 - 0.78 * cut;                                              // 黒い縁取り
	float lip = smoothstep(0.0045, 0.0, abs(d - 0.0215)) * video;       // ガラスの切り口の光
	c += lip * vec3(0.10, 0.34, 0.33) * (0.55 + 0.45 * n.y);
	ALBEDO = c;
}

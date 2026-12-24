shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// リールの手前にある液晶の面。背景と同じ映像を画面の座標で出し、3 本のリールの前を抜く。
// ガラスの縁は 3 本をまとめて 1 周し、リールとリールの間にはガラスと液晶の映像がそのまま続く（仕切りは無い、D-106）。
// 窓のふちは、液晶の黒い縁取りと、ガラスの切り口の屈折で段差を見せる。

#include "res://shaders/battle_lcd.gdshaderinc"

uniform vec4 window;         // 3 本ぶんの窓の中心と半分の大きさ（板の座標）
uniform float pitch;          // 窓の間隔
uniform float half_width;     // 1 本の窓の半分の幅
uniform float corner = 0.012;
uniform float margin = 0.055;
varying vec2 local;

void vertex() {
	local = VERTEX.xy;
}

float window_sdf(vec2 p) {
	vec2 q = abs(p - window.xy) - window.zw + corner;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - corner;
}

void fragment() {
	float d = window_sdf(local);
	if (d > margin) {
		discard;
	}
	if (d < 0.002) {
		// リールの間に残る液晶の帯。両側の切り口だけ暗く落とし、細い光を縦に通す
		float x = abs(local.x - window.x);
		float in_strip = min(x - half_width, pitch - half_width - x);
		if (in_strip < 0.0) {
			discard;
		}
		float side = x < pitch * 0.5 ? -1.0 : 1.0;
		side *= sign(local.x - window.x);
		float edge = smoothstep(0.016, 0.0, in_strip) * video;
		vec3 s = lcd_color(SCREEN_UV + vec2(side * edge * 0.008, 0.0), FRAGCOORD.xy, VIEWPORT_SIZE);
		s *= 0.84 - 0.60 * edge;
		s += smoothstep(0.0022, 0.0, abs(in_strip - 0.006)) * video * vec3(0.10, 0.34, 0.33) * 0.6;
		ALBEDO = s;
	} else {
		vec2 e = vec2(0.001, 0.0);
		vec2 n = normalize(vec2(window_sdf(local + e.xy) - window_sdf(local - e.xy), window_sdf(local + e.yx) - window_sdf(local - e.yx)) + 1e-6);
		float cut = smoothstep(0.034, 0.012, d) * video;
		vec3 c = lcd_color(SCREEN_UV + n * vec2(1.0, -1.0) * cut * 0.012, FRAGCOORD.xy, VIEWPORT_SIZE);
		c *= 1.0 - 0.78 * cut;                                              // 黒い縁取り
		float lip = smoothstep(0.0045, 0.0, abs(d - 0.0215)) * video;       // ガラスの切り口の光
		c += lip * vec3(0.10, 0.34, 0.33) * (0.55 + 0.45 * n.y);
		ALBEDO = c;
	}
}

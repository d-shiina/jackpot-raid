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
		// リールの間に残る液晶の帯。上に 1 枚のガラスの板を重ね、厚みのある縁と斜めの映り込みで見せる。
		// リールの前には掛けない（人間の指示、D-106）
		float x = abs(local.x - window.x);
		float in_strip = min(x - half_width, pitch - half_width - x);
		if (in_strip < 0.0) {
			discard;
		}
		float side = (x < pitch * 0.5 ? -1.0 : 1.0) * sign(local.x - window.x);   // 近いほうの縁の向き
		float from_top = window.y + window.w - local.y;
		float in_end = min(from_top, window.w * 2.0 - from_top);
		float bevel = smoothstep(0.015, 0.004, min(in_strip, in_end)) * video;      // 面取りした縁
		vec3 s = lcd_color(SCREEN_UV + vec2(side * bevel * 0.014, 0.0), FRAGCOORD.xy, VIEWPORT_SIZE);   // 縁では奥の映像が曲がって見える
		s *= 0.84 - 0.42 * bevel;
		s = mix(s, vec3(0.05, 0.16, 0.17), 0.16 * video);                          // ガラスの色
		float across = local.x - window.x - sign(local.x - window.x) * pitch * 0.5;   // 帯の中央からの横の位置
		float down = from_top / (window.w * 2.0);
		float d = from_top - across * 1.1;                                           // 斜めの映り込み
		float shine = glass_band(d, 0.075, 0.190, 0.0025) + 0.7 * glass_band(d, 0.205, 0.225, 0.002) + 0.45 * glass_band(d, 0.455, 0.520, 0.0025);
		s += shine * (1.0 - bevel) * mix(0.17, 0.10, down) * vec3(0.75, 0.97, 1.0) * video;
		float lit = side < 0.0 ? 1.0 : 0.45;                                         // 光は左上から当たる
		s += smoothstep(0.0024, 0.0, abs(in_strip - 0.0035)) * lit * mix(1.0, 0.45, down) * vec3(0.30, 0.62, 0.62) * video;
		s += smoothstep(0.0016, 0.0, abs(in_strip - 0.0145)) * vec3(0.06, 0.16, 0.16) * video;
		s += smoothstep(0.0024, 0.0, abs(from_top - 0.0045)) * vec3(0.30, 0.62, 0.62) * video;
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

shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// リールの手前にある液晶の面。背景と同じ映像を画面の座標で出し、3 本のリールの前を抜く。
// 窓のまわりとリールの間は、1 枚につながった厚いガラス（D-106）。外の縁・リールの間を区切る線や枠は無く、
// 奥の映像が透け、縁では曲がり、斜めの映り込みが全体をまたいで続く。リールの前には掛けない。

#include "res://shaders/battle_lcd.gdshaderinc"

uniform vec4 window;         // 3 本ぶんの窓の中心と半分の大きさ（板の座標）
uniform float pitch;         // 窓の間隔
uniform float half_width;    // 1 本の窓の半分の幅
uniform float glass_rim = 0.026;   // 窓のまわりのガラスの幅
uniform float corner = 0.010;
varying vec2 local;

void vertex() {
	local = VERTEX.xy;
}

float rounded_box(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - half_size + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

// リールの窓の縁からの距離（ガラスの側が正）
float opening(vec2 p) {
	float x = p.x - pitch * clamp(round(p.x / pitch), -1.0, 1.0);
	return rounded_box(vec2(x, p.y), vec2(half_width, window.w), corner);
}

// ガラスの外の縁からの距離（ガラスの側が正）
float rim_edge(vec2 p) {
	return -rounded_box(p, window.zw + glass_rim, corner + glass_rim);
}

float glass_edge(vec2 p) {
	return min(opening(p), rim_edge(p));
}

float edge_line(float d, float at, float width) {
	return smoothstep(width, 0.0, abs(d - at));
}

void fragment() {
	vec2 p = local - window.xy;
	float to_window = opening(p);
	float to_rim = rim_edge(p);
	if (to_window < 0.0) {
		discard;
	}
	if (to_rim < 0.0) {
		// ガラスの外は、ふつうの液晶。縁のきわだけ、ガラスの厚みの影が落ちる
		ALBEDO = lcd_color(SCREEN_UV, FRAGCOORD.xy, VIEWPORT_SIZE) * (1.0 - 0.45 * smoothstep(-0.014, 0.0, to_rim) * video);
	} else {
		vec2 e = vec2(0.001, 0.0);
		vec2 n = vec2(glass_edge(p + e.xy) - glass_edge(p - e.xy), glass_edge(p + e.yx) - glass_edge(p - e.yx));
		n /= max(length(n), 1e-5);                                              // 縁から中へ向かう向き
		float bevel = smoothstep(0.013, 0.003, min(to_window, to_rim)) * video;      // 面取りした縁
		vec3 c = lcd_color(SCREEN_UV + n * vec2(1.0, -1.0) * bevel * 0.012, FRAGCOORD.xy, VIEWPORT_SIZE);
		c *= 1.0 - (0.16 + 0.36 * bevel) * video;
		c = mix(c, vec3(0.05, 0.16, 0.17), 0.16 * video);                       // ガラスの色
		float down = clamp(0.5 - 0.5 * p.y / window.w, 0.0, 1.0);
		// 斜めの映り込み。1 枚のガラスなので、左右の帯と縁を同じ線がまたぐ
		float d = window.w - p.y - p.x * 1.1;
		float shine = glass_band(d, 0.33, 0.45, 0.0025) + 0.7 * glass_band(d, 0.465, 0.485, 0.002)
				+ glass_band(d, -0.17, -0.05, 0.0025) + 0.7 * glass_band(d, -0.035, -0.015, 0.002)
				+ 0.45 * glass_band(d, 0.70, 0.76, 0.0025) + 0.45 * glass_band(d, 0.20, 0.26, 0.0025);
		c += shine * (1.0 - 0.7 * bevel) * mix(0.17, 0.10, down) * vec3(0.75, 0.97, 1.0) * video;
		// 縁の光。光は左上から当たる。外の縁を強く、窓の側は細く控えめに
		float lit = 0.55 + 0.45 * dot(n, normalize(vec2(1.0, -1.0)));
		c += edge_line(to_rim, 0.003, 0.0026) * (0.45 + 0.55 * lit) * vec3(0.24, 0.56, 0.56) * video;
		c += edge_line(to_window, 0.0025, 0.0020) * lit * mix(1.0, 0.5, down) * vec3(0.22, 0.46, 0.46) * video;
		ALBEDO = c;
	}
}

shader_type spatial;
// PERFECT 魔法陣の円環。1 枚の板に、半径 r0〜r1 の帯を極座標で描く。見た目だけ。
// mode 0: 古代文字の帯（菱形と文字、三角の刻み、外に時計の目盛り）
// mode 1: 歯車と時計の目盛り（外縁が歯の形、60 の目盛り、12 の文字盤）
// mode 2: 回路の帯（折れ曲がる 3 本の線と接点、流れる魔力）
render_mode blend_premul_alpha, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://shaders/sigil/sigil_common.gdshaderinc"

uniform int mode = 0;
uniform float r0 = 0.76;
uniform float r1 = 0.92;
uniform float cells = 24.0;
uniform sampler2D glyphs : filter_linear_mipmap, repeat_disable;

varying vec2 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xy - origin.xy;
}

float glyph(vec2 q, float id) {
	if (abs(q.x) > 0.5 || abs(q.y) > 0.5) return 0.0;
	float g = floor(h1(id + 0.5) * 16.0);
	vec2 cell = vec2(mod(g, 8.0), floor(g / 8.0));
	return textureLod(glyphs, (cell + vec2(q.x + 0.5, 0.5 - q.y)) / vec2(8.0, 2.0), 2.0).a;
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float fw = length(vec2(dFdx(p.x), dFdy(p.x))) + 1e-5;
	vec2 bits = shatter(p, 9.0);
	float r = length(p);
	if (r < r0 - 0.10 || r > r1 + 0.10 || bits.x < 0.002) discard;
	float turn = fract(atan(p.x, p.y) / TAU_);        // 真上から時計回りに 0〜1
	float w = r1 - r0;
	float mid = (r0 + r1) * 0.5;
	float v = (r - mid) / (w * 0.5);                    // 帯の中の高さ -1〜1
	float g = 0.0;                                      // 金
	float c = 0.0;                                      // 青緑
	float hot = 0.0;                                    // 白く光る所
	float in_band = step(abs(v), 1.0);

	float t = turn * cells;
	float id = floor(t);
	vec2 q = vec2((fract(t) - 0.5) * TAU_ / cells * mid, r - mid) / w;   // 帯の幅を 1 とした升目
	float qfw = fw / w;
	float on = smoothstep((id + 0.2) / cells, (id + 0.9) / cells, lit);  // この升の文字が点いたか
	float fresh = on * exp(-max(lit - (id + 0.5) / cells, 0.0) * 9.0) * step(lit, 1.19);

	if (mode == 0) {
		g += line(abs(r - r1), 0.0032, fw) + line(abs(r - r0), 0.0050, fw) + 0.8 * line(abs(r - r0 - 0.014), 0.0014, fw);
		c += line(abs(r - r1 + 0.014), 0.0024, fw) + 0.8 * line(abs(r - r0 + 0.015), 0.0016, fw);
		// 時計の目盛り（帯の外側）
		float k = turn * 120.0;
		float major = 1.0 - step(0.5, mod(floor(k + 0.5), 10.0));
		float tick = abs(fract(k + 0.5) - 0.5) / 120.0 * TAU_ * r;
		float len = mix(0.018, 0.046, major);
		g += line(tick, mix(0.0010, 0.0024, major), fw) * step(r1, r) * step(r, r1 + len);
		if (mod(id, 2.0) < 0.5) {
			// 菱形の枠と、その中の古代文字
			float d = (abs(q.x) + abs(q.y)) * 0.7071;
			g += line(abs(d - 0.31), 0.018, qfw) + 0.6 * line(abs(d - 0.262), 0.007, qfw);
			float s = glyph(q / 0.46, id + cells);
			c += s * (0.16 + 0.95 * on);
			hot += s * fresh * 1.6;
		} else {
			// 三角の刻みと、中の短い線
			vec2 a = vec2(abs(q.x), q.y);
			float tri = min(seg(a, vec2(0.0, -0.26), vec2(0.42, 0.24)), seg(q, vec2(-0.20, 0.27), vec2(0.20, 0.27)));
			g += line(tri, 0.013, qfw) * (0.35 + 0.65 * on);
			c += line(seg(q, vec2(-0.13, 0.12), vec2(0.13, 0.12)), 0.012, qfw) * on + line(abs(length(q - vec2(0.0, -0.02)) - 0.05), 0.012, qfw) * on;
		}
		c += in_band * flow * 0.16 * pow(0.5 + 0.5 * sin(turn * TAU_ * 3.0 - clock * 2.4), 6.0);
	} else if (mode == 1) {
		// 外縁の歯: 台形の波
		float teeth = cells * 4.0;
		float x = abs(fract(turn * teeth) - 0.5) * 2.0;
		float rise = smoothstep(0.38, 0.60, x);
		float rim = r1 + 0.030 * rise;
		float slope = 1.0 / (1.0 + 2.5 * rise * (1.0 - rise) * 4.0);
		g += line(abs(r - rim) * slope, 0.0026, fw);
		g += line(abs(r - r0), 0.0024, fw) + 0.7 * line(abs(r - r1 + 0.022), 0.0012, fw);
		in_band = step(r0, r) * step(r, rim);
		// 60 の目盛りと 12 の時刻
		float k = turn * 60.0;
		float hour = 1.0 - step(0.5, mod(floor(k + 0.5), 5.0));
		float tick = abs(fract(k + 0.5) - 0.5) / 60.0 * TAU_ * r;
		c += line(tick, mix(0.0012, 0.0036, hour), fw) * step(r0 + 0.006, r) * step(r, r0 + w * mix(0.20, 0.36, hour));
		float kh = turn * 12.0 + 0.5;
		float hid = mod(floor(kh), 12.0);
		vec2 hq = vec2((fract(kh) - 0.5) * TAU_ / 12.0 * mid, r - mid - w * 0.12) / w;
		float hon = smoothstep((hid + 0.2) / 12.0, (hid + 0.9) / 12.0, lit);
		g += glyph(hq / 0.42, hid + 40.0) * (0.25 + 0.75 * hon);
		g += line(abs(length(hq) - 0.30), 0.012, qfw) * (0.4 + 0.6 * hon);
		// 軽め穴（歯車の肉抜き）
		float kk = turn * 12.0;
		vec2 lq = vec2((fract(kk) - 0.5) * TAU_ / 12.0 * mid, r - mid - w * 0.10) / w;
		c += line(abs(rect_sd(lq, vec2(0.42 * TAU_ / 12.0 * mid / w - 0.18, 0.17), 0.12)), 0.010, qfw) * 0.65 * (0.4 + 0.6 * lit);
	} else {
		g += line(abs(r - r1), 0.0022, fw) + line(abs(r - r0), 0.0022, fw);
		// 3 本の配線が、区画の境で隣の段へ折れる
		for (int i = 0; i < 3; i++) {
			float fi = float(i);
			float la = (floor(h1(id * 3.1 + fi * 17.0) * 3.0) - 1.0) * 0.28;
			float lb = (floor(h1(mod(id + 1.0, cells) * 3.1 + fi * 17.0) * 3.0) - 1.0) * 0.28;
			float along = fract(t);
			float bend = clamp((along - 0.55) / 0.30, 0.0, 1.0);
			float y = mix(la, lb, bend);
			float d = abs(q.y - y) / (1.0 + step(0.001, bend) * step(bend, 0.999) * step(0.01, abs(la - lb)) * 0.6);
			float ln = line(d, 0.016, qfw);
			float pulse = pow(fract(turn * (3.0 + fi) - clock * (0.55 + 0.2 * fi) + fi * 0.37), 10.0);
			c += ln * (0.45 + 0.55 * on);
			hot += ln * pulse * flow * 1.6;
			// 接点
			float node = length(vec2((along - 0.28) * TAU_ / cells * mid / w, q.y - la));
			g += line(abs(node - 0.055), 0.016, qfw) * step(0.45, h1(id * 7.7 + fi));
		}
	}
	// 描き始め: 真上から時計回りに線が走り、筆先が白く燃える
	float shown = draw >= 1.0 ? 1.0 : 1.0 - smoothstep(draw - 0.004, draw, turn);
	float tip = draw >= 1.0 ? 0.0 : exp(-max(draw - turn, 0.0) * 26.0) * shown * smoothstep(0.0, 0.03, draw);
	hot += (g + c) * tip * 1.5 + in_band * tip * 0.30;
	// にじみ
	float gl = halo(abs(r - r0), 0.020) * 0.20 + halo(abs(r - r1), 0.018) * 0.16;
	vec3 col = gold * (g + gl) + teal * (c + in_band * 0.055 + gl * 0.35) + mix(gold, vec3(1.0), 0.6) * hot;
	col += mix(gold, vec3(1.0), 0.5) * bits.y * 1.6 * step(r0 - 0.02, r) * step(r, r1 + 0.05);
	float seen = shown * bits.x * keep_clear(wp);
	ALBEDO = to_linear(col * energy * seen);
	float cover = max(in_band * backing, clamp(g + c, 0.0, 1.0) * 0.85 * step(0.001, backing));
	ALPHA = clamp(cover * seen * min(energy, 1.0), 0.0, 1.0);
}

shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
// 祭壇の魔法陣（起動核・PERFECT・真覚醒）。シリーズごとに骨組みの形が違う。
// kind: 0 太陽 / 1 六芒と稲妻 / 2 棘と脈 / 3 八角の盾の多層 / 4 噛み合う牙 / 5 三つの軌道

uniform sampler2D sheet : filter_linear_mipmap, repeat_disable;
uniform vec3 color = vec3(0.35, 1.0, 0.85);
uniform float amount = 0.0;
uniform float spin = 0.0;
uniform float open = 1.0;          // 0..1 で描かれていく
uniform int kind = 0;
uniform float hole = 0.0;          // 中心の空き（半径の割合）
uniform float fine = 0.012;        // 線の太さ

float ring(float r, float at, float w) {
	float aa = fwidth(r) * 1.2;
	return smoothstep(w + aa, w - aa * 0.3, abs(r - at));
}

float ngon(vec2 p, float n, float turn) {
	float a = atan(p.y, p.x) + turn;
	float s = TAU / n;
	return length(p) * cos(mod(a, s) - s * 0.5) / cos(s * 0.5);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float g = 0.0;
	g += ring(r, 0.93, fine) + 0.7 * ring(r, 0.76, fine * 0.7);
	// 外の帯の古代文字
	float n = 16.0;
	float ga = (a + spin) / TAU * n;
	vec2 cell = vec2(fract(ga), (r - 0.775) / 0.14);
	if (cell.y > 0.02 && cell.y < 0.98) {
		float id = mod(floor(ga) * 5.0 + 64.0, 16.0);
		vec2 q = vec2(mod(id, 8.0) + clamp((cell.x - 0.5) * 1.9 + 0.5, 0.02, 0.98), floor(id / 8.0) + 1.0 - cell.y) / vec2(8.0, 2.0);
		g += textureLod(sheet, q, 2.0).a * 0.9 * step(abs(cell.x - 0.5), 0.26);
	}
	float s2 = -spin * 1.6;
	if (kind == 0) {
		float ray = abs(fract((a + s2) / TAU * 12.0) - 0.5) * 2.0;
		float len = mix(0.46, 0.73, 1.0 - ray);
		g += smoothstep(0.03, 0.0, abs(r - len)) * step(0.42, r);
		g += ring(r, 0.42, fine);
	} else if (kind == 1) {
		g += ring(ngon(p, 3.0, s2), 0.74, fine) + ring(ngon(p, 3.0, s2 + PI), 0.74, fine);
		float z = abs(fract(r * 5.0) - 0.5) * 0.16;
		float bolt = abs(mod(a + s2 + z, TAU / 6.0) - TAU / 12.0) * r;
		g += smoothstep(0.018, 0.004, bolt) * step(0.40, r) * step(r, 0.74);
	} else if (kind == 2) {
		float w = 0.60 + 0.10 * abs(sin((a + s2) * 4.5)) - 0.05 * sin(a * 9.0 + TIME);
		g += smoothstep(0.03, 0.004, abs(r - w));
		g += smoothstep(0.02, 0.0, abs(sin((a + s2) * 4.5 + sin(r * 14.0) * 0.4)) * r * 0.22) * step(0.40, r) * step(r, w);
		g += ring(r, 0.40, fine);
	} else if (kind == 4) {
		float t1 = abs(fract((a + s2) / TAU * 14.0) - 0.5) * 2.0;
		g += smoothstep(0.03, 0.0, abs(r - mix(0.73, 0.57, t1))) + smoothstep(0.03, 0.0, abs(r - mix(0.38, 0.54, t1)));
		g += ring(r, 0.36, fine);
	} else if (kind == 5) {
		for (int i = 0; i < 3; i++) {
			float b = s2 + float(i) * TAU / 3.0;
			vec2 c = vec2(cos(b), sin(b));
			g += ring(length(p - c * 0.24), 0.48, fine * 0.8);
			g += smoothstep(0.075, 0.03, length(p - c * 0.72)) * 1.2;
		}
		g += ring(r, 0.30, fine);
	} else {
		for (int i = 0; i < 3; i++) {
			g += ring(ngon(p, 8.0, s2 * (i == 1 ? -1.0 : 1.0) + float(i) * 0.39), 0.73 - 0.13 * float(i), fine);
		}
	}
	float sweep = smoothstep(open * 1.06, open * 1.06 - 0.05, fract(a / TAU + 0.75));
	g = g * sweep + exp(-abs(r - 0.84) * 10.0) * 0.10;
	g *= smoothstep(hole - 0.03, hole, r) * smoothstep(1.0, 0.96, r);
	ALBEDO = pow(clamp(color * g * amount, 0.0, 1.4), vec3(2.2));
}

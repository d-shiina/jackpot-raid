shader_type spatial;
// 祝福演出の空。mode 3: 回る光芒（虹7 は虹色、RUSH 突入は黄金）。mode 4: 炎（赤7）。上位 RUSH は mode 1: 天の門が左右へ開く。mode 2: 神降臨（多重の光輪と、蛾の翼を広げた仮面の神）。
// 形はすべて式で描いた架空のもの。空の板 1 枚に貼る。見た目だけ。
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;

uniform int mode = 1;
uniform float amount = 0.0;        // 空の置き換わり具合
uniform float open = 0.0;          // 門の開き / 神の現れ具合
uniform float power = 1.0;         // 光の強さ（着地の拍で脈打つ）
uniform float time = 0.0;
uniform vec2 extent = vec2(144.0, 81.0);   // 板の大きさ（m）
uniform float rainbow = 0.0;       // 1・2: 虹色の混ざり具合
uniform vec3 color = vec3(1.0, 0.76, 0.3);   // 3・4: 段階の色（rainbow が 0 のとき）
uniform vec3 color2 = vec3(1.0, 0.96, 0.8);
uniform float cold = 0.0;          // 1: 門の光と扉を青白くする度合い
uniform float abyss = 0.0;         // 2: 外側を闇へ沈める度合い（光が神の輪郭だけに集まる）
uniform float origin_y = 5.0;      // 模様の中心の高さ（板の中心からの距離）

float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1.0, 0.0)), f.x), mix(h(i + vec2(0.0, 1.0)), h(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) { s += a * vn(p); p = p * 2.03 + 11.7; a *= 0.5; }
	return s;
}
float line(float d, float w) { return smoothstep(w, w * 0.25, abs(d)); }

// 光の輪（刻みのある帯）
float halo(vec2 p, float r, float w, float n, float spin) {
	float d = length(p) - r;
	float a = atan(p.y, p.x) + spin;
	float tick = smoothstep(0.55, 0.45, abs(fract(a / 6.28318 * n) - 0.5) * 2.0);
	return line(d - w, 0.05) + line(d + w, 0.05) + smoothstep(w, w * 0.8, abs(d)) * (0.10 + 0.5 * tick);
}

// 翼 1 枚ぶん。a0 方向へ長さ len に伸びる
vec2 wing(vec2 p, float a0, float len, float wide) {
	float r = length(p);
	float a = atan(p.y, p.x) - a0;
	float lim = len * pow(max(cos(clamp(a * wide, -1.57, 1.57)), 0.0), 0.55) * (1.0 + 0.05 * sin(a * 42.0));
	float body = smoothstep(lim, lim - 0.5, r) * step(abs(a * wide), 1.57);
	float rim = smoothstep(0.55, 0.0, abs(r - lim)) * step(abs(a * wide), 1.5);
	float vein = pow(abs(cos(a * 19.0)), 26.0) * smoothstep(0.0, 0.35, r / max(lim, 0.01));
	float band = smoothstep(0.06, 0.0, abs(fract(r / len * 5.0) - 0.5) - 0.03) * 0.5;
	return vec2(body, body * (0.18 + 0.55 * vein + 0.35 * band) + rim * 0.9);
}

void fragment() {
	vec2 p = (vec2(UV.x, 1.0 - UV.y) - 0.5) * extent - vec2(0.0, origin_y);
	float d = length(p);
	float a = atan(p.y, p.x);
	float cloud = fbm(p * 0.085 + vec2(time * 0.05, -time * 0.02));
	float ray = pow(vn(vec2(a * 9.0 + time * 0.10, 1.0)) * vn(vec2(a * 17.0 - time * 0.14, 5.0)), 1.3) * 2.2;
	vec3 col;
	if (mode == 1) {
		// 門の向こうの光
		vec3 light = mix(vec3(1.0, 0.95, 0.80), vec3(0.98, 0.74, 0.38), smoothstep(2.0, 26.0, d));
		light = mix(light, vec3(0.55, 0.86, 0.90), smoothstep(12.0, 34.0, d) * 0.6);
		light += ray * vec3(0.9, 0.75, 0.4) * exp(-d * 0.03) * 0.5;
		light = mix(light, vec3(1.0, 0.97, 0.9), smoothstep(0.45, 0.8, cloud) * 0.35);
		// 石の扉（左右へ退いていく）
		float gap = open * 17.0;
		float dx = abs(p.x) - gap;
		vec3 stone = mix(vec3(0.07, 0.20, 0.20), vec3(0.14, 0.33, 0.31), fbm(p * vec2(0.5, 0.22)));
		vec2 q = vec2(dx, p.y);
		float panel = line(max(abs(fract(q.x / 7.0) - 0.5), abs(fract(q.y / 9.0) - 0.5)) - 0.40, 0.02);
		vec2 cell = floor(q / vec2(7.0, 9.0));
		vec2 cq = (fract(q / vec2(7.0, 9.0)) - 0.5) * vec2(7.0, 9.0);
		float seal = line(length(cq) - 1.7, 0.16) + line(length(cq) - 1.1, 0.09) + line(abs(cq.x) + abs(cq.y) - 0.7, 0.10);
		float gild = clamp(panel + seal, 0.0, 1.0);
		float lit = 0.5 + 0.5 * sin(time * 2.0 + h(cell) * 6.28);
		stone += gild * mix(vec3(0.62, 0.46, 0.18), vec3(1.0, 0.86, 0.5), lit * 0.6) * (0.55 + 0.6 * power);
		float rim = exp(-max(dx, 0.0) * 0.55) * smoothstep(0.0, 0.08, open);
		stone += vec3(1.0, 0.88, 0.58) * rim * 1.2 * power;
		col = mix(light * (0.75 + 0.3 * power), stone, smoothstep(-0.05, 0.10, dx));
		// 門の前に回る大きな輪
		float hl = halo(p, 15.0, 0.55, 48.0, time * 0.12) + 0.7 * halo(p, 19.5, 0.35, 72.0, -time * 0.08);
		col += vec3(1.0, 0.86, 0.52) * hl * 0.55 * smoothstep(0.2, 0.9, open) * power;
		float cl = dot(col, vec3(0.30, 0.45, 0.25));
		col = mix(col, mix(vec3(0.10, 0.52, 0.66) * cl * 1.7, vec3(0.93, 1.0, 1.0), smoothstep(0.55, 1.05, cl)), cold);
	} else if (mode == 3) {
		// 中心から噴き出して回る虹。太い帯と細い帯を逆向きに重ねる
		float k = a / 6.28318;
		float wedge = smoothstep(-0.25, 0.25, sin(a * 12.0 + time * 1.1 + 0.25 * sin(d * 0.25 - time * 2.0)));
		float fine = smoothstep(0.2, 0.9, sin(a * 30.0 - time * 1.7));
		vec3 hue1 = clamp(abs(mod((k * 2.0 + d * 0.012 - time * 0.22) * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
		vec3 hue2 = clamp(abs(mod((k * 2.0 + 0.33 - d * 0.018 + time * 0.12) * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
		hue1 = mix(mix(color, color2, 0.25 + 0.25 * sin(d * 0.3 - time * 3.0)), hue1, rainbow);
		hue2 = mix(color * vec3(0.75, 0.50, 0.40), hue2, rainbow);
		col = mix(hue2 * 0.42 + vec3(0.03, 0.0, 0.08), hue1 * 0.95 + 0.05, wedge);
		col += hue1 * fine * 0.18;
		// 着地の拍で外へ走る輪
		float ringp = fract(d * 0.045 - time * 0.75);
		col *= 0.82 + 0.38 * smoothstep(0.75, 1.0, ringp) * power;
		col = mix(col, vec3(1.0, 0.95, 0.78), exp(-d * 0.13) * (0.55 + 0.35 * power));
		vec2 sp3 = floor(p * 0.9);
		col += step(0.965, h(sp3)) * pow(0.5 + 0.5 * sin(time * 6.0 + h(sp3 + 5.0) * 6.28), 3.0) * smoothstep(0.35, 0.0, length(fract(p * 0.9) - 0.5));
	} else if (mode == 4) {
		// 燃え上がる炎。下ほど明るく、舌が上へちぎれていく
		float up = p.y / 40.0;
		vec2 fp = vec2(p.x * 0.10, p.y * 0.055 - time * 1.9);
		float warp = fbm(fp * 0.7 + 3.0);
		float fl = fbm(fp + vec2(warp * 1.6, 0.0));
		float heat = fl * 1.75 - up * 0.95 + 0.10 + 0.16 * power;
		col = mix(vec3(0.05, 0.0, 0.01), color * 0.85, smoothstep(0.25, 0.70, heat));
		col = mix(col, color2, smoothstep(0.75, 1.15, heat));
		col += vec3(1.0, 0.9, 0.7) * smoothstep(1.2, 1.6, heat) * 0.5;
	} else {
		// 神域: 深い緑青の虚空に、白金の光が中心からあふれる
		vec3 deep = mix(vec3(0.01, 0.07, 0.09), vec3(0.03, 0.20, 0.21), cloud);
		col = mix(deep, vec3(0.98, 0.74, 0.34), exp(-d * 0.085) * (0.35 + 0.65 * open));
		col += vec3(1.0, 0.92, 0.7) * exp(-d * 0.20) * open * 0.9;
		col += ray * mix(vec3(1.0, 0.80, 0.42), vec3(0.55, 1.0, 0.92), smoothstep(8.0, 30.0, d)) * exp(-d * 0.028) * (0.25 + 0.75 * open) * 0.7 * power;
		vec2 sp = floor(p * 1.4);
		col += step(0.988, h(sp)) * (0.4 + 0.6 * sin(time * 3.0 + h(sp + 3.0) * 6.28)) * vec3(0.8, 1.0, 0.95) * smoothstep(10.0, 22.0, d) * smoothstep(0.35, 0.0, length(fract(p * 1.4) - 0.5));
		// 光輪
		float hs = halo(p, 11.5 * mix(0.3, 1.0, open), 0.55, 40.0, time * 0.15);
		hs += halo(p, 16.5 * mix(0.2, 1.0, open), 0.40, 64.0, -time * 0.10) * 0.8;
		hs += halo(p, 24.0 * mix(0.1, 1.0, open), 0.8, 90.0, time * 0.06) * 0.6;
		// 六枚の蛾の翼（下から開いていく）
		vec2 m = vec2(abs(p.x), p.y);
		float beat = 0.035 * sin(time * 1.7);
		float un = smoothstep(0.15, 1.0, open);
		vec2 w1 = wing(m - vec2(1.6, 1.0), mix(-1.2, 0.62, un) + beat, 27.0 * mix(0.35, 1.0, un), 3.6);
		vec2 w2 = wing(m - vec2(1.6, 0.0), mix(-1.3, 0.05, un) + beat * 0.7, 24.0 * mix(0.35, 1.0, un), 4.2);
		vec2 w3 = wing(m - vec2(1.4, -1.0), mix(-1.4, -0.48, un) + beat * 0.5, 18.0 * mix(0.35, 1.0, un), 4.4);
		vec3 gold = mix(vec3(1.0, 0.72, 0.28), vec3(1.0, 0.97, 0.86), smoothstep(26.0, 4.0, d));
		float bodies = max(w1.x, max(w2.x, w3.x));
		col = mix(col, gold * 0.42, bodies * 0.55 * un);
		col += gold * (w1.y + w2.y * 0.85 + w3.y * 0.7) * un * 0.75 * power;
		// 翼の眼紋
		vec2 e1 = m - vec2(1.6, 1.0) - 17.0 * vec2(cos(0.62 + beat), sin(0.62 + beat));
		vec2 e2 = m - vec2(1.6, 0.0) - 15.0 * vec2(cos(0.05 + beat * 0.7), sin(0.05 + beat * 0.7));
		float eye = 0.0;
		eye += line(length(e1) - 1.9, 0.22) + smoothstep(1.0, 0.7, length(e1)) + line(length(e2) - 1.5, 0.2) + smoothstep(0.8, 0.55, length(e2));
		col += vec3(0.45, 1.0, 0.90) * eye * smoothstep(0.7, 1.0, open) * 0.9 * power;
		col += vec3(1.0, 0.86, 0.52) * hs * 0.5 * power * smoothstep(0.0, 0.4, open);
		// 仮面（縦長の面、二つの光る眼、触角）
		vec2 mk = m / 1.5;
		vec2 f = vec2(mk.x, mk.y - 1.2);
		float face = length(vec2(f.x * (1.25 + 0.16 * (1.0 - f.y * 0.4)), f.y * 0.70)) - 2.6;
		float fm = smoothstep(0.12, -0.12, face) * smoothstep(0.3, 0.8, open);
		vec3 mask = mix(vec3(0.95, 0.90, 0.76), vec3(0.62, 0.48, 0.26), smoothstep(-0.2, -2.4, f.y));
		mask *= 0.82 + 0.18 * smoothstep(0.0, 1.8, f.x);
		mask -= 0.35 * line(f.x - 0.02, 0.07) * step(f.y, 1.6);
		mask -= 0.30 * line(abs(f.y + 0.9) - 0.25 - f.x * 0.2, 0.08);
		vec2 ey = vec2(f.x - 1.05, f.y - 0.45 - f.x * 0.28);
		float slit = smoothstep(0.10, -0.05, length(ey * vec2(0.85, 2.6)) - 0.62);
		mask = mix(mask, vec3(0.75, 1.0, 0.96) * 1.6, slit);
		col = mix(col, mask * (0.85 + 0.25 * power), fm);
		col += vec3(1.0, 0.9, 0.6) * line(face, 0.16) * smoothstep(0.3, 0.8, open);
		vec2 an = mk - vec2(1.0, 4.3);
		float curve = an.y - 3.4 * sqrt(max(an.x, 0.0) / 5.0) - 0.0;
		float ant = line(curve, 0.16) + 0.5 * smoothstep(0.75, 0.0, abs(curve)) * step(0.5, fract(an.x * 3.0));
		col += vec3(1.0, 0.88, 0.55) * ant * step(0.0, an.x) * step(an.x, 5.2) * smoothstep(0.5, 1.0, open);
	}
	if (mode < 3 && rainbow > 0.0) {
		vec3 rb = clamp(abs(mod((a / 6.28318 * 2.0 + d * 0.016 - time * 0.12) * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
		float lum = max(col.r, max(col.g, col.b));
		float bands = 0.45 + 0.55 * smoothstep(-0.3, 0.3, sin(a * 14.0 + time * 0.7));
		col = mix(col, rb * (0.25 + 0.85 * lum), rainbow * bands * smoothstep(7.0, 19.0, d));
	}
	float sunk = abyss * smoothstep(6.0, 18.0, d);
	col = mix(col, max(col - 0.42, 0.0) * 1.5, sunk);
	ALBEDO = pow(max(col, vec3(0.0)), vec3(2.2));
	ALPHA = amount;
}

// 役が揃ったときの、モニター（液晶の映像）の演出。battle_lcd.gdshaderinc から呼ぶ。見た目だけ。
// リールの中央から輪が広がって映像がゆがみ、役ごとの模様が走り、揃った絵柄が光の像で浮かぶ。走査線や色ずれは、この上に掛かる。

uniform float role_amount = 0.0;       // 全体の強さ。0 なら何もしない
uniform float role_t = 1.0;            // 演出の進み（0〜1）
uniform int role_kind = 0;             // 0 金の光条 1 剣 2 盾 3 ハート 4 雷 5 ドクロ 6 宝石
uniform vec3 role_color = vec3(1.0, 0.6, 0.13);   // 光の強さのままの値（sRGB ではない）
uniform vec2 role_center = vec2(0.5, 0.645);   // 輪の中心（リールの中央）
uniform float role_warp = 0.010;       // 輪のゆがみ（画面の高さに対する割合）
uniform float role_wash = 0.15;        // 画面の縁を役の色に染める量
uniform float role_pattern = 0.95;     // 模様の強さ
uniform sampler2D role_atlas : filter_linear_mipmap, repeat_disable;
uniform sampler2D role_shape : filter_linear, repeat_disable;   // 絵柄の輪郭までの距離（0 = 絵柄の上）
uniform vec2 role_grid = vec2(4.0, 3.0);
uniform vec3 role_color_2 = vec3(1.0);   // 2 つめ・3 つめの絵柄の色
uniform vec3 role_color_3 = vec3(1.0);
uniform vec3 role_cells = vec3(-1.0);  // 浮かべる絵柄（最大 3 つ。-1 は無し）
uniform vec4 role_symbol = vec4(0.5, 0.325, 0.27, 0.26);   // 中心、高さ、並べる間隔（高さに対する割合）

float role_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float role_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(role_hash(i), role_hash(i + vec2(1.0, 0.0)), f.x), mix(role_hash(i + vec2(0.0, 1.0)), role_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float role_ring(float d) {
	float r = 1.55 * (1.0 - pow(1.0 - clamp(role_t * 1.7, 0.0, 1.0), 2.0));
	return exp(-pow((d - r) / 0.055, 2.0)) * smoothstep(1.0, 0.25, role_t * 1.7);
}

// 輪が通るところで、映像を外へ押し出す
vec2 role_bend(vec2 uv, float aspect) {
	if (role_amount <= 0.0) {
		return uv;
	}
	vec2 p = (uv - role_center) * vec2(aspect, 1.0);
	float d = length(p);
	return uv - p / max(d, 0.001) / vec2(aspect, 1.0) * role_ring(d) * role_warp * role_amount;
}

// a から b へ走る光の筋。grow は先端、fade は尾
float role_streak(vec2 p, vec2 a, vec2 b, float w, float t) {
	vec2 ab = b - a;
	float h = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
	float d = length(p - a - ab * h);
	float head = clamp(t * 3.6, 0.0, 1.0);
	float body = step(h, head) * smoothstep(0.0, 0.25, h) * smoothstep(1.0, 0.75, h);
	float thin = w * (0.35 + 0.65 * sin(h * 3.1416)) * (1.0 - smoothstep(0.35, 1.0, t));
	return body * (smoothstep(thin, thin * 0.35, d) + 0.45 * exp(-d / max(w * 3.0, 0.001))) * (1.0 - smoothstep(0.45, 1.0, t));
}

float role_hex(vec2 p) {
	const vec2 s = vec2(1.0, 1.7320508);
	vec4 c = floor(vec4(p, p - vec2(0.5, 1.0)) / s.xyxy) + 0.5;
	vec4 h = vec4(p - c.xy * s, p - (c.zw + 0.5) * s);
	vec2 q = abs(dot(h.xy, h.xy) < dot(h.zw, h.zw) ? h.xy : h.zw);
	return 0.5 - max(dot(q, s * 0.5), q.x);
}

vec3 role_shape_light(vec2 uv, float aspect) {
	vec2 p = (uv - 0.5) * vec2(aspect, 1.0);     // 画面の中央が原点、高さが 1、y は下が正
	vec2 q = (uv - role_center) * vec2(aspect, 1.0);
	float d = length(q);
	float t = role_t;
	float fade = 1.0 - smoothstep(0.45, 1.0, t);
	float v = 0.0;
	float hot = 0.0;
	if (role_kind == 1) {
		v = role_streak(p, vec2(-0.95, -0.38), vec2(0.80, 0.34), 0.030, t) + role_streak(p, vec2(0.86, -0.42), vec2(-0.74, 0.32), 0.026, t - 0.12) * step(0.12, t);
		hot = v * v * 0.35;
	} else if (role_kind == 2) {
		float front = 1.7 * (1.0 - pow(1.0 - clamp(t * 1.9, 0.0, 1.0), 2.0));
		float e = role_hex(q * 8.5);
		float cell = smoothstep(0.075, 0.0, e);
		float lit = smoothstep(front, front - 0.30, d);
		v = lit * (cell * 0.75 + 0.10) * fade + exp(-pow((d - front) / 0.09, 2.0)) * (0.35 + cell) * fade;
	} else if (role_kind == 3) {
		for (int k = 0; k < 3; k++) {
			float n = 5.0 + 3.0 * float(k);
			vec2 g = vec2(p.x * n, p.y * n + t * (3.4 + float(k)));
			vec2 id = floor(g);
			vec2 o = fract(g) - 0.5 - (vec2(role_hash(id), role_hash(id + 7.0)) - 0.5) * 0.6;
			v += step(0.55, role_hash(id + 3.0)) * (smoothstep(0.16, 0.0, length(o)) + 0.6 * exp(-length(o) * 9.0));
		}
		v = v * 0.75 + 0.30 * smoothstep(0.1, 0.6, uv.y) * smoothstep(0.35, 0.0, abs(uv.y - 1.15 + t * 1.3));
		v *= smoothstep(0.0, 0.18, t) * fade;
	} else if (role_kind == 4) {
		for (int k = 0; k < 4; k++) {
			float born = float(k) * 0.09;
			float a = t - born;
			float x0 = (float(k) - 1.5) * 0.47 + (role_hash(vec2(float(k), 3.0)) - 0.5) * 0.16;
			float s = floor(a * 14.0) + float(k) * 9.0;
			float x = x0 + (role_noise(vec2(p.y * 7.0, s)) - 0.5) * 0.26 + (role_noise(vec2(p.y * 26.0, s + 4.0)) - 0.5) * 0.07;
			float w = abs(p.x - x);
			float on = step(0.0, a) * (1.0 - smoothstep(0.05, 0.42, a));
			v += on * (smoothstep(0.012, 0.002, w) + 0.40 * exp(-w * 22.0));
			hot += on * smoothstep(0.006, 0.001, w) * 0.7;
		}
	} else if (role_kind == 5) {
		float a = atan(q.y, q.x);
		float smoke = role_noise(vec2(a * 2.2 + t * 2.2, d * 5.0 - t * 5.5)) * 0.65 + role_noise(vec2(a * 5.0 - t * 1.5, d * 11.0 - t * 8.0)) * 0.35;
		v = smoothstep(0.42, 0.85, smoke) * smoothstep(0.10, 0.75, d) * smoothstep(0.0, 0.2, t) * fade * 1.25;
	} else if (role_kind == 6) {
		vec2 g = q * 7.0;
		vec2 id = floor(g);
		float m1 = 9.0;
		float m2 = 9.0;
		float who = 0.0;
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec2 c = id + vec2(float(x), float(y));
				float l = distance(g, c + vec2(role_hash(c), role_hash(c + 11.0)));
				if (l < m1) { m2 = m1; m1 = l; who = role_hash(c + 5.0); } else if (l < m2) { m2 = l; }
			}
		}
		float front = 1.7 * clamp(t * 1.8, 0.0, 1.0);
		float near = exp(-pow((d - front) / 0.24, 2.0));
		float glint = pow(max(0.0, sin(who * 40.0 + t * 16.0)), 6.0) * smoothstep(front, front - 0.2, d);
		v = (near * (0.25 + 0.9 * smoothstep(0.10, 0.0, m2 - m1) + 0.5 * who) + glint * 0.42) * fade;
	} else {
		float a = atan(q.y, q.x);
		float ray = pow(0.5 + 0.5 * sin(a * 14.0 + t * 2.0), 5.0) + 0.5 * pow(0.5 + 0.5 * sin(a * 23.0 - t * 3.0), 7.0);
		v = ray * smoothstep(0.05, 0.4, d) * smoothstep(1.5, 0.5, d) * smoothstep(0.0, 0.15, t) * fade * 0.7;
	}
	return role_color * v + vec3(1.0, 0.98, 0.92) * hot;
}

// 揃った絵柄の光の像。横の線がほどけるように現れ、消えるときもほどける
vec4 role_image(vec2 uv, float aspect) {
	int n = role_cells.y < 0.0 ? 1 : (role_cells.z < 0.0 ? 2 : 3);
	float size = role_symbol.z * (1.0 + 0.10 * (1.0 - smoothstep(0.0, 0.16, role_t)));
	float line = floor(uv.y * 90.0);
	float open = smoothstep(0.02, 0.20, role_t) * (1.0 - smoothstep(0.72, 0.98, role_t));
	uv.x += (role_hash(vec2(line, 2.0)) - 0.5) * 0.10 * pow(1.0 - open, 2.0);
	vec2 p = (uv - role_symbol.xy) * vec2(aspect, 1.0) / size;
	float gap = 1.0 + role_symbol.w;
	p.x += float(n - 1) * 0.5 * gap;
	int k = int(clamp(floor(p.x / gap + 0.5), 0.0, float(n - 1)));
	p.x -= float(k) * gap;
	vec2 c = p + 0.5;
	if (any(lessThan(c, vec2(0.0))) || any(greaterThan(c, vec2(1.0)))) {
		return vec4(0.0);
	}
	float cell = role_cells[k];
	vec2 at = (vec2(mod(cell, role_grid.x), floor(cell / role_grid.x)) + clamp(c, 0.01, 0.99)) / role_grid;
	vec4 art = textureLod(role_atlas, at, 0.0);
	float away = textureLod(role_shape, at, 0.0).r;
	float edge = smoothstep(0.0, 0.05, away) * exp(-away * 6.0);
	float frame = smoothstep(0.5, 0.40, max(abs(p.x), abs(p.y)));
	vec3 tone = k == 0 ? role_color : (k == 1 ? role_color_2 : role_color_3);
	float ink = dot(art.rgb, vec3(0.3, 0.55, 0.15));
	float flash = 1.0 - smoothstep(0.08, 0.34, role_t);
	vec3 col = mix(tone * (0.55 + 0.9 * ink), art.rgb * 1.25 + tone * 0.25, 0.45) * art.a + tone * edge * frame * 1.1;
	col += vec3(1.0, 0.97, 0.88) * art.a * flash * 0.45;
	return vec4(col, max(art.a * 0.85, edge * frame * 0.35)) * open;
}

vec3 role_apply(vec3 c, vec2 uv, float aspect) {
	if (role_amount <= 0.0) {
		return c;
	}
	vec2 q = (uv - role_center) * vec2(aspect, 1.0);
	float fade = 1.0 - smoothstep(0.5, 1.0, role_t);
	c *= 1.0 - 0.34 * role_amount * fade;                 // 奥を少し沈めて、光を白く飛ばさずに見せる
	c += role_color * role_ring(length(q)) * 0.42 * role_amount;
	c += role_shape_light(uv, aspect) * role_pattern * role_amount;
	vec2 rim = abs(uv - 0.5) * 2.0;
	c += role_color * smoothstep(0.62, 1.05, max(rim.x, rim.y)) * role_wash * fade * role_amount;
	vec4 image = role_image(uv, aspect);
	return mix(c, image.rgb, clamp(image.a, 0.0, 1.0) * min(role_amount, 1.0));
}

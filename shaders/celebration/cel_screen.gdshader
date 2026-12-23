shader_type canvas_item;
// 祝福演出の画面全体の効果: 周辺の暗転と収束、静止の黒と黄金の光、衝撃波のゆがみ、空間のひび割れ、放射する光、閃光。見た目だけ。
render_mode unshaded, blend_disabled;


uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform bool linear_canvas = false;
uniform float aspect = 1.7778;
uniform vec2 center = vec2(0.5, 0.30);   // 光・線・波の中心。液晶の中央はリールで隠れるので、リールの上に置く
uniform float circle_drop = 0.20;        // 虹 7 の魔法陣だけは、ここまで下げてリールを囲む
uniform vec3 color = vec3(1.0, 0.76, 0.3);
uniform vec3 color2 = vec3(1.0, 0.96, 0.8);
uniform vec3 wave_color = vec3(1.0, 0.9, 0.7);
uniform float dark = 0.0;          // 周辺の暗さ
uniform float hole = 1.2;          // 明るく残る円の半径（画面の高さを 1 とする）
uniform float pinch = 0.0;         // 中心へ押し縮められるゆがみ
uniform float core = 0.0;          // 中央の光
uniform float core_size = 0.02;
uniform float wave = -1.0;         // 衝撃波の半径（負で無し）
uniform float wave_power = 0.0;
uniform float crack = 0.0;         // ひびの明るさ
uniform float crack_reach = 0.0;   // ひびが届いた半径
uniform float crack_shift = 0.0;   // かけらごとのずれ
uniform float rays = 0.0;          // 放射する光
uniform float ray_time = 0.0;
uniform float flash = 0.0;
uniform float rainbow = 0.0;
uniform float chroma = 0.0;
uniform float cut = 0.0;           // 画面が消える進み（0 普通 → 横一本の線 → 点 → 1 真っ黒）
uniform float off_glow = 1.0;      // 消える瞬間の線の明るさ
uniform int omen = 0;              // 暗闇の予兆（1 扉の隙間 / 2 神の眼 / 3 虹 7 の魔法陣 / 4 魔法陣の中央に扉の隙間）
uniform float omen_open = 0.0;
uniform vec3 tint = vec3(1.0);     // 画面全体を染める色
uniform float tint_amount = 0.0;
uniform float prism = 0.0;         // 画面の縁をめぐる光（rainbow が 0 なら段階の色）
uniform float prism_time = 0.0;
uniform float prism_ring = -1.0;   // 虹の輪の半径（負で無し）
uniform float prism_ring_power = 0.0;
// 虹 7 だけの演出（data/rainbow_seven.tres）
uniform float seven_wave = -1.0;   // 揃った瞬間の衝撃波の半径（負で無し）
uniform float seven_wave_power = 0.0;
uniform float circle = 0.0;        // 解放で広がって消える魔法陣の明るさ
uniform float circle_scale = 1.25;
uniform float pillar = 0.0;        // 虹色の光柱の強さ
uniform float pillar_width = 0.3;
uniform float pillar_time = 0.0;

float h1(float n) { return fract(sin(n * 127.1) * 43758.5453); }
vec2 h2(vec2 p) { return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453); }
vec3 hue(float h) { return clamp(abs(mod(h * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0); }

vec3 fetch(vec2 uv) {
	vec3 c = texture(screen, clamp(uv, vec2(0.001), vec2(0.999))).rgb;
	return linear_canvas ? pow(max(c, vec3(0.0)), vec3(1.0 / 2.2)) : c;
}

float ray_noise(float a, float n, float s) {
	float x = a / 6.28318 * n;
	float i = floor(x);
	float f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(h1(mod(i, n) + s), h1(mod(i + 1.0, n) + s), f);
}

float line_at(float d, float w) { return smoothstep(w + 0.0016, w, abs(d)) + 0.35 * exp(-abs(d) * 90.0); }

// 虹の魔法陣（半径 0.36）。open が 0 → 1 で、外の輪 → 7 本の線の星 → 内側の輪の順に描かれる
vec3 seven_circle(vec2 q, float open) {
	float d = length(q);
	float a = fract(atan(q.x, -q.y) / 6.28318 + 1.0);          // 真上から時計回り
	float o1 = clamp(open / 0.45, 0.0, 1.0);
	float o2 = clamp((open - 0.25) / 0.55, 0.0, 1.0);
	float o3 = clamp((open - 0.60) / 0.40, 0.0, 1.0);
	float ink = (line_at(d - 0.36, 0.0022) + line_at(d - 0.325, 0.0010)) * step(a, o1);
	ink += line_at(d - 0.115, 0.0016) * step(a, o3);
	float tick = abs(fract(a * 49.0) - 0.5) / 49.0 * 6.28318 * d;
	ink += smoothstep(0.0040, 0.0020, tick) * step(0.332, d) * step(d, 0.353) * step(a, o1) * 0.8;
	float drawn = o2 * 7.0;
	for (int i = 0; i < 7; i++) {
		float k = clamp(drawn - float(i), 0.0, 1.0);
		if (k <= 0.0) {
			break;
		}
		float a0 = float(i * 3) / 7.0 * 6.28318;
		float a1 = float(i * 3 + 3) / 7.0 * 6.28318;
		vec2 p0 = vec2(sin(a0), -cos(a0)) * 0.322;
		vec2 p1 = mix(p0, vec2(sin(a1), -cos(a1)) * 0.322, k);
		vec2 e = p1 - p0;
		float h = clamp(dot(q - p0, e) / max(dot(e, e), 1e-5), 0.0, 1.0);
		ink += line_at(length(q - p0 - e * h), 0.0013) * 0.9;
		ink += exp(-length(q - p0) * 55.0) * 1.1;               // 頂点に灯る光
	}
	vec3 c = mix(hue(a + d * 0.6), vec3(1.0), 0.22) * ink;
	return c + mix(hue(a), vec3(1.0), 0.4) * exp(-d * 15.0) * (0.25 + 0.75 * o3);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	// プツン: 画が上下からつぶれて横一本の線になり、線が中央の点へ縮んで消える
	float squash = 1.0;
	float lit = 1.0;
	vec2 raw = uv - center;
	if (cut > 0.0) {
		float a1 = clamp(cut / 0.45, 0.0, 1.0);
		float a2 = clamp((cut - 0.45) / 0.55, 0.0, 1.0);
		squash = mix(1.0, 0.004, 1.0 - pow(1.0 - a1, 3.0));
		float wide = mix(1.0, 0.004, 1.0 - pow(1.0 - a2, 2.0));
		float edge = (raw.y < 0.0 ? center.y : 1.0 - center.y) * squash;
		lit = smoothstep(edge + 0.0025, edge, abs(raw.y)) * smoothstep(0.5 * wide + 0.004, 0.5 * wide, abs(raw.x));
		uv = center + vec2(raw.x, raw.y / squash);
	}
	vec2 p = (uv - center) * vec2(aspect, 1.0);
	float d = length(p);
	vec2 dir = p / max(d, 1e-4);
	vec2 off = vec2(0.0);
	off += dir * pinch * 0.10 * smoothstep(0.0, 0.9, d) * d;
	// 衝撃波: 輪の前後で像が押し出される
	float ring = 0.0;
	if (wave >= 0.0) {
		float w = 0.05 + wave * 0.10;
		float x = (d - wave) / w;
		ring = exp(-x * x);
		off -= dir * ring * x * wave_power * 0.06;
	}
	float seven = 0.0;
	float seven_x = 0.0;
	if (seven_wave >= 0.0) {
		seven_x = (d - seven_wave) / (0.10 + 0.16 * seven_wave);
		seven = smoothstep(1.0, 0.45, abs(seven_x)) * seven_wave_power;
		off -= dir * seven * seven_x * 0.05;
	}
	// 空間のひび割れ（中心ほど細かい）
	float edge = 0.0;
	if (crack > 0.001) {
		vec2 q = dir * pow(d, 0.62) * 5.2;
		vec2 n = floor(q);
		vec2 f = fract(q);
		float f1 = 9.0;
		float f2 = 9.0;
		vec2 id = vec2(0.0);
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec2 g = vec2(float(i), float(j));
				vec2 r = g + h2(n + g) - f;
				float m = dot(r, r);
				if (m < f1) { f2 = f1; f1 = m; id = n + g; } else if (m < f2) { f2 = m; }
			}
		}
		float reach = smoothstep(crack_reach, crack_reach - 0.12, d);
		edge = smoothstep(0.055, 0.0, sqrt(f2) - sqrt(f1)) * reach;
		off += (h2(id + 7.0) - 0.5) * crack_shift * 0.09 * reach;
	}
	vec2 suv = uv + off / vec2(aspect, 1.0);
	vec3 col;
	float ca = chroma * d * 0.02;
	if (ca > 0.0002) {
		vec2 o = dir * ca / vec2(aspect, 1.0);
		col = vec3(fetch(suv + o).r, fetch(suv).g, fetch(suv - o).b);
	} else {
		col = fetch(suv);
	}
	// 段階の色へ染める（明るい所は白に残す）
	if (tint_amount > 0.001) {
		float lum = dot(col, vec3(0.35, 0.45, 0.20));
		vec3 mono = mix(tint * lum * 1.55, vec3(1.0), smoothstep(0.72, 1.15, lum));
		col = mix(col, mono, tint_amount);
	}
	// 周辺から中心へ迫る闇
	float shade = dark * smoothstep(hole, hole + 0.10 + hole * 0.55, d);
	col *= 1.0 - shade;
	// 放射する光
	float a = atan(p.y, p.x) + 3.14159;
	if (rays > 0.001) {
		float r1 = ray_noise(a + ray_time * 0.10, 46.0, 3.0) * ray_noise(a - ray_time * 0.16, 27.0, 11.0);
		float beam = smoothstep(0.30, 0.95, r1) * exp(-d * 0.9) * smoothstep(0.05, 0.30, d);
		vec3 rc = mix(color, color2, 0.35);
		rc = mix(rc, 0.35 + 0.65 * hue(a / 6.28318 + ray_time * 0.08), rainbow * 0.90);
		col += rc * beam * rays * 1.25;
	}
	col += wave_color * ring * wave_power * 0.55;
	col += mix(color2, vec3(1.0), 0.4) * edge * crack;
	// 虹: 縁をめぐる帯と、着地のたびに広がる太い虹の輪（白飛びさせないよう、明るい所には控えめに重ねる）
	if (prism > 0.001) {
		float edge_in = smoothstep(0.30, 0.95, d);
		float swirl = 0.70 + 0.30 * sin(a * 5.0 + d * 7.0 - prism_time * 2.6);
		vec3 rb = hue(a / 6.28318 * 2.0 + d * 0.55 - prism_time * 0.32);
		rb = mix(color * 0.85, rb, rainbow);
		vec3 add = rb * edge_in * swirl * prism;
		if (prism_ring >= 0.0) {
			float x = (d - prism_ring) / (0.10 + 0.16 * prism_ring);
			add += mix(color, hue(0.5 - x * 0.42), rainbow) * smoothstep(1.0, 0.55, abs(x)) * prism_ring_power * smoothstep(0.12, 0.42, d);
		}
		add = clamp(add, 0.0, 0.92);
		col = 1.0 - (1.0 - clamp(col, 0.0, 1.0)) * (1.0 - add);
	}
	if (seven > 0.001) {
		// 虹 7: 揃った瞬間に液晶の端まで走る、太い虹の輪（先頭は白い線）
		vec3 add = hue(0.42 - seven_x * 0.42) * seven + vec3(exp(-pow((seven_x - 0.80) * 9.0, 2.0))) * seven_wave_power * 0.6;
		col = 1.0 - (1.0 - clamp(col, 0.0, 1.0)) * (1.0 - clamp(add, 0.0, 0.94));
	}
	if (circle > 0.001) {
		col += seven_circle((p - vec2(0.0, circle_drop)) / circle_scale, 1.0) * circle;
	}
	if (pillar > 0.001) {
		// 虹色の光柱: 中央は白く、外へ向かって虹の帯。光の筋が上へ昇る
		float x = p.x / pillar_width;
		float body = smoothstep(1.0, 0.55, abs(x));
		float up = ray_noise((x * 0.5 + 0.5) * 6.28318, 40.0, 5.0) * 0.6 + 0.4 * ray_noise((p.y + pillar_time * 1.6 + x) * 3.0, 9.0, 21.0);
		vec3 add = hue(0.5 + x * 0.42 - pillar_time * 0.12) * body * (0.62 + 0.38 * up) * pillar;
		add += vec3(1.0, 0.99, 0.95) * exp(-x * x * 60.0) * pillar * pillar * 0.85;
		add += hue(0.5 + sign(x) * 0.42) * exp(-max(abs(x) - 0.8, 0.0) * 4.0) * 0.16 * pillar;
		col = 1.0 - (1.0 - clamp(col, 0.0, 1.0)) * (1.0 - clamp(add, 0.0, 0.96));
	}
	// 中央の光（静止の間はこれだけが残る）
	float g = d / max(core_size, 1e-4);
	col += (color2 * exp(-g * g) + color * 0.5 * exp(-g * 0.9)) * core;
	// 白金の閃光（中心ほど強い）
	col = mix(col, vec3(1.0, 0.98, 0.90), clamp(flash * (1.12 - 0.30 * d), 0.0, 1.0));
	if (cut > 0.0) {
		float thin = 1.0 - squash;
		vec3 hot = mix(mix(color2, vec3(1.0), 0.4), hue(raw.x * 1.4 + 0.5), rainbow * 0.55);
		col = mix(col * (1.0 + thin * 0.8), hot, thin * thin * 0.85 * off_glow) * lit * (cut >= 1.0 ? 0.0 : 1.0);
		if (cut >= 1.0) {
			// 真っ暗。中央に小さな光だけが灯る
			float g2 = length(raw * vec2(aspect, 1.0)) / max(core_size, 1e-4);
			col = (color2 * exp(-g2 * g2) + color * 0.5 * exp(-g2 * 0.9)) * core;
			vec2 q = raw * vec2(aspect, 1.0);
			if (omen >= 3) {
				// 虹 7: 暗闇に魔法陣が描かれる
				col += seven_circle((q - vec2(0.0, circle_drop)) / circle_scale, omen_open);
			}
			if (omen == 1 || omen == 4) {
				// 扉の隙間から漏れる光
				float tall = smoothstep(0.46 * omen_open, 0.30 * omen_open, abs(q.y));
				float w = 0.0012 + 0.0075 * omen_open;
				col += (color2 * exp(-pow(q.x / w, 2.0)) + color * 0.45 * exp(-abs(q.x) * 26.0) + color * 0.10 * exp(-abs(q.x) * 5.0)) * tall * smoothstep(0.0, 0.15, omen_open);
			} else if (omen == 2) {
				// 神の眼が開く
				vec2 e = vec2(abs(q.x) - 0.21, q.y + 0.03);
				e.y += e.x * 0.30;
				float lid = 0.050 * omen_open * max(1.0 - pow(e.x / 0.125, 2.0), 0.0);
				float inside = smoothstep(0.0, 0.006, lid - abs(e.y));
				float iris = length(e);
				vec3 ec = mix(color, hue(atan(e.y, e.x) / 6.28318 + iris * 6.0), 0.55 * rainbow) * smoothstep(0.052, 0.040, iris) + color2 * 0.45;
				ec *= 1.0 - 0.95 * smoothstep(0.013, 0.009, length(e * vec2(1.0, 0.36)));
				col += ec * inside + color * 0.38 * exp(-length(e * vec2(1.0, 2.2)) * 13.0) * omen_open;
			}
		}
	}
	COLOR = vec4(linear_canvas ? pow(max(col, vec3(0.0)), vec3(2.2)) : col, 1.0);
}

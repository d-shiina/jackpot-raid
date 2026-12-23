// 虹 7 だけの見た目（reel_3d.gdshader から、絵柄を読んだ直後に rb7_apply() を 1 回呼ぶ）。見た目だけで、結果にも停止にも関わらない。
// 画像は変えず、元の陰影の上で虹の色相だけを流し、縁を白金に塗り替えて光を走らせる。
// 刻印されたコマの背景と輪郭はマーキングに任せる（ここでは絵柄の中だけを塗る）。光はコマの内側で消え、隣へにじまない。
// 呼ぶ側に必要なもの: sample_strip() / win_scale() / strip_tex / strip_len / aspect / mark_sdf / mark_sdf_range

uniform sampler2D rb7_shape : filter_linear, repeat_disable;   // 縁から内側への距離（RainbowSevenLook が作る）
uniform int rb7_index = -1;                                    // 虹 7 の絵柄番号（負で何もしない）
uniform float rb7_shape_range = 0.25;
uniform vec2 rb7_flow = vec2(0.10, 0.90);                      // 流れる速さ・虹の本数
uniform vec4 rb7_rim = vec4(0.08, 1.12, 0.32, 0.75);           // 縁の幅・明るさ・光の速さ・光の強さ
uniform vec4 rb7_back = vec4(0.35, 0.02, 0.22, 0.50);          // 回転中のにじみ・外の線の太さ・敷く光（停止・回転）
uniform vec2 rb7_win = vec2(1.30, 3.0);                        // 揃ったときの明るさ・光の速さ

vec3 rb7_hue(float h) {
	return clamp(abs(mod(h * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
}

vec4 rb7_info(float s) {
	return texelFetch(strip_tex, ivec2(int(mod(floor(s + 0.5), float(strip_len))), 0), 0);
}

vec4 rb7_tap(float s, float u, float time) {
	float g;
	float dm;
	vec4 c = sample_strip(s, u, 0.0, g, dm);
	vec4 info = rb7_info(s);
	if (int(info.r * 255.0 + 0.5) != rb7_index || c.a < 0.004) {
		return c;
	}
	float size = win_scale(info.g);
	vec2 local = vec2((u - 0.5) * aspect, 0.5 - fract(s + 0.5)) / size + 0.5;
	float depth = texture(rb7_shape, clamp(local, vec2(0.004), vec2(0.996))).r * rb7_shape_range;
	float inner = smoothstep(rb7_rim.x - 0.010, rb7_rim.x + 0.010, depth);
	float gain = mix(1.0, rb7_win.x, info.g);
	// 中: 元の明るさと鮮やかさを残し、色相だけを斜めに流す（石の面の陰影はそのまま見える）
	float v = max(c.r, max(c.g, c.b));
	float sat = v > 0.001 ? (v - min(c.r, min(c.g, c.b))) / v : 0.0;
	vec3 flow = rb7_hue(dot(local, vec2(0.45, 0.80)) * rb7_flow.y - time * rb7_flow.x);
	vec3 body = v * mix(vec3(1.0), flow, sat) * gain;
	// 縁: 白金。明るいところほど白く、暗い輪郭線は残す。光が縁に沿って回る
	float lum = dot(c.rgb, vec3(0.30, 0.59, 0.11));
	vec2 from = local - 0.5;
	float turn = atan(from.y, from.x) / 6.28318 - time * rb7_rim.z * mix(1.0, rb7_win.y, info.g);
	float run = pow(0.5 + 0.5 * cos(turn * 6.28318), 24.0) + 0.6 * pow(0.5 + 0.5 * cos(turn * 6.28318 + 3.14159), 24.0);
	vec3 metal = vec3(0.93, 0.96, 1.0) * pow(lum, 0.85) * rb7_rim.y * gain;
	metal += (vec3(1.0) * 0.7 + 0.3 * flow) * run * rb7_rim.w * smoothstep(0.12, 0.45, lum);
	c.rgb = mix(metal, body, inner);
	return c;
}

// sym を虹 7 の見た目へ差し替える。marked は刻印の度合い、glow は揃って光っている度合い。
void rb7_apply(inout vec4 sym, float s, float u, float smear, float marked, float glow, float time) {
	vec4 info = rb7_info(s);
	if (rb7_index < 0 || int(info.r * 255.0 + 0.5) != rb7_index) {
		return;
	}
	float spin = smoothstep(0.02, 0.10, abs(smear));
	float sm = smear * mix(rb7_back.x, 1.0, marked);           // 刻印のにじみは、マーキングの設定がもう抑えている
	vec4 p = vec4(0.0);
	if (abs(sm) < 0.02) {
		p = rb7_tap(s, u, time);
	} else {
		for (int i = 0; i < 5; i++) {
			vec4 c = rb7_tap(s + (float(i) - 2.0) * 0.2 * sm, u, time);
			p += vec4(c.rgb * c.a, c.a) * 0.2;
		}
		p.rgb = p.a > 0.0001 ? p.rgb / p.a : vec3(0.0);
	}
	// 絵柄の下に敷く、白金の細い線と虹の光
	float size = win_scale(info.g);
	vec2 q = vec2((u - 0.5) * aspect, 0.5 - fract(s + 0.5));
	vec2 local = q / size + 0.5;
	vec2 inside = clamp(local, vec2(0.01), vec2(0.99));
	vec2 cell = vec2(float(rb7_index % atlas_grid.x), float(rb7_index / atlas_grid.x));
	float dist = (texture(mark_sdf, (cell + inside) / vec2(atlas_grid)).r * mark_sdf_range + length(local - inside)) * size;
	float own = (1.0 - marked) * (1.0 - clamp(glow, 0.0, 1.0));
	float room = smoothstep(0.47, 0.36, abs(q.y)) * smoothstep(0.02, 0.10, min(u, 1.0 - u));
	float halo = exp(-dist * 9.0) * mix(rb7_back.z, rb7_back.w, spin) * room * own;
	float line = smoothstep(rb7_back.y + 0.007, rb7_back.y - 0.007, dist) * 0.92 * room * own;
	vec3 light = mix(vec3(1.0), rb7_hue(dot(local, vec2(0.45, 0.80)) * rb7_flow.y - time * rb7_flow.x + 0.08), 0.72);
	vec3 under = mix(light, vec3(0.96, 0.98, 1.0), line);
	float ua = max(halo, line);
	float a = p.a + ua * (1.0 - p.a);
	sym = vec4(a > 0.0001 ? (p.rgb * p.a + under * ua * (1.0 - p.a)) / a : vec3(0.0), a);
}

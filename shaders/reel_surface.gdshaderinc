// リールの帯の素材（ReelFxConfig.surface）。見た目だけ。
//   0 = 無地（D-078 まで）  1 = 石（祭壇と同じ石に顔料）  2 = 古布（色あせた布に染め）  3 = 硝子（液晶と同じ暗い硝子に光る絵柄）
//   4 = 陶板（真鍮の胴に象牙色の陶板を並べ、絵柄を七宝で焼き付ける）
// 遺跡の小物と同じ筆むら（stone_detail.png）を帯に貼り、光は画面に固定する。回っている間は、むらを薄くして絵柄を追いやすくする。
uniform int surface = 0;
uniform int bar_index = -1;
uniform sampler2D surface_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 surface_mean = vec3(0.70, 0.71, 0.73);      // 筆むらの絵の平均色
uniform vec3 surface_color = vec3(0.62, 0.63, 0.57);     // 帯の色
uniform vec4 surface_level = vec4(1.0, 0.45, 0.30, 0.16); // むらの強さ・絵柄にも乗せる割合・円筒の丸み・下からの青緑の照り返し
uniform vec3 surface_bounce = vec3(0.20, 0.72, 0.66);

vec3 surface_detail(float u, float s, float smear) {
	float turns = max(floor(float(strip_len) * 0.24 + 0.5), 1.0) / float(strip_len);   // 配列の終わりと始めで、むらが切れない
	vec3 t = texture(surface_tex, vec2(u * aspect * 0.24, s * turns)).rgb / surface_mean;
	float l = dot(t, vec3(0.333));
	t = mix(vec3(l), t, 0.6);
	float k = surface_level.x * mix(1.0, 0.45, smoothstep(0.02, 0.25, abs(smear)));
	return max(vec3(1.0) + (t - 1.0) * 1.7 * k, vec3(0.0));
}

// 帯: 色 × むら。古布は織り目と、端のほつれた汚れを足す。
vec3 surface_paper(vec3 lit_paper, float u, float s, float dcell, float smear, float light) {
	if (surface == 0) {
		return lit_paper;
	}
	vec3 c = surface_color * surface_detail(u, s, smear) * light;
	float still = 1.0 - smoothstep(0.02, 0.12, abs(smear));
	if (surface == 2) {
		float weave = sin(u * aspect * 260.0) * sin(s * 260.0);
		c *= 1.0 + 0.035 * weave * still;
		c *= 1.0 - 0.16 * smoothstep(0.30, 0.5, abs(u - 0.5));
	} else if (surface == 3) {
		float r = length(vec2((u - 0.5) * 1.1, dcell));
		c += surface_bounce * 0.10 * exp(-r * r * 9.0);   // 絵柄の後ろにだけ、弱い灯り
	}
	return c;
}

// 絵柄: 素材に染み込ませる。硝子では、暗い色の絵柄が沈まないように明るさをそろえる。
vec3 surface_symbol(vec3 c, float u, float s, float smear, int id) {
	if (surface == 0 || surface == 4) {
		return c;
	}
	if (surface == 3) {
		if (id == bar_index) {
			// BAR は黒い札に白い文字なので、硝子の上では明暗を入れ替える（象牙色の札に濃い文字）
			float l = clamp(dot(c, vec3(0.299, 0.587, 0.114)), 0.0, 1.0);
			return mix(vec3(0.90, 0.86, 0.74), vec3(0.03, 0.07, 0.12), smoothstep(0.20, 0.62, l));
		}
		float top = max(c.r, max(c.g, c.b));
		return mix(c, c * (0.92 / max(top, 0.05)), 0.75) + vec3(0.05);
	}
	vec3 d = surface_detail(u, s, smear);
	return c * mix(vec3(1.0), d, surface_level.y) * mix(vec3(1.0), surface_color / 0.78, 0.35);
}

// ---- 硝子のツヤと厚み（surface == 3 だけ）----
// 光はすべて絵柄の後ろか、絵柄の色の中に置く。絵柄の上に膜は掛けない。回っている間は薄くする。
uniform vec4 glass_level = vec4(0.38, 0.60, 0.34, 0.50);  // 映り込み・奥の面へ落ちる色・絵柄のツヤ・左右の厚みの縁
uniform vec3 glass_tint = vec3(0.62, 0.88, 0.92);         // 液晶のガラス（battle_lcd.gdshaderinc の glass_light）と同じ色

float glass_pane(float d, float a, float b) {
	return smoothstep(a - 0.012, a + 0.012, d) * smoothstep(b + 0.012, b - 0.012, d);
}

// 奥の面: 絵柄を通った光が右下へずれて色を落とし、手前の面には左上の窓が斜めに映る（画面に固定）。
vec3 glass_back(vec3 c, float u, float s, float k, float smear) {
	if (surface != 3) {
		return c;
	}
	float calm = 1.0 - smoothstep(0.02, 0.20, abs(smear));
	if (calm > 0.0) {
		float g;
		float dm;
		vec4 cast = sample_strip(s + 0.085, u - 0.075 / aspect, 2.5, g, dm);
		vec3 hue = cast.rgb / max(max(cast.r, max(cast.g, cast.b)), 0.05);
		c = mix(c, c * 0.45 + hue * 0.30, cast.a * glass_level.y * calm);
	}
	float y = clamp((k + 2.0) * 0.25, 0.0, 1.0);      // 窓の上端 0 〜 下端 1
	float d = u * aspect + y * 1.9;
	float panes = glass_pane(d, 0.62, 1.12) + 0.75 * glass_pane(d, 1.18, 1.30) + 0.45 * glass_pane(d, 2.52, 2.80);
	panes *= mix(1.0, 0.30, y);
	c += glass_tint * panes * glass_level.x * mix(0.45, 1.0, calm);
	// 左右の端: 硝子の厚みで光が集まる縦の筋
	float side = min(u, 1.0 - u) * aspect;
	float lip = smoothstep(0.012, 0.0, abs(side - 0.075)) + 0.35 * smoothstep(0.075, 0.0, abs(side - 0.075));
	return c + glass_tint * lip * glass_level.w * mix(1.0, 0.45, y);
}

// 絵柄: 色硝子のツヤ。上の縁が光り、下の縁は濃くなる。色合いは変えない。
vec3 glass_symbol(vec3 c, float a, float u, float s, float smear) {
	if (surface != 3 || abs(smear) > 0.02) {
		return c;
	}
	float g;
	float dm;
	float lit_edge = clamp(a - sample_strip(s + 0.022, u - 0.016 / aspect, 0.0, g, dm).a, 0.0, 1.0);
	float dark_edge = clamp(a - sample_strip(s - 0.024, u + 0.016 / aspect, 0.0, g, dm).a, 0.0, 1.0);
	c *= 1.0 + glass_level.z * 0.55 * smoothstep(-0.30, 0.35, fract(s + 0.5) - 0.5) - glass_level.z * 0.25;
	c *= 1.0 - dark_edge * glass_level.z;
	return mix(c, vec3(1.0), lit_edge * glass_level.z * 1.2);
}

// ---- 陶板（surface == 4 だけ）----
uniform vec4 tile_shape = vec4(0.170, 0.028, 0.055, 0.050);   // 左右に見せる真鍮の幅・上下の目地の半分・角の丸み・縁の丸み（コマの高さに対する比）
uniform vec4 tile_level = vec4(0.20, 0.30, 0.75, 0.24);       // 釉薬のツヤ・貫入（細かいひび）・絵柄を囲む金属の線・七宝の厚み
uniform vec3 tile_brass = vec3(0.62, 0.43, 0.19);

// 貫入: 釉薬の細かいひび。いちばん近い 2 点からの距離の差で線を引く
float tile_craze(vec2 p) {
	vec2 cell = floor(p);
	float d1 = 9.0;
	float d2 = 9.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = cell + vec2(float(x), float(y));
			vec2 h = fract(sin(vec2(dot(c, vec2(127.1, 311.7)), dot(c, vec2(269.5, 183.3)))) * 43758.5453);
			float d = length(c + h - p);
			d2 = d < d1 ? d1 : min(d2, d);
			d1 = min(d1, d);
		}
	}
	return smoothstep(0.045, 0.0, d2 - d1);
}

// 帯: 真鍮の胴の上に、角の丸い陶板を 1 コマに 1 枚。目地は光らせない（コマの境目を光らせない決まり）。
vec3 tile_paper(vec3 c, float u, float s, float k, float dcell, float smear, float light, int id) {
	if (surface != 4) {
		return c;
	}
	float calm = 1.0 - smoothstep(0.02, 0.20, abs(smear));
	vec2 q = vec2((u - 0.5) * aspect, dcell);
	vec2 h = vec2(aspect * 0.5 - tile_shape.x, 0.5 - tile_shape.y);
	vec2 b = abs(q) - h + tile_shape.z;
	float box = length(max(b, vec2(0.0))) + min(max(b.x, b.y), 0.0) - tile_shape.z;   // 陶板の縁からの距離（内側が負）
	// 胴: 使い込んだ真鍮。左右の帯は縦に丸く、筋が細く光る
	vec3 grain = surface_detail(u * 2.0, s, smear);
	float side = (aspect * 0.5 - abs(q.x)) / tile_shape.x;
	vec3 brass = tile_brass * grain * light * (0.62 + 0.75 * exp(-pow((side - 0.45) * 3.2, 2.0)));
	brass *= mix(0.55, 1.0, smoothstep(0.0, 0.022, box));   // 陶板の際は影
	// 陶板: 1 枚ごとに焼き色が少し違う
	float idx = mod(floor(s + 0.5), float(strip_len));
	float tone = fract(sin(idx * 12.9898) * 43758.5453) - 0.5;
	vec3 clay = surface_color * (1.0 + (surface_detail(u, s, smear) - 1.0) * 0.45) * (1.0 + 0.05 * tone * calm) * light;
	clay *= 1.0 - tile_level.y * 0.30 * calm * tile_craze(vec2(q.x, dcell + idx) * 9.0);
	// 縁は釉薬が薄く、内側へ丸く落ちる。上の縁は光を受け、下の縁は影
	float rim = smoothstep(-tile_shape.w, 0.0, box);
	clay *= mix(vec3(1.0), vec3(0.86, 0.76, 0.60), rim * 0.55);
	clay *= 1.0 + rim * 0.16 * sign(q.y) * smoothstep(0.30, 0.46, abs(q.y));
	// 釉薬のツヤ: ふくらんだ面の上寄りに 1 つ。円筒が回ると位置がずれる
	float at = dcell - 0.27 + k * 0.05;
	float gloss = exp(-at * at * 160.0) * smoothstep(h.x, h.x - 0.35, abs(q.x));
	clay += vec3(1.0, 0.98, 0.92) * gloss * tile_level.x * calm * light;
	// 七宝の仕切り: 絵柄を囲む細い金属の線と、まわりのわずかなくぼみ
	if (calm > 0.0 && id != rainbow_index) {
		vec2 local = vec2(q.x, -dcell) / symbol_scale + 0.5;
		vec2 inside = clamp(local, vec2(0.01), vec2(0.99));
		vec2 cell = vec2(float(id % atlas_grid.x), float(id / atlas_grid.x));
		float dist = (texture(mark_sdf, (cell + inside) / vec2(atlas_grid)).r * mark_sdf_range + length(local - inside)) * symbol_scale;
		clay *= 1.0 - 0.18 * exp(-dist * 34.0) * calm;
		clay = mix(clay, tile_brass * 0.95 * light, smoothstep(0.013, 0.006, dist) * tile_level.z * calm);
	}
	return mix(clay, brass, smoothstep(-0.006, 0.006, box));
}

// 絵柄: 七宝。くぼみに盛った釉薬なので、上の縁に影が落ち、下寄りがわずかに明るい。
vec3 tile_symbol(vec3 c, float a, float u, float s, float smear) {
	if (surface != 4 || abs(smear) > 0.02) {
		return c;
	}
	float g;
	float dm;
	float under = clamp(a - sample_strip(s + 0.020, u - 0.012 / aspect, 0.0, g, dm).a, 0.0, 1.0);
	float over = clamp(a - sample_strip(s - 0.018, u + 0.012 / aspect, 0.0, g, dm).a, 0.0, 1.0);
	float d = fract(s + 0.5) - 0.5;
	c *= 1.0 + tile_level.w * (0.5 * exp(-pow((d - 0.14) * 7.0, 2.0)) + 0.10);
	c *= 1.0 - under * tile_level.w * 1.6;
	return mix(c, vec3(1.0, 0.97, 0.90), over * tile_level.w * 1.3);
}

// 円筒の丸み（画面に固定）。上から差す光で上がわずかに明るく、下は祭壇の青緑の光を受ける。
vec3 surface_shade(vec3 c, float k, float u) {
	if (surface == 0) {
		return c;
	}
	float y = clamp(k * 0.5, -1.0, 1.0);
	float round_dark = surface_level.z * y * y;
	c *= 1.0 - round_dark;
	c *= 1.0 - 0.10 * pow(abs(u * 2.0 - 1.0), 3.0);
	return c + c * surface_bounce * surface_level.w * smoothstep(0.1, 1.0, y) * 1.6;
}

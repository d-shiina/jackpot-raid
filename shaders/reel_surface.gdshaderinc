// リールの帯の素材（ReelFxConfig.surface）。見た目だけ。
//   0 = 無地（D-078 まで）  1 = 石（祭壇と同じ石に顔料）  2 = 古布（色あせた布に染め）  3 = 硝子（液晶と同じ暗い硝子に光る絵柄）
//   4 = 陶板（真鍮の胴に象牙色の陶板を並べ、絵柄を七宝で焼き付ける）
//   5 = 生成りの石（丸い大きな石を積む）  6 = 深緑の石板（生成りの石の縁に深緑の面）  7 = 風彫りの石（継ぎ目のない石の胴に風の彫り）
//   5〜7 は手描き風の塗り: 細かい粒やツヤを使わず、大きな色の面と、縁の面取りだけで見せる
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
	if (surface == 0 || surface == 4 || surface == 5 || surface == 7) {
		return c;
	}
	if (surface == 3 || surface == 6) {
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
		vec2 local = art_uv(vec2(q.x, -dcell), symbol_scale);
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

// ---- 手描き風の石（surface 5〜7）----
uniform vec4 stone_shape = vec4(0.135, 0.024, 0.130, 0.082);  // 左右の余白・継ぎ目の半分・角の丸み・面取りの幅（コマの高さに対する比）
uniform vec4 stone_level = vec4(0.10, 0.27, 0.42, 0.40);      // 塗りむら・面取りの明暗・下と右の寒色の陰・絵柄の彫りの深さ
uniform vec3 stone_seam = vec3(0.105, 0.185, 0.175);          // 継ぎ目の影（黒でなく深い青緑）
uniform vec3 stone_moss = vec3(0.30, 0.38, 0.17);
uniform vec3 stone_cool = vec3(0.66, 0.84, 0.86);             // 陰は寒色へ寄せる
uniform vec3 stone_panel = vec3(0.075, 0.175, 0.170);         // 深緑の面
uniform vec3 stone_carve = vec3(0.30, 0.60, 0.54);            // 彫りに残る青緑（光らせない）

float paint_hash(vec2 c) {
	return fract(sin(dot(c, vec2(127.1, 311.7))) * 43758.5453);
}

// なめらかな濃淡。縦は配列の長さで繰り返すので、終わりと始めで切れない
float paint_noise(vec2 p, float wrap) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	float y0 = mod(i.y, wrap);
	float y1 = mod(i.y + 1.0, wrap);
	return mix(mix(paint_hash(vec2(i.x, y0)), paint_hash(vec2(i.x + 1.0, y0)), f.x),
			mix(paint_hash(vec2(i.x, y1)), paint_hash(vec2(i.x + 1.0, y1)), f.x), f.y);
}

// 筆の面: 3 段の色の面に分ける。-1 暗い 〜 1 明るい
float paint_planes(float x, float s) {
	float n = float(strip_len);
	float v = 0.68 * paint_noise(vec2(x * 1.2, s), n) + 0.32 * paint_noise(vec2(x * 4.0 + 9.0, s * 5.0), n * 5.0);
	return smoothstep(0.30, 0.42, v) + smoothstep(0.56, 0.68, v) - 1.0;
}

float round_box(vec2 q, vec2 h, float r) {
	vec2 b = abs(q) - h + r;
	return length(max(b, vec2(0.0))) + min(max(b.x, b.y), 0.0) - r;
}

// 面取りの向きの明るさ: 上と左が明るく、下と右が暗い（+1 〜 -1）
float facet_light(vec2 q, vec2 h, float r) {
	vec2 b = abs(q) - h + r;
	vec2 d = b.x > 0.0 && b.y > 0.0 ? normalize(b) : (b.x > b.y ? vec2(1.0, 0.0) : vec2(0.0, 1.0));
	return dot(d * sign(q), vec2(-0.45, 0.89));
}

vec3 stone_paper(vec3 c, float u, float s, float dcell, float smear, float light) {
	if (surface < 5) {
		return c;
	}
	float calm = 1.0 - smoothstep(0.02, 0.20, abs(smear));
	float n = float(strip_len);
	float idx = mod(floor(s + 0.5), n);
	vec2 q = vec2((u - 0.5) * aspect, dcell);
	float planes = paint_planes(q.x, s) * mix(0.4, 1.0, calm);
	vec3 rock = surface_color * (1.0 + planes * stone_level.x * 0.5);
	rock *= mix(vec3(1.0), stone_cool, clamp(-planes, 0.0, 1.0) * 0.12);
	vec3 col;
	if (surface == 7) {
		// 継ぎ目のない胴。左右に深緑の帯を彫り、風の線を流す
		float edge = aspect * 0.5 - abs(q.x);
		float band = smoothstep(0.350, 0.338, edge);
		float lip = smoothstep(0.390, 0.378, edge) - band;
		float wave = sin(s * 6.28318) * 0.030;
		float line = smoothstep(0.016, 0.009, abs(edge - 0.255 - wave)) + 0.6 * smoothstep(0.011, 0.005, abs(edge - 0.195 - wave));
		vec3 inlay = mix(stone_panel * (1.0 + planes * 0.12), stone_carve, clamp(line, 0.0, 1.0) * 0.75);
		col = mix(rock * (1.0 + lip * stone_level.y * (q.x < 0.0 ? 0.7 : -0.8)), inlay, band);
		// コマの境目: 浅い彫り。上に影、下に光を受ける縁
		float at = abs(dcell) - 0.5;
		float groove = smoothstep(-0.016, -0.008, at) * (1.0 - band);
		float under = smoothstep(-0.036, -0.026, dcell - 0.5) * (1.0 - groove) * (1.0 - band);
		col = mix(col, rock * vec3(0.62, 0.70, 0.70), groove * 0.55);
		col *= 1.0 + under * 0.10;
		return col * light;
	}
	// 1 コマに 1 つの石。輪郭をわずかに揺らし、機械で切った形にしない
	vec2 h = vec2(aspect * 0.5 - stone_shape.x, 0.5 - stone_shape.y);
	float wobble = (paint_noise(vec2(q.x * 3.0, s * 4.0), n * 4.0) - 0.5) * 0.022;
	float box = round_box(q, h, stone_shape.z) + wobble;
	float tone = paint_hash(vec2(idx, 7.0)) - 0.5;
	rock *= 1.0 + tone * 0.09 * calm;
	float bevel = smoothstep(-stone_shape.w - 0.006, -stone_shape.w + 0.006, box);
	float face = facet_light(q, h, stone_shape.z);
	vec3 lit_face = rock * (1.0 + stone_level.y * max(face, 0.0));
	vec3 dark_face = rock * mix(vec3(1.0), stone_cool * (1.0 - stone_level.z * 0.6), max(-face, 0.0));
	col = mix(rock, face > 0.0 ? lit_face : dark_face, bevel);
	if (surface == 6) {
		vec2 ph = h - vec2(0.105, 0.052);
		float inner = round_box(q, ph, 0.085) + wobble * 0.5;
		float inside = smoothstep(0.005, -0.005, inner);
		vec3 deep = stone_panel * (1.0 + planes * 0.16);
		float wall = smoothstep(-0.030, -0.022, inner);
		deep *= 1.0 - 0.45 * wall * max(facet_light(q, ph, 0.085), 0.0);     // 彫り込みの上の壁は影
		col = mix(col, deep, inside);
	}
	float moss = smoothstep(0.56, 0.62, paint_noise(vec2(q.x * 4.0 + 3.0, s * 3.0), n * 3.0));
	vec3 seam = mix(stone_seam, stone_moss, moss * 0.75);
	col = mix(col, seam, smoothstep(-0.006, 0.006, box));
	return col * light;
}

// 絵柄: 石に浅く彫って色を入れた面。上の縁に影、下の縁の石が光を受ける。ツヤは付けない。
void stone_symbol(inout vec3 paper, inout vec3 c, float a, float u, float s, float smear, bool plain) {
	if (surface < 5 || abs(smear) > 0.02 || !plain) {
		return;
	}
	float g;
	float dm;
	float up = sample_strip(s + 0.024, u - 0.010 / aspect, 0.0, g, dm).a;
	float cut = clamp(a - up, 0.0, 1.0);
	float ledge = clamp(up - a, 0.0, 1.0);
	float d = fract(s + 0.5) - 0.5;
	float planes = paint_planes((u - 0.5) * aspect, s);
	c *= 1.0 + 0.09 * planes + 0.10 * smoothstep(-0.10, 0.05, d) - 0.05;   // 上半分をひと塗り明るく
	c *= mix(vec3(1.0), stone_cool * 0.62, cut * stone_level.w * 1.6);
	paper *= 1.0 + ledge * stone_level.w * (surface == 6 ? 1.2 : 0.55);
}

// 円筒の丸み（画面に固定）。上から差す光で上がわずかに明るく、下は祭壇の青緑の光を受ける。
vec3 surface_shade(vec3 c, float k, float u) {
	if (surface == 0) {
		return c;
	}
	float y = clamp(k * 0.5, -1.0, 1.0);
	if (surface >= 5) {
		// 塗りの陰: 下と上の端を、境目の見える寒色の面で落とす
		float bend = 0.05 * sin(u * 7.0 + 0.6);
		float low = 0.5 * smoothstep(0.40, 0.56, y + bend) + 0.5 * smoothstep(0.74, 0.86, y + bend);
		float high = smoothstep(-0.72, -0.86, y + bend);
		c *= mix(vec3(1.0), stone_cool * 0.88, clamp(low * surface_level.z * 2.2 + high * surface_level.z * 1.2, 0.0, 1.0));
		c *= mix(vec3(1.0), stone_cool, smoothstep(0.60, 1.0, u) * 0.30);
		return c + c * surface_bounce * surface_level.w * smoothstep(0.55, 1.0, y);
	}
	float round_dark = surface_level.z * y * y;
	c *= 1.0 - round_dark;
	c *= 1.0 - 0.10 * pow(abs(u * 2.0 - 1.0), 3.0);
	return c + c * surface_bounce * surface_level.w * smoothstep(0.1, 1.0, y) * 1.6;
}

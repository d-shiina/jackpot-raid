shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// 3D 円筒リールの表面。円筒のメッシュ自体が回転し、このシェーダーは帯の絵柄を貼る。
// UV.x = 幅方向（0..1）、UV.y = 円周方向（0..1 で一周 = strip_len コマ）。
// 内側から照らされている想定なのでライトは受けず、陰影は自前で付ける（目押しの視認性を一定に保つため）。

uniform int rainbow_index = -1;
uniform sampler2D symbol_atlas : filter_linear_mipmap, repeat_disable;
// R: 絵柄番号/255, G: 発光量, B: 減光量, A: マーキングの対象なら 1
uniform sampler2D strip_tex : filter_nearest, repeat_disable;
uniform int strip_len = 21;
uniform int drum_len = 21;          // 円筒1周ぶんのコマ数（strip_len と違ってもよい）
uniform ivec2 atlas_grid = ivec2(3, 3);

uniform float pos = 0.0;            // いま正面（中段）にあるコマ位置
uniform float velocity = 0.0;       // コマ/秒
uniform float blur_strength = 0.45; // 0 で無効
uniform float symbol_scale = 0.95;
uniform float symbol_wide = 1.0;     // 絵柄の横の引き伸ばし
uniform float aspect = 2.0;         // リール幅 / コマの高さ
uniform vec3 paper_color = vec3(0.93, 0.88, 0.76);
uniform sampler2D paper_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 paper_tex_mean = vec3(0.97, 0.885, 0.76);
uniform float paper_gain = 1.0;      // 紙の明るさの補正
uniform float paper_tex_mix = 0.0;  // 1 で紙の質感テクスチャを使う
uniform vec3 backlight_color = vec3(1.0, 0.93, 0.78);
uniform vec3 backlight = vec3(1.0, 1.0, 1.0); // 上段・中段・下段
uniform float backlight_strength = 1.0;
uniform float symbol_light = 0.92;             // 刻印していない絵柄の明るさ（帯の明るさにそろえる）
uniform float lamp_power = 1.0;                   // 灯り全体（0 で消灯。祝福演出の暗転用）
uniform float hdr_boost = 1.5;
uniform float time_sec = 0.0;
// ---- 石板 ----
uniform float stone = 0.0;          // 1 で石板の見た目（面取りの陰影・刻印）
uniform float slab_gap = 0.05;      // コマの高さに対する比
uniform float slab_bevel = 0.06;
uniform float rim_uv = 0.05;        // 左右の縁（UV.x）
uniform float engrave = 0.45;
// 強化（行 1: RGB = 系統の色、A = 強化値/3）
uniform sampler2D upgrade_tex : filter_nearest, repeat_disable;

// ---- マーキング（docs/SYMBOL_MARKING.md。見た目だけ）----
// 見せ方は 3 通り（mark_style。設定ですぐ切り替わる）。どれもコマの内側だけに描き、隣のコマへも窓の枠へもにじまない。回転中もぼかさない。
//   0 = A 金の光: コマの後ろから金色の灯りが入り、枠が光る。対象外は回転中だけ少し暗くする（既定。D-078）
//   1 = B 輪郭: 帯はふだんのまま、絵柄の輪郭だけを白金色に光らせる
//   2 = C 背景の反転: 対象のコマの背景だけを濃紺にし、絵柄の輪郭を白金色に光らせる
// 位置の情報（k = 判定ラインからの距離）は使わない。どの段を通っても同じ強さで光る。
uniform int mark_style = 0;
uniform vec3 mark_plate = vec3(0.063, 0.125, 0.239);         // C の背景（#10203D）
uniform vec3 mark_platinum = vec3(1.0, 0.97, 0.87);          // B・C の輪郭
uniform vec4 mark_line = vec4(0.030, 0.55, 15.0, 0.030);     // B・C の輪郭の太さ・外へ薄れる光の強さと速さ・B の締め線の太さ
uniform sampler2D mark_sdf : filter_linear, repeat_disable;   // 絵柄の形からの距離（SymbolAtlas.distance_texture）
uniform float mark_sdf_range = 0.25;
uniform float mark_mix = 0.0;        // 0 = マーキングなし
uniform float mark_breath = 1.0;     // 停止中の呼吸（回転中は 1 で一定）
uniform vec3 mark_color = vec3(1.0, 0.76, 0.22);
uniform vec3 mark_ink = vec3(0.30, 0.17, 0.04);
uniform vec4 mark_width = vec4(0.016, 0.010, 0.040, 0.016);  // 輪郭・締め線・枠・コマの端から枠までの隙間
uniform vec4 mark_level = vec4(1.0, 0.45, 0.34, 1.0);        // 枠と輪郭・枠の内側の光・背景の染まり・左右のくさび
uniform vec3 mark_back = vec3(1.0, 0.80, 0.36);              // 対象のコマの背景の色
uniform vec3 mark_core = vec3(1.0, 0.97, 0.80);              // 灯りの中心の色（A）
uniform float mark_spin = 0.0;                               // 回っている度合い（0 停止 〜 1 回転中）
uniform float mark_symbol_gain = 1.12;
uniform vec2 mark_other = vec2(0.80, 0.85);                  // 対象外の明るさ・鮮やかさ
uniform float mark_blur = 0.0;
// 目で追う補助（data/aim_assist.tres。回転中だけ）: 判定ラインへ近づくほど、x くさびが絵柄へ寄る量・y 明るさの伸び、z 残像の濃さ・w 残像の長さ
uniform vec4 aim_assist = vec4(0.0);

// ---- 円筒の明るさ（中段がいちばん明るく、3 段の外の半コマは自然に暗い。半コマは有効ラインにも縦役にも入らない）----
uniform vec3 drum_shade = vec3(0.07, 0.10, 0.10);            // 全体の丸み・窓の上下の端の落ち込み・左右の端の接触影
uniform float cell_line = 0.07;                              // コマの境目の細い線（光らせない）

// ---- PERFECT で止まったコマ。光の輪が絵柄へ集まり、輪郭が鋭く光って消える ----
uniform float snap_cell = -1.0;                              // 配列上の位置（-1 で無し）
uniform float snap_t = 1.0;                                  // 0 停止の瞬間 〜 1 消えきる
uniform float snap_level = 1.0;
uniform vec3 snap_color = vec3(1.0, 0.95, 0.80);

// ---- 役が揃ったコマ（data/win_line.tres）。発光量 G が 0 から 1 へ上がる途中で点火の閃光が出る ----
uniform vec3 win_colors[32];
uniform vec3 win_level = vec3(0.88, 0.60, 0.80);   // 背景を暗く落とす量・放射する光・点火の閃光
uniform float win_flash_on = 1.0;

const int BLUR_TAPS = 12;

// 点火の瞬間に絵柄が少し膨らみ、光りきったあともわずかに大きい
float win_scale(float g) {
	return symbol_scale * (1.0 + 0.44 * g * (1.0 - g) + 0.03 * g);
}

// コマの中心からの位置（コマの高さ = 1、+ が下）を、絵柄の画像の上の位置（0..1）へ直す
vec2 art_uv(vec2 q, float size) {
	return q / (size * vec2(symbol_wide, 1.0)) + 0.5;
}

float mark_flag(float s) {
	return texelFetch(strip_tex, ivec2(int(mod(floor(s + 0.5), float(strip_len))), 0), 0).a;
}

// x: 絵柄の輪郭, y: 締め線, z: 枠と四隅, w: 枠の内側の光
vec4 mark_layers(float s, float u, float near) {
	if (mark_flag(s) < 0.5) {
		return vec4(0.0);
	}
	float sc = s + 0.5;
	int sym = int(texelFetch(strip_tex, ivec2(int(mod(floor(sc), float(strip_len))), 0), 0).r * 255.0 + 0.5);
	vec2 q = vec2((u - 0.5) * aspect, 0.5 - fract(sc));   // コマの中心からの位置（コマの高さ = 1、+ が下）
	vec2 local = art_uv(q, symbol_scale);
	vec2 inside = clamp(local, vec2(0.01), vec2(0.99));
	vec2 cell = vec2(float(sym % atlas_grid.x), float(sym / atlas_grid.x));
	float dist = texture(mark_sdf, (cell + inside) / vec2(atlas_grid)).r * mark_sdf_range * symbol_scale;
	dist += length(local - inside) * symbol_scale;
	const float AA = 0.007;
	if (mark_style > 0) {
		float edge = smoothstep(mark_line.x + AA, mark_line.x - AA, dist);
		float rim = smoothstep(mark_line.x + mark_line.w + AA, mark_line.x + mark_line.w - AA, dist);
		float halo = exp(-max(dist - mark_line.x, 0.0) * mark_line.z) * mark_line.y;
		// 光はコマの端の手前で消す（隣のコマへ漏らさない）
		vec2 room = vec2(aspect * 0.5, 0.5) - abs(q);
		return vec4(edge, rim, 0.0, halo * smoothstep(0.0, 0.12, min(room.x, room.y)));
	}
	float w = mark_width.x;
	float line = smoothstep(w + AA, w - AA, dist);
	float ink = smoothstep(w + mark_width.y + AA, w + mark_width.y - AA, dist);
	// 枠: 角の丸い四角。コマの内側に収め、間の影の線を挟むので、隣り合っても 1 コマずつ見分けられる
	float t = mark_width.z * 0.5;
	vec2 h = vec2(aspect * (0.5 - rim_uv), 0.5 - slab_gap * 0.5) - mark_width.w - t;
	const float ROUND = 0.05;
	vec2 b = abs(q) - h + ROUND;
	float box = length(max(b, vec2(0.0))) + min(max(b.x, b.y), 0.0) - ROUND;
	// 左右のくさび（色に頼らない目印）。コマの中心の高さを内向きに指すので、照準の矢印と重なった瞬間が中心
	vec2 e = vec2(h.x - abs(q.x), abs(q.y));
	e.x -= near * aim_assist.x;
	float gem = max((e.x + e.y * 1.25 - 0.200) * 0.62, -e.x);
	float frame = smoothstep(t + AA, t - AA, abs(box));
	ink = max(ink, smoothstep(mark_width.y + AA, mark_width.y - AA, abs(box) - t));
	ink = max(ink, smoothstep(AA, -AA, gem) * mark_level.w);   // くさびは濃い色で塗る（金の背景の上で見分けられるように）
	float inner = box < 0.0 ? exp(box * 13.0) : 0.0;
	return vec4(line, ink, frame, inner);
}

vec4 sample_strip(float s, float u, float lod, out float glow, out float dim) {
	float n = float(strip_len);
	float sc = s + 0.5;
	float idx = mod(floor(sc), n);
	float d = fract(sc) - 0.5;
	vec4 info = texelFetch(strip_tex, ivec2(int(idx), 0), 0);
	glow = info.g;
	dim = info.b;
	int sym = int(info.r * 255.0 + 0.5);
	float size = win_scale(info.g);
	vec2 local = art_uv(vec2((u - 0.5) * aspect, -d), size);
	if (local.x < 0.0 || local.x > 1.0 || local.y < 0.0 || local.y > 1.0) {
		return vec4(0.0);
	}
	vec2 grid = vec2(atlas_grid);
	vec2 cell = vec2(float(sym % atlas_grid.x), float(sym / atlas_grid.x));
	local = clamp(local, vec2(0.012), vec2(0.988));
	return textureLod(symbol_atlas, (cell + local) / grid, lod);
}

#include "rainbow_seven.gdshaderinc"
#include "reel_surface.gdshaderinc"

// 窓（上下の端）の外と裏側は描かない。枠を細くして、リールのまわりに戦闘を見せるため（Reel3D が毎コマ渡す）。
uniform vec3 clip_origin = vec3(0.0);
uniform vec3 clip_up = vec3(0.0, 1.0, 0.0);
uniform float clip_half = 0.0;      // 0 で切らない
varying vec3 clip_pos;

void vertex() {
	clip_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (clip_half > 0.0 && abs(dot(clip_pos - clip_origin, clip_up)) > clip_half) {
		discard;
	}
	float n = float(drum_len);
	// 正面から見て何コマ下にあるか（-n/2 .. n/2）。円筒の向きと UV から求める
	float k = pos - UV.y * n;
	k = mod(k + n * 0.5, n) - n * 0.5;
	// 配列上の位置。正面のコマを基準に数えるので、円筒1周のコマ数が配列と違っても合う
	float s = pos - k;

	int visible_id = int(texelFetch(strip_tex, ivec2(int(mod(floor(s + 0.5), float(strip_len))), 0), 0).r * 255.0 + 0.5);
	bool rainbow = visible_id == rainbow_index;
	float smear = velocity * blur_strength / 60.0;
	float marked = mark_mix > 0.0 ? mark_flag(s) * mark_mix : 0.0;
	smear *= rainbow ? 0.16 : mix(1.0, mark_blur, marked);   // 対象の絵柄だけ、にじみを抑える（光が帯状に伸びないように）
	// 判定ラインへの近さ（コマごとに 1 つの値。窓の端 = 0、中心 = 1）
	float near = mark_spin * clamp(1.0 - abs(pos - floor(s + 0.5) - float(strip_len) * round((pos - floor(s + 0.5)) / float(strip_len))) * 0.5, 0.0, 1.0);
	vec4 mark = vec4(0.0);
	vec4 sym = vec4(0.0);
	float glow = 0.0;
	float dim = 0.0;
	if (abs(smear) < 0.02) {
		sym = sample_strip(s, UV.x, 0.0, glow, dim);
		if (marked > 0.0) {
			mark = mark_layers(s, UV.x, near);
		}
	} else {
		float g;
		float dm;
		float wsum = 0.0;
		for (int i = 0; i < BLUR_TAPS; i++) {
			float f = (float(i) + 0.5) / float(BLUR_TAPS) - 0.5;
			float w = 1.0 - abs(f) * 0.6;
			if (marked <= 0.0 && mark_mix > 0.0) {
				w *= 1.0 - 0.999 * mark_flag(s + f * smear);   // 対象の絵柄を、隣のコマへにじませない
			}
			vec4 c = sample_strip(s + f * smear, UV.x, 0.0, g, dm);
			sym += vec4(c.rgb * c.a, c.a) * w;
			glow += g * w;
			dim += dm * w;
			wsum += w;
			if (marked > 0.0) {
				mark += mark_layers(s + f * smear, UV.x, near) * w;
			}
		}
		sym /= wsum;
		glow /= wsum;
		dim /= wsum;
		mark /= wsum;
		sym.rgb = sym.a > 0.0001 ? sym.rgb / sym.a : vec3(0.0);
	}

	rb7_apply(sym, s, UV.x, smear, marked, glow, time_sec);   // 虹 7 だけの見た目（虹の流れ・白金の縁）

	// バックライト（上・中・下で独立）
	float w_top = smoothstep(-0.25, -0.75, k);
	float w_bot = smoothstep(0.25, 0.75, k);
	float w_mid = 1.0 - w_top - w_bot;
	float lamp = backlight.x * w_top + backlight.y * w_mid + backlight.z * w_bot;
	float lamp_shape = 1.0 - 0.09 * pow(abs(UV.x * 2.0 - 1.0), 2.4);
	float lit = mix(0.26, 1.0, clamp(lamp, 0.0, 1.0)) + max(lamp - 1.0, 0.0) * 0.6;
	vec3 paper = paper_color * mix(vec3(0.5, 0.56, 0.56), backlight_color, clamp(lamp, 0.0, 1.0));
	if (paper_tex_mix > 0.0) {
		vec2 pq = abs(fract(vec2(UV.x * 0.35, UV.y * 2.5)) * 2.0 - 1.0);
		// 絵の平均色で割って、紙の色は paper_color で決め、質感（むら・繊維）だけをもらう
		vec3 detail = clamp(texture(paper_tex, pq).rgb / paper_tex_mean, 0.0, 1.06);
		paper = mix(paper, paper * detail, paper_tex_mix);
	}
	paper *= lit * lamp_shape * backlight_strength * paper_gain;
	float grain = fract(sin(dot(floor(vec2(UV.x * 80.0, s * 36.0)), vec2(12.9898, 78.233))) * 43758.5453);
	paper *= stone > 0.5 ? 0.97 + 0.03 * grain : 1.0;
	if (stone > 0.5) {
		// 石の粒: 配列上の位置に固定した細かい斑点と、ゆるいむら
		float speck = fract(sin(dot(floor(vec2(UV.x * 150.0, s * 70.0)), vec2(39.3468, 11.135))) * 24634.6345);
		float cloud = sin(UV.x * 9.0 + s * 4.1) * sin(s * 7.3 - UV.x * 5.0);
		paper *= 0.95 + 0.05 * cloud - 0.10 * step(0.93, speck);
	}

	float dcell = fract(s + 0.5) - 0.5;   // コマの中での縦位置（+ が上）
	vec4 up = texelFetch(upgrade_tex, ivec2(int(mod(floor(s + 0.5), float(strip_len))), 0), 0);
	int up_code = int(up.a * 15.0 + 0.5);   // 強化 0〜3 ＋ 進化の段階 × 4
	float level = float(up_code % 4);
	int evo = up_code / 4;
	float still = step(abs(smear), 0.02);
	float carve_dark = 0.0;
	float carve_light = 0.0;
	paper = surface_paper(paper, UV.x, s, dcell, smear, lit * lamp_shape);
	paper = glass_back(paper, UV.x, s, k, smear);
	paper = tile_paper(paper, UV.x, s, k, dcell, smear, lit * lamp_shape, visible_id);
	paper = stone_paper(paper, UV.x, s, dcell, smear, lit * lamp_shape);
	if (stone < 0.5 && surface < 4) {
		paper *= 1.0 - cell_line * smoothstep(0.488, 0.496, abs(dcell));
	}
	if (stone > 0.5) {
		// 面取り: 境目は薄い影にとどめる。縁を明るくすると、マーキングの枠と紛れる
		float half_h = 0.5 - slab_gap * 0.5;
		float top = smoothstep(half_h - slab_bevel, half_h, dcell);
		float bot = smoothstep(half_h - slab_bevel, half_h, -dcell);
		float sx = slab_bevel * 0.5 / max(aspect, 0.001) + rim_uv;
		float left = smoothstep(sx + 0.03, sx, UV.x);
		float right = smoothstep(1.0 - sx - 0.03, 1.0 - sx, UV.x);
		paper *= 1.0 + 0.03 * top - 0.14 * bot - 0.10 * left - 0.10 * right;
		// 刻印: 絵柄の上の内縁に影、下の外縁に光（止まっているときだけ。回転中は省く）
		if (still > 0.5 && engrave > 0.0) {
			float g3;
			float d3;
			float e = 0.022;
			float a_up = sample_strip(s + e, UV.x, 0.0, g3, d3).a;
			float a_dn = sample_strip(s - e, UV.x, 0.0, g3, d3).a;
			carve_dark = clamp(sym.a - a_up, 0.0, 1.0) * engrave;
			carve_light = clamp(a_up - sym.a, 0.0, 1.0) * engrave;
		}
	}

	vec3 sym_lit = sym.rgb * (0.42 + 0.58 * lit * lamp_shape);
	if (stone > 0.5) {
		// 石に染み込んだ顔料: 少し石の色へ寄せる（色の識別は保つ）
		sym_lit = mix(sym_lit, sym_lit * paper * 1.25, 0.22);
	}
	if (!rainbow) {
		sym_lit = mix(tile_symbol(glass_symbol(surface_symbol(sym_lit, UV.x, s, smear, visible_id), sym.a, UV.x, s, smear), sym.a, UV.x, s, smear), sym_lit, mark_style == 0 ? marked : 0.0);   // 金の灯りの上では、いつもの色のまま
	}
	stone_symbol(paper, sym_lit, sym.a, UV.x, s, smear, !rainbow && !(mark_style == 0 && marked > 0.0));
	sym_lit *= mix(symbol_light, mark_symbol_gain, marked);
	if (marked > 0.0 && mark_style == 2) {
		paper = mix(paper, mark_plate * (0.80 + 0.20 * lit), marked);
		paper += mark_platinum * vec3(0.42, 0.62, 1.0) * mark.w * 0.55 * mark_breath * marked;   // 絵柄の後ろの淡い光
	} else if (marked > 0.0 && mark_style == 0) {
		// 対象のコマの後ろに灯りが入る: 絵柄のまわりは白に近い金、コマの端へ向かって濃い金（絵柄は染めない）
		vec2 q = vec2((UV.x - 0.5) * aspect, dcell);
		float core = exp(-dot(q * vec2(0.75, 1.25), q * vec2(0.75, 1.25)) * 5.5) * mark_level.y;
		float tint = clamp(mark_level.z + mark.w * 0.3, 0.0, 1.0) * marked;
		// 補助: 遠いうちは少し沈んだ金、ラインに近づくほど白に近い金
		float dim_far = 1.0 - 0.30 * step(0.001, aim_assist.y) * mark_spin * (1.0 - near);
		paper = mix(paper, mix(mark_back, mark_core, clamp(core + near * near * aim_assist.y, 0.0, 1.0)) * mix(0.90, 1.0, mark_breath) * dim_far, tint);
	}
	vec3 col = mix(paper, sym_lit, sym.a);
	col *= 1.0 - carve_dark * 0.55;
	col += vec3(1.0, 0.97, 0.90) * carve_light * 0.22 * lit;
	// 強化の発光（絵柄の読みやすさを優先して弱め。+1 刻印の縁、+2 絵柄が系統色に光る、+3 石板を光が巡る）
	if (level > 0.5) {
		float breathe = 0.8 + 0.2 * sin(time_sec * 2.4 + s);
		col += up.rgb * (carve_dark + carve_light) * 0.9 * breathe;
		if (level > 1.5) {
			col += up.rgb * sym.a * 0.07 * breathe * hdr_boost;
		}
		if (level > 2.5) {
			float run = pow(0.5 + 0.5 * sin((UV.x * 2.0 + dcell * 3.0) * 3.14159 - time_sec * 2.2), 10.0);
			col += up.rgb * run * (1.0 - sym.a) * 0.16 * still;
		}
	}
	if (evo > 0) {
		// 進化した絵柄: 左右の帯を系譜の色に。絵柄そのものと背景は変えないので、読みやすさは同じ
		float side = min(UV.x, 1.0 - UV.x);
		float band = smoothstep(0.125, 0.105, side) * smoothstep(0.5 - slab_gap * 0.5, 0.47 - slab_gap * 0.5, abs(dcell));
		vec3 deep = up.rgb * 0.50 * (0.4 + 0.6 * lit);
		col = mix(col, deep, band * 0.88);
		if (still > 0.5) {
			for (int i = 0; i < evo; i++) {
				float cy = (float(i) - float(evo - 1) * 0.5) * 0.26;
				float d = abs(side - 0.078) * aspect + abs(dcell - cy) * 0.75;
				col = mix(col, mix(up.rgb, vec3(1.0), 0.55) * 1.05, smoothstep(0.075, 0.060, d));
			}
		}
	}
	col *= 1.0 - dim * 0.72;
	if (mark_mix > 0.0) {
		// 対象外のコマ。成立して光っている絵柄（glow）は暗くしない
		float other = (mark_style == 0 ? 1.0 : 0.0) * mark_mix * (1.0 - mark_flag(s)) * (1.0 - clamp(glow, 0.0, 1.0)) * mark_spin;
		col = mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, mix(1.0, mark_other.y, other)) * mix(1.0, mark_other.x, other);
		// 対象のコマ: 締め線（金の線は円筒の陰影のあとに乗せる）
		float open = marked * (1.0 - smoothstep(0.10, 0.60, sym.a));   // 絵柄の色の上には重ねない（半透明の判子絵なので、早めに切る）
		if (mark_style == 0) {
			col = mix(col, mark_ink, clamp(mark.y - max(mark.x, mark.z), 0.0, 1.0) * 0.80 * open);
		} else if (mark_style == 1) {
			// 明るい帯の上でも白金の輪郭が見えるように、外側を濃紺の細い線で締める
			col = mix(col, mark_plate, clamp(mark.y - mark.x, 0.0, 1.0) * 0.85 * open);
		}
	}

	if (aim_assist.z > 0.0 && mark_spin > 0.0 && marked <= 0.0 && mark_mix > 0.0 && mark_flag(s - 1.0) > 0.5) {
		// 残像: 下を通ったばかりの刻印の絵柄が、上のコマに薄く残る
		float up = fract(s + 0.5);
		float g4;
		float d4;
		float ghost = 0.0;
		for (int i = 1; i <= 3; i++) {
			float back = aim_assist.w * float(i) / 3.0;
			ghost = max(ghost, sample_strip(s - back, UV.x, 0.0, g4, d4).a * step(0.5, mark_flag(s - back)) * (1.0 - 0.25 * float(i - 1)));
		}
		float veil = smoothstep(0.0, 0.10, min(UV.x, 1.0 - UV.x) - rim_uv) * exp(-up / max(aim_assist.w * 0.45, 0.01)) * 0.55;
		col = mix(col, mark_color, clamp(max(ghost, veil) * (1.0 - smoothstep(0.0, aim_assist.w, up)) * aim_assist.z * mark_spin * mark_mix, 0.0, 1.0));
	}

	if (glow > 0.003) {
		// 揃ったコマ: 背景を深い色へ落とし、絵柄の後ろから光を放つ。絵柄は縁取りで切り抜いて、元の色のまま見せる
		vec4 cell_info = texelFetch(strip_tex, ivec2(int(mod(floor(s + 0.5), float(strip_len))), 0), 0);
		int win_sym = int(cell_info.r * 255.0 + 0.5);
		vec3 wc = win_colors[min(win_sym, 31)];
		float size = win_scale(cell_info.g);
		vec2 q = vec2((UV.x - 0.5) * aspect, -dcell);
		vec2 local = art_uv(q, size);
		vec2 inside = clamp(local, vec2(0.01), vec2(0.99));
		vec2 cell = vec2(float(win_sym % atlas_grid.x), float(win_sym / atlas_grid.x));
		float dist = (texture(mark_sdf, (cell + inside) / vec2(atlas_grid)).r * mark_sdf_range + length(local - inside)) * size;
		float r = length(q);
		float ang = atan(q.y, q.x);
		float rays = pow(0.5 + 0.5 * sin(ang * 9.0 + time_sec * 1.1), 4.0) + 0.6 * pow(0.5 + 0.5 * sin(ang * 14.0 - time_sec * 0.7), 6.0);
		rays *= smoothstep(0.10, 0.35, r) * smoothstep(1.05, 0.30, r);
		vec3 back = wc * 0.13 + vec3(0.015, 0.02, 0.03);
		back += wc * (0.50 * exp(-r * r * 5.0) + rays * win_level.y);
		back += wc * exp(-dist * 16.0) * (0.55 + 0.10 * sin(time_sec * 3.0));
		// 絵柄の周りの明るい縁。その内側は石の色を残す（半透明の判子絵なので、下が暗いと色が沈む）
		float plate = smoothstep(0.030, 0.018, dist);
		float rim = plate * smoothstep(0.004, 0.016, dist);
		// 光に負けないよう、絵柄は少し濃く鮮やかに
		vec3 rich = mix(vec3(dot(col, vec3(0.299, 0.587, 0.114))), col, 1.30);
		vec3 lit_sym = mix(col, pow(max(rich, vec3(0.0)), vec3(1.15)) * 1.10, sym.a);
		vec3 win_col = mix(back, lit_sym, plate);
		win_col = mix(win_col, mix(wc, vec3(1.0), 0.70), rim);
		// コマの縁の光の線（マーキングの太い金の枠より細く、色は絵柄ごと）
		vec2 h = vec2(aspect * (0.5 - rim_uv), 0.5 - slab_gap * 0.5) - 0.022;
		vec2 bq = abs(q) - h + 0.05;
		float box = length(max(bq, vec2(0.0))) + min(max(bq.x, bq.y), 0.0) - 0.05;
		win_col += wc * (smoothstep(0.012, 0.004, abs(box)) * 0.85 + (box < 0.0 ? exp(box * 16.0) : 0.0) * 0.30);
		col = mix(col, win_col, win_level.x * smoothstep(0.0, 0.6, glow));
		// 点火の閃光（上がる途中だけ）
		float flash = 4.0 * glow * (1.0 - glow) * win_level.z * win_flash_on;
		col = mix(col, mix(wc, vec3(1.0), 0.45), clamp(flash * (1.0 - 0.55 * sym.a) * exp(-r * r * 1.5), 0.0, 1.0));
	}

	// 円筒の陰影: 中段は均一に明るく、窓の上下の端（中心から 2 コマ）へ向かって奥へ回り込む
	float reach = min(abs(k) * 0.5, 1.15);
	float r2 = reach * reach;
	float shade = max(1.0 - drum_shade.x * r2 - drum_shade.y * r2 * r2 * r2, 0.0);
	if (mark_style == 0 && mark_mix > 0.0) {
		shade = mix(shade, max(shade, 0.92), marked * smoothstep(1.46, 1.54, -k));
	}
	col = mix(surface_shade(col, k, UV.x), col, clamp(max(glow, marked * 0.6), 0.0, 1.0)) * shade;
	if (marked > 0.0) {
		// 輪郭の線は陰影を半分だけ受ける（窓の上から下まで、ほぼ同じ強さで見える）
		vec3 gold = mark_style > 0 ? mark_platinum * mix(0.94, 1.0, mark_breath) * mix(shade, 1.0, 0.5) : mark_color * mark_level.x * mark_breath * mix(shade, 1.0, 0.5);
		col = mix(col, gold, mark.x * marked * (1.0 - smoothstep(0.10, 0.60, sym.a)));
		vec3 bright = mix(gold, vec3(1.0, 0.92, 0.58) * mark_level.x * mix(shade, 1.0, 0.5), smoothstep(0.55, 1.0, mark.z) * 0.45);
		col = mix(col, bright, mark.z * marked);
	}
	if (snap_t < 1.0 && abs(mod(s - snap_cell + float(strip_len) * 0.5, float(strip_len)) - float(strip_len) * 0.5) < 0.5) {
		vec2 q = vec2((UV.x - 0.5) * aspect, -dcell);
		vec2 local = art_uv(q, symbol_scale);
		vec2 inside = clamp(local, vec2(0.01), vec2(0.99));
		int si = int(texelFetch(strip_tex, ivec2(int(mod(floor(s + 0.5), float(strip_len))), 0), 0).r * 255.0 + 0.5);
		vec2 cell = vec2(float(si % atlas_grid.x), float(si / atlas_grid.x));
		float dist = (texture(mark_sdf, (cell + inside) / vec2(atlas_grid)).r * mark_sdf_range + length(local - inside)) * symbol_scale;
		float gather = clamp(snap_t / 0.30, 0.0, 1.0);                       // 外の輪が輪郭へ集まる
		float at = mix(0.42, 0.012, 1.0 - (1.0 - gather) * (1.0 - gather));
		float ring = smoothstep(0.022, 0.0, abs(dist - at)) * (1.0 - sym.a) * smoothstep(1.0, 0.6, gather);
		float hit = smoothstep(0.24, 0.30, snap_t) * pow(1.0 - snap_t, 1.6);   // 届いた瞬間に輪郭が光る
		float edge = smoothstep(0.038, 0.020, dist) * (1.0 - smoothstep(0.35, 0.75, sym.a));
		float glow_out = exp(-dist * 20.0) * (1.0 - sym.a);
		vec2 room = vec2(aspect * 0.5, 0.5) - abs(q);
		float keep = smoothstep(0.0, 0.10, min(room.x, room.y)) * snap_level;
		// 明るい帯の上でも光って見えるよう、絵柄のまわりを一瞬だけ深く落としてから光を乗せる
		col *= 1.0 - 0.70 * keep * smoothstep(0.0, 0.05, snap_t) * smoothstep(1.0, 0.45, snap_t) * (1.0 - sym.a) * exp(-dist * 4.0);
		col = mix(col, snap_color * 1.25, clamp((ring * 0.9 + edge * hit * 1.6) * keep, 0.0, 1.0));
		col += snap_color * vec3(1.0, 0.86, 0.55) * glow_out * hit * 0.9 * keep;
		glow = max(glow, hit * keep);
	}
	// 帯の左右の端: 枠と触れるところの控えめな影
	float side = smoothstep(0.0, 0.055, UV.x) * smoothstep(1.0, 0.945, UV.x);
	col *= mix(1.0 - drum_shade.z * 3.0, 1.0, side);
	// 白飛び止め: 色合いを保ったまま明るさの上限で抑える。成立の発光だけ、グローにわずかに掛かるところまで許す
	float peak = max(col.r, max(col.g, col.b));
	col *= min(1.0, mix(1.0, 1.15, clamp(glow, 0.0, 1.0)) / max(peak, 0.001));

	col *= mix(vec3(0.05, 0.06, 0.08), vec3(1.0), lamp_power);
	// 計算は sRGB 相当。3D はリニアで合成されるので最後に変換する。
	ALBEDO = pow(max(col, vec3(0.0)), vec3(2.2));
}

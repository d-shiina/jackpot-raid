shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// 3D 円筒リールの表面。円筒のメッシュ自体が回転し、このシェーダーは帯の絵柄を貼る。
// UV.x = 幅方向（0..1）、UV.y = 円周方向（0..1 で一周 = strip_len コマ）。
// 内側から照らされている想定なのでライトは受けず、陰影は自前で付ける（目押しの視認性を一定に保つため）。

uniform sampler2D symbol_atlas : filter_linear_mipmap, repeat_disable;
// R: 絵柄番号/255, G: 発光量, B: 減光量
uniform sampler2D strip_tex : filter_nearest, repeat_disable;
uniform int strip_len = 21;
uniform int drum_len = 21;          // 円筒1周ぶんのコマ数（strip_len と違ってもよい）
uniform ivec2 atlas_grid = ivec2(3, 3);

uniform float pos = 0.0;            // いま正面（中段）にあるコマ位置
uniform float velocity = 0.0;       // コマ/秒
uniform float blur_strength = 0.45; // 0 で無効
uniform float symbol_scale = 0.95;
uniform float aspect = 2.0;         // リール幅 / コマの高さ
uniform float edge_shadow = 0.85;
uniform float shade_curve = 1.75;   // 円筒の陰影の強調（大きいほど上下が早く暗くなる）
uniform vec3 paper_color = vec3(0.93, 0.88, 0.76);
uniform sampler2D paper_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 paper_tex_mean = vec3(0.97, 0.885, 0.76);
uniform float paper_gain = 1.0;      // 紙の明るさの補正
uniform float paper_tex_mix = 0.0;  // 1 で紙の質感テクスチャを使う
uniform vec3 backlight_color = vec3(1.0, 0.93, 0.78);
uniform vec3 backlight = vec3(1.0, 1.0, 1.0); // 上段・中段・下段
uniform float backlight_strength = 1.0;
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

const int BLUR_TAPS = 12;

vec4 sample_strip(float s, float u, float lod, out float glow, out float dim) {
	float n = float(strip_len);
	float sc = s + 0.5;
	float idx = mod(floor(sc), n);
	float d = fract(sc) - 0.5;
	vec4 info = texelFetch(strip_tex, ivec2(int(idx), 0), 0);
	glow = info.g;
	dim = info.b;
	int sym = int(info.r * 255.0 + 0.5);
	vec2 local = vec2((u - 0.5) * aspect / symbol_scale + 0.5, (-d) / symbol_scale + 0.5);
	if (local.x < 0.0 || local.x > 1.0 || local.y < 0.0 || local.y > 1.0) {
		return vec4(0.0);
	}
	vec2 grid = vec2(atlas_grid);
	vec2 cell = vec2(float(sym % atlas_grid.x), float(sym / atlas_grid.x));
	local = clamp(local, vec2(0.012), vec2(0.988));
	return textureLod(symbol_atlas, (cell + local) / grid, lod);
}

void fragment() {
	float n = float(drum_len);
	// 正面から見て何コマ下にあるか（-n/2 .. n/2）。円筒の向きと UV から求める
	float k = pos - UV.y * n;
	k = mod(k + n * 0.5, n) - n * 0.5;
	// 配列上の位置。正面のコマを基準に数えるので、円筒1周のコマ数が配列と違っても合う
	float s = pos - k;

	float smear = velocity * blur_strength / 60.0;
	vec4 sym = vec4(0.0);
	float glow = 0.0;
	float dim = 0.0;
	if (abs(smear) < 0.02) {
		sym = sample_strip(s, UV.x, 0.0, glow, dim);
	} else {
		float g;
		float dm;
		float wsum = 0.0;
		for (int i = 0; i < BLUR_TAPS; i++) {
			float f = (float(i) + 0.5) / float(BLUR_TAPS) - 0.5;
			float w = 1.0 - abs(f) * 0.6;
			vec4 c = sample_strip(s + f * smear, UV.x, 0.0, g, dm);
			sym += vec4(c.rgb * c.a, c.a) * w;
			glow += g * w;
			dim += dm * w;
			wsum += w;
		}
		sym /= wsum;
		glow /= wsum;
		dim /= wsum;
		sym.rgb = sym.a > 0.0001 ? sym.rgb / sym.a : vec3(0.0);
	}

	// バックライト（上・中・下で独立）
	float w_top = smoothstep(-0.25, -0.75, k);
	float w_bot = smoothstep(0.25, 0.75, k);
	float w_mid = 1.0 - w_top - w_bot;
	float lamp = backlight.x * w_top + backlight.y * w_mid + backlight.z * w_bot;
	float lamp_shape = 1.0 - 0.20 * pow(abs(UV.x * 2.0 - 1.0), 2.4);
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
	paper *= 0.97 + 0.03 * grain;
	if (stone > 0.5) {
		// 石の粒: 配列上の位置に固定した細かい斑点と、ゆるいむら
		float speck = fract(sin(dot(floor(vec2(UV.x * 150.0, s * 70.0)), vec2(39.3468, 11.135))) * 24634.6345);
		float cloud = sin(UV.x * 9.0 + s * 4.1) * sin(s * 7.3 - UV.x * 5.0);
		paper *= 0.95 + 0.05 * cloud - 0.10 * step(0.93, speck);
	}

	float dcell = fract(s + 0.5) - 0.5;   // コマの中での縦位置（+ が上）
	vec4 up = texelFetch(upgrade_tex, ivec2(int(mod(floor(s + 0.5), float(strip_len))), 0), 0);
	float level = up.a * 3.0;
	float still = step(abs(smear), 0.02);
	float carve_dark = 0.0;
	float carve_light = 0.0;
	if (stone > 0.5) {
		// 面取り: 上の縁は明るく、下の縁は暗く（上から光が当たっている石板）
		float half_h = 0.5 - slab_gap * 0.5;
		float top = smoothstep(half_h - slab_bevel, half_h, dcell);
		float bot = smoothstep(half_h - slab_bevel, half_h, -dcell);
		float sx = slab_bevel * 0.5 / max(aspect, 0.001) + rim_uv;
		float left = smoothstep(sx + 0.03, sx, UV.x);
		float right = smoothstep(1.0 - sx - 0.03, 1.0 - sx, UV.x);
		paper *= 1.0 + 0.16 * top - 0.30 * bot - 0.18 * left - 0.18 * right;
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
	col *= 1.0 - dim * 0.72;

	if (glow > 0.003) {
		float g2;
		float d2;
		vec4 halo = sample_strip(s, UV.x, 3.6, g2, d2);
		vec4 halo_wide = sample_strip(s, UV.x, 5.0, g2, d2);
		vec3 halo_col = halo.a > 0.001 ? halo.rgb : vec3(0.4, 1.0, 0.9);
		float dc = fract(s + 0.5) - 0.5;
		float r = length(vec2((UV.x - 0.5) * aspect, dc));
		float mask = smoothstep(0.80, 0.18, r);
		float pulse = 0.88 + 0.12 * sin(time_sec * 9.0);
		float amount = glow * pulse;
		col += halo_col * (halo.a * 0.40 + halo_wide.a * 0.55) * mask * amount * hdr_boost;
		col += sym.rgb * sym.a * amount * 0.30 * hdr_boost;
	}

	// 円筒の陰影（正面から離れるほど暗く）と、帯の左右の縁
	float angle = k * 6.2831853 / n;
	// 実際の角度より強めに陰影を付けて、樽のような丸みを強調する
	float shade = pow(max(cos(angle * shade_curve), 0.0), 1.2);
	// セル調: 円筒の陰影を段に切る（なめらかな陰影と半々で混ぜ、絵柄の見やすさは保つ）
	float banded = 0.50 + 0.28 * smoothstep(0.24, 0.28, shade) + 0.22 * smoothstep(0.52, 0.56, shade);
	shade = mix(shade, banded, 0.6);
	shade *= 1.0 - edge_shadow * smoothstep(1.05, 1.75, abs(k));
	col *= shade;
	float side = smoothstep(0.0, 0.04, UV.x) * smoothstep(1.0, 0.96, UV.x);
	col *= mix(0.30, 1.0, side);

	// 計算は sRGB 相当。3D はリニアで合成されるので最後に変換する。
	ALBEDO = pow(max(col, vec3(0.0)), vec3(2.2));
}

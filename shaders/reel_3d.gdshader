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

	vec3 sym_lit = sym.rgb * (0.42 + 0.58 * lit * lamp_shape);
	vec3 col = mix(paper, sym_lit, sym.a);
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

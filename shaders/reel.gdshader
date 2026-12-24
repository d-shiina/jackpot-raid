shader_type canvas_item;
// リール1本ぶんの描画。
// 絵柄アトラスと「配列テクスチャ（1コマ=1ピクセル）」から、円筒に貼られたリール帯を再現する。
// 位置・速度は GDScript 側（ReelView）から毎フレーム渡される。

uniform sampler2D symbol_atlas : filter_linear_mipmap, repeat_disable;
// R: 絵柄番号/255, G: 発光量, B: 減光量
uniform sampler2D strip_tex : filter_nearest, repeat_disable;
uniform int strip_len = 21;
uniform ivec2 atlas_grid = ivec2(3, 3);

uniform float pos = 0.0;            // 中段にあるコマ位置（小数）
uniform float velocity = 0.0;       // コマ/秒
uniform float blur_strength = 0.45; // 0 で無効
uniform float curvature = 0.62;     // 見えている範囲の半角（rad）
uniform float visible_rows = 3.24;
uniform float symbol_scale = 0.92;
uniform float aspect = 1.47;        // リール幅 / コマの高さ
uniform float edge_shadow = 0.85;
uniform vec3 paper_color = vec3(0.93, 0.88, 0.76);
uniform vec3 backlight_color = vec3(1.0, 0.93, 0.78);
uniform vec3 backlight = vec3(1.0, 1.0, 1.0); // 上段・中段・下段のバックライト量
uniform float backlight_strength = 1.0;
uniform float hdr_boost = 1.0;      // 発光を 1.0 以上へ持ち上げる量（グロー用）
uniform float time_sec = 0.0;
// HDR 2D（リニア出力）のとき true。色の計算は常に sRGB 相当で行い、最後に変換する。
// こうしておくとレンダラーが違っても同じ見た目になる。
uniform bool linear_out = false;

const int BLUR_TAPS = 12;

// コマ位置 s（上ほど大きい）と横位置 u から、絵柄の色（rgb, a）と発光量を得る。
vec4 sample_strip(float s, float u, float lod, out float glow, out float dim) {
	float n = float(strip_len);
	float sc = s + 0.5;
	float idx = mod(floor(sc), n);
	float d = fract(sc) - 0.5;          // コマ中心からのずれ（上が正）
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
	float y = UV.y * 2.0 - 1.0;         // -1（上）〜 1（下）
	float rows_half = visible_rows * 0.5;

	// 円筒: 画面上の高さ → 円筒上の角度 → 帯の上の距離（コマ）
	float theta = 0.0;
	float k = rows_half * y;
	if (curvature > 0.001) {
		theta = asin(clamp(y * sin(curvature), -1.0, 1.0));
		k = rows_half * theta / curvature;
	}
	float s = pos - k;

	// --- 絵柄（モーションブラー付き） ---
	float smear = velocity * blur_strength / 60.0; // 露光中に進むコマ数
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

	// --- バックライト（上・中・下で独立） ---
	float row_f = clamp(k, -1.5, 1.5);
	float w_top = smoothstep(-0.25, -0.75, row_f);
	float w_bot = smoothstep(0.25, 0.75, row_f);
	float w_mid = 1.0 - w_top - w_bot;
	float lamp = backlight.x * w_top + backlight.y * w_mid + backlight.z * w_bot;
	// 内側から照らされている感じ: 中央が明るく、左右の端でわずかに落ちる
	float lamp_shape = 1.0 - 0.22 * pow(abs(UV.x * 2.0 - 1.0), 2.4);
	float lit = mix(0.30, 1.0, clamp(lamp, 0.0, 1.0)) + max(lamp - 1.0, 0.0) * 0.6;
	vec3 paper = paper_color * mix(vec3(0.55, 0.5, 0.5), backlight_color, clamp(lamp, 0.0, 1.0));
	paper *= lit * lamp_shape * backlight_strength;
	// 帯の細かな質感（縦の継ぎ目と、ごく弱いムラ）
	float grain = fract(sin(dot(floor(vec2(UV.x * 90.0, s * 40.0)), vec2(12.9898, 78.233))) * 43758.5453);
	paper *= 0.97 + 0.03 * grain;

	// 絵柄はバックライトを透かして見える
	vec3 sym_lit = sym.rgb * (0.42 + 0.58 * lit * lamp_shape);
	vec3 col = mix(paper, sym_lit, sym.a);
	col *= 1.0 - dim * 0.72;

	// --- 絵柄ごとの発光 ---
	if (glow > 0.003) {
		float g2;
		float d2;
		vec4 halo = sample_strip(s, UV.x, 3.6, g2, d2);
		vec4 halo_wide = sample_strip(s, UV.x, 5.0, g2, d2);
		vec3 halo_col = halo.a > 0.001 ? halo.rgb : vec3(1.0, 0.85, 0.4);
		// コマの中心から離れるほど弱める（ミップの四角い縁が見えないように）
		float dc = fract(s + 0.5) - 0.5;
		float r = length(vec2((UV.x - 0.5) * aspect, dc));
		float mask = smoothstep(0.70, 0.18, r);
		float pulse = 0.88 + 0.12 * sin(time_sec * 9.0);
		float amount = glow * pulse;
		col += halo_col * (halo.a * 0.40 + halo_wide.a * 0.55) * mask * amount * hdr_boost;
		col += sym.rgb * sym.a * amount * 0.30 * hdr_boost;
	}

	// --- 円筒の陰影 ---
	float facing = cos(theta);
	float shade = mix(1.0, pow(facing, 2.2), clamp(curvature * 1.6, 0.0, 1.0));
	float rim = smoothstep(0.62, 1.0, abs(y));
	shade *= 1.0 - edge_shadow * rim * rim;
	col *= shade;
	// 帯の左右の端（リールの縁）
	float side = smoothstep(0.0, 0.035, UV.x) * smoothstep(1.0, 0.965, UV.x);
	col *= mix(0.35, 1.0, side);
	// 表面の光沢（上寄りに薄いハイライト）
	float gloss = exp(-pow((y + 0.52) / 0.16, 2.0)) * 0.07 + exp(-pow((y + 0.30) / 0.42, 2.0)) * 0.03;
	col += vec3(1.0, 0.97, 0.9) * gloss * side;

	if (linear_out) {
		col = pow(max(col, vec3(0.0)), vec3(2.2));
	}
	COLOR = vec4(col, 1.0);
}

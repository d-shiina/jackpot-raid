shader_type spatial;
render_mode specular_disabled, ambient_light_disabled;
// アニメ調のキャラクター（主人公・敵・武器）。ToonLook が標準の材質から作る。
// 主役の光は場面の照明ではなく、カメラの左上から当たる専用の 1 灯。どの構図でも顔と形がつぶれず、陰は 2 階調になる。
// 灯火や結晶の点光源は、段で切った色として上に足すだけ（暗い遺跡の空気を残す）。
// 色の計算は線形（source_color）。

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tex : filter_linear_mipmap, repeat_enable, hint_default_black;
uniform sampler2D glow_tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_black;
uniform vec4 tint = vec4(1.0);
uniform float vertex_paint = 0.0;      // 1 で頂点の色を掛ける（画像の無い武器）
uniform float metal_scale = 0.0;       // 金属の地図（ORM の B）の効き
uniform float metal_flat = 0.0;        // 地図の無い材質（武器）の金属の度合い
uniform float normal_depth = 0.35;     // 凹凸の地図の効き。強いと陰が細かく割れて汚れる
uniform float flatten = 0.0;           // 質感の細かい模様をならす量（ミップの段）
uniform float steps = 0.0;             // 1 で、画像に描き込まれた濃淡も段に切る（敵の細かい質感を塗りにする）
uniform float paint = 0.0;             // 1 で、描かれた線や柄は残し、面の中の細かいむらだけを平らな色にする（主人公）
uniform float paint_lod = 2.5;         // 平らな色を取るミップの段
uniform vec2 paint_keep = vec2(0.03, 0.09);   // もとの絵を残す差の範囲。大きいほど模様が消える
uniform float hair_shine = 0.0;        // 髪に描く輪のハイライト。head を渡したモデルだけ
uniform float glow = 0.0;
uniform vec3 glow_color = vec3(0.0);

uniform vec3 key_color = vec3(0.90, 0.88, 0.86);
uniform vec3 shade_color = vec3(0.36, 0.41, 0.60);   // 陰: 青紫へ寄せる
uniform vec3 skin_shade = vec3(0.70, 0.45, 0.43);    // 肌の陰: 赤みへ寄せる
uniform float edge_soft = 0.03;       // 明暗の境目の柔らかさ
uniform float shade_at = 0.20;         // 境目の位置
uniform vec3 rim_color = vec3(0.62, 0.95, 1.0);
uniform float rim = 0.55;
uniform float lamp = 0.55;             // 場面の点光源の効き
uniform float saturation = 1.12;

// 顔: 頭の球の向きを法線の代わりに使い、鼻や頬の細かい陰を消す（肌だけ）。w が半径、0 なら使わない。
uniform vec4 head = vec4(0.0);
uniform vec3 head_front = vec3(0.0, 0.0, 1.0);   // 顔の向き。後ろ側（背負った荷物など）には使わない

varying vec3 world_pos;
varying float face;    // 顔の肌（点光源の陰を付けない）

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float skin_of(vec3 c) {
	// 明るめで、赤 > 緑 > 青 の並びの色
	vec3 s = pow(c, vec3(1.0 / 2.2));
	float warm = smoothstep(0.06, 0.14, s.r - s.g) * smoothstep(0.02, 0.08, s.g - s.b) * (1.0 - smoothstep(0.58, 0.72, s.r - s.b));
	return warm * smoothstep(0.52, 0.62, s.r) * smoothstep(0.34, 0.42, s.g);
}

void fragment() {
	vec3 base = texture(tex, UV, flatten).rgb;
	if (paint > 0.0) {
		vec3 flat_c = textureLod(tex, UV, paint_lod).rgb;
		vec3 gap = abs(sqrt(base) - sqrt(flat_c));
		base = mix(flat_c, base, max(smoothstep(paint_keep.x, paint_keep.y, max(gap.r, max(gap.g, gap.b))), 1.0 - paint));
	}
	vec3 c = base * tint.rgb * mix(vec3(1.0), COLOR.rgb, vertex_paint);
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = max(mix(vec3(l), c, saturation), vec3(0.0));
	if (steps > 0.0) {
		float v = pow(max(l, 1e-4), 1.0 / 2.2) * 6.0;
		float q = (floor(v) + smoothstep(0.40, 0.60, fract(v))) / 6.0;
		c *= mix(1.0, pow(q, 2.2) / max(l, 1e-4), steps * 0.8);
	}
	float metal = texture(orm_tex, UV).b * metal_scale + metal_flat;
	c = mix(c, c * c * 1.15, metal);   // 金属の地の色は明るく塗ってあるので、濃くして重さを出す

	vec3 t = texture(normal_tex, UV).xyz * 2.0 - 1.0;
	t.xy *= normal_depth;
	vec3 n = normalize(TANGENT * t.x - BINORMAL * t.y + NORMAL * max(t.z, 0.2));
	vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);

	float skin = 0.0;
	face = 0.0;
	float shine = 0.0;
	if (head.w > 0.0) {
		skin = skin_of(c);
		vec3 from = world_pos - head.xyz;
		float near = 1.0 - smoothstep(head.w, head.w * 1.25, length(from));
		near *= smoothstep(-0.02, 0.04, dot(from, head_front) / head.w);
		if (hair_shine > 0.0) {
			// 髪の輪: 頭の球の高さで帯を置き、房ごとに上下へずらして手描きの切れ目にする
			vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), head_front));
			vec3 d = normalize(from);
			float turn = atan(dot(d, side), dot(d, head_front));
			float saw = abs(fract(turn * 3.2) - 0.5) * 0.11 + abs(fract(turn * 8.3 + 0.3) - 0.5) * 0.05;
			float band = d.y - 0.60 - saw;
			float seen = smoothstep(0.35, 0.60, dot(normalize(NORMAL), VIEW));
			shine = smoothstep(-0.055, -0.045, band) * (1.0 - smoothstep(0.012, 0.022, band)) * seen;
			shine *= (1.0 - skin) * (1.0 - smoothstep(head.w * 1.5, head.w * 1.7, length(from))) * hair_shine;
		}
		// 上下の傾きを弱め、陰の境目が頬を縦に通るようにする
		from.y *= 0.35;
		vec3 ball = normalize((VIEW_MATRIX * vec4(normalize(from), 0.0)).xyz);
		n = normalize(mix(n, ball, 0.97 * near * smoothstep(0.0, 0.35, skin)));
		face = near * skin;
	}

	vec3 key = normalize(vec3(-0.62, 0.0, 0.52) + up * 0.62);
	float at = mix(shade_at, -0.14, face);
	float lit = smoothstep(at - edge_soft, at + edge_soft, dot(n, key));
	// 境目だけ、少し濃い色を細く挟む
	float seam = lit * (1.0 - lit) * 4.0;
	vec3 shade = mix(shade_color, skin_shade, skin);
	vec3 col = c * mix(shade, key_color, lit);
	col = mix(col, col * mix(vec3(1.0, 0.92, 0.98), vec3(1.10, 0.80, 0.74), skin), seam * 0.6);

	col += (c * 0.9 + 0.05) * shine * mix(0.45, 1.0, lit);

	// 金属: くっきりした帯とハイライト
	if (metal > 0.0) {
		col *= mix(1.0, 0.62, metal);
		vec3 r = reflect(-VIEW, n);
		float band = smoothstep(0.18, 0.24, dot(r, up)) * 0.30 + smoothstep(0.62, 0.66, dot(r, up)) * 0.55;
		float hi = smoothstep(0.90, 0.92, dot(n, normalize(key + VIEW)));
		col += (c * 0.60 + 0.02) * band * metal * mix(0.25, 1.0, lit) + (c + 0.12) * hi * metal * 0.45;
	}

	// 縁の光。画面の右上の縁にだけ細く入れる
	float fres = 1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float side = smoothstep(-0.05, 0.35, dot(NORMAL, normalize(vec3(0.85, 0.35, -0.2))));
	col += (c * 0.8 + 0.05) * rim_color * smoothstep(0.60, 0.66, fres) * side * rim;

	ALBEDO = c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION = col + (texture(glow_tex, UV).rgb + glow_color) * glow;
}

void light() {
	if (!LIGHT_IS_DIRECTIONAL) {
		// 肌に当てると鼻や頬に細かい陰が出るので、顔では色だけをうっすら足す
		float on = mix(smoothstep(0.10, 0.18, dot(NORMAL, LIGHT)), 0.12, face);
		float fall = ATTENUATION;
		DIFFUSE_LIGHT += LIGHT_COLOR * on * fall * lamp / PI;
	}
}

shader_type spatial;
render_mode specular_disabled;
// 遺跡の小物の共通マテリアル（PropLib が材質の名前ごとに値を入れる）。
// 頂点の色に塗りの色と陰（AO）が焼き込んであり、そこへ手描き風の肌の画像・苔・金属の照りを重ねる。
// 光は明るい側を暖色、陰を青緑へ寄せた、境目の柔らかい 2 段。落ち影と点光源の減衰はそのまま使う。

uniform sampler2D detail : source_color, repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;
uniform float detail_mix = 0.0;        // 肌の画像の効き
uniform float detail_scale = 0.4;      // 1m あたりの繰り返し
uniform vec3 tint = vec3(1.0);         // 全体に掛ける色（sRGB）
uniform float moss = 0.0;              // 上を向いた面に付く苔の量
uniform vec3 moss_color = vec3(0.43, 0.49, 0.20);
uniform float metal = 0.0;             // 金属の照り
uniform float gloss = 0.0;             // 小さく鋭い照り返し
uniform float glow = 0.0;              // 自分で光る強さ
uniform float inner = 0.0;             // 結晶の内側の光
uniform vec3 shade_tint = vec3(0.50, 0.62, 0.74);  // 陰の色
uniform float sway = 0.0;              // 布の揺れ（頂点の A に比例）
uniform float rim = 0.22;
#include "res://shaders/toon_scene.gdshaderinc"

varying vec3 obj_pos;
varying vec3 obj_n;
varying vec3 world_n;
varying vec3 world_pos;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

vec3 tri(vec3 p, vec3 n) {
	vec3 w = pow(abs(n), vec3(5.0)) + 1e-4;
	w /= w.x + w.y + w.z;
	return texture(detail, p.zy).rgb * w.x + texture(detail, p.xz).rgb * w.y + texture(detail, p.xy).rgb * w.z;
}

void vertex() {
	obj_pos = VERTEX;
	obj_n = NORMAL;
	if (sway > 0.0) {
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		VERTEX += vec3(0.0, 0.0, 1.0) * COLOR.a * sway * (sin(TIME * 1.6 + wp.x * 2.0 + wp.y * 1.3) + 0.4 * sin(TIME * 3.7 + wp.x * 5.0));
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	// MSAA では三角形の外側へ補間がはみ出して負の色になることがある（光る点の原因）ので押さえる
	vec3 vcol = clamp(COLOR.rgb, vec3(0.0), vec3(1.0));
	vec3 base = vcol * tint;
	if (detail_mix > 0.0) {
		// 画像は 0.75 倍で保存してある。1 が「そのまま」（sRGB のまま掛けたいので戻してから掛ける）
		// アニメ調では細かいざらつきを捨て、大きな塗りムラだけを筆の跡のように残す
		if (toon_scene > 0.5) {
			float brush = vnoise(world_pos * 0.9) * 0.6 + vnoise(world_pos * 2.7 + 5.0) * 0.4;
			base *= 0.97 + 0.10 * smoothstep(0.56, 0.60, brush) - 0.10 * smoothstep(0.42, 0.38, brush);
		} else {
		vec3 d = pow(max(tri(obj_pos * detail_scale, obj_n / max(length(obj_n), 1e-3)), vec3(0.0)), vec3(1.0 / 2.2)) / 0.75;
		base *= mix(vec3(1.0), d, detail_mix);
		}
	}
	if (moss > 0.0) {
		float up = world_n.y / max(length(world_n), 1e-3);
		float n = vnoise(world_pos * 1.1) * 0.48 + vnoise(world_pos * 5.3) * 0.27 + vnoise(world_pos * 19.0) * 0.25;
		// 石の隙間や足元（焼き込んだ陰が濃い所）ほど付きやすい
		float crease = clamp(1.0 - dot(vcol, vec3(0.46)), 0.0, 1.0);
		float m = smoothstep(0.0, mix(0.16, 0.03, toon_scene), n - 0.92 + moss * (0.40 * smoothstep(-0.2, 0.95, up) + 0.42 * crease));
		vec3 mc = moss_color * (0.78 + 0.5 * vnoise(world_pos * 9.0)) * (0.55 + 0.45 * dot(vcol, vec3(0.45)));
		base = mix(base, mc * 1.15, m * 0.82);
	}
	if (metal > 0.0) {
		// 視線空間の法線で、上は空、下は床が映ったような帯を付ける
		vec3 r = reflect(-VIEW, NORMAL);
		float k = smoothstep(-0.25, 0.10, r.y) * 0.42 + smoothstep(0.35, 0.55, r.y) * 0.30;
		vec3 m = base * (0.80 + k * 0.62) + vec3(1.0, 0.92, 0.74) * smoothstep(0.62, 0.80, r.y) * smoothstep(0.98, 0.84, r.y) * 0.26;
		base = mix(base, m, metal);
	}
	float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	if (inner > 0.0) {
		base = mix(base, min(base * 1.5 + 0.12, vec3(1.0)), smoothstep(0.35, 0.95, fres));
	}
	base = toon_vivid(base, 0.45);
	base = clamp(base, vec3(0.0), vec3(1.2));
	vec3 lin = pow(base, vec3(2.2));
	ALBEDO = lin;
	ROUGHNESS = 1.0;
	EMISSION = lin * glow + lin * inner + lin * toon_key(world_n) * toon_scene;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = smoothstep(mix(-0.22, 0.06, toon_scene), mix(0.42, 0.14, toon_scene), ndl);
	vec3 c = LIGHT_COLOR * (LIGHT_IS_DIRECTIONAL ? ATTENUATION : toon_steps(ATTENUATION)) / PI;
	// 平行光だけ、影の中にも空の青い光を少し残す
	vec3 dark = LIGHT_IS_DIRECTIONAL ? shade_tint * 0.30 * LIGHT_COLOR / PI : vec3(0.0);
	if (!LIGHT_IS_DIRECTIONAL) {
		dark = c * 0.22 * toon_scene;   // 灯火の裏側も真っ黒にせず、薄い色を残す
	}
	DIFFUSE_LIGHT += LIGHT_IS_DIRECTIONAL ? mix(dark, LIGHT_COLOR / PI, lit * ATTENUATION) : mix(dark, c, lit);
	float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	DIFFUSE_LIGHT += c * smoothstep(0.62, 0.85, fres) * smoothstep(0.0, 0.4, ndl) * rim;
	if (gloss > 0.0) {
		float h = clamp(dot(NORMAL, normalize(VIEW + LIGHT)), 0.0, 1.0);
		SPECULAR_LIGHT += c * gloss * (smoothstep(0.970, 0.985, h) + 0.25 * smoothstep(0.86, 0.97, h));
	}
}

shader_type spatial;
// セルルック調の汎用マテリアル。木・真鍮・石・宝石をパラメータで描き分ける。
// 光は明・暗の2階調。影は暗くするだけでなく寒色へ寄せ、光の当たる側の縁に細い光の帯（リムライト）を入れる。
// 金属は視線に対する向きで帯状の濃淡と、くっきりしたハイライトが付く。

uniform vec3 albedo : source_color = vec3(0.5);
uniform float shade_strength = 0.55;      // 影の濃さ（0 で影なし）
uniform float metal = 0.0;                // 1 で金属（帯状の濃淡とハイライト）
uniform float grain = 0.0;                // 木目の強さ
uniform float mottle = 0.0;               // 石のまだら
uniform vec3 emission : source_color = vec3(0.0);
uniform float emission_energy = 0.0;
uniform vec3 rim_color : source_color = vec3(0.3, 0.9, 0.8);
uniform float rim = 0.0;
uniform vec3 shade_tint = vec3(0.62, 0.80, 1.0);   // 影の色味（寒色）
uniform float gloss = 0.0;                // くっきりした白いハイライトの強さ
uniform float light_rim = 0.35;
uniform float band_soft = 0.30;           // 明暗の境目の柔らかさ（0 でくっきり2階調）
// 手描きの質感テクスチャ（任意）。物体の座標から3方向に貼るので UV 展開は不要。
uniform sampler2D tex : source_color, repeat_enable, filter_linear_mipmap;
uniform float tex_mix = 0.0;              // 0 で使わない
uniform float tex_scale = 1.0;            // 1m あたりの繰り返し数
uniform vec3 tex_tint : source_color = vec3(1.0);           // 光の当たる側の縁の明るさ

uniform float smooth_falloff = 0.0;       // 1 で、点光源を距離でなめらかに暗くする（0 は段で切る）
uniform float use_world = 0.0;            // 1 で、模様を物体ではなく世界の座標から作る（同じ形を並べても模様が揃わない）

#include "res://shaders/toon_scene.gdshaderinc"

varying vec3 obj_pos;
varying vec3 obj_normal;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

// なめらかな値ノイズ（手描きの塗りムラのような、角の丸いまだらを作る）
float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

// 繰り返しの継ぎ目が出ないよう、1枚ごとに鏡写しで並べる
vec3 tri_sample(vec3 p, vec3 n) {
	vec3 w = pow(abs(n), vec3(6.0));
	w /= (w.x + w.y + w.z);
	vec3 q = abs(fract(p * tex_scale * 0.5) * 2.0 - 1.0);
	vec3 c = texture(tex, q.zy).rgb * w.x + texture(tex, q.xz).rgb * w.y + texture(tex, q.xy).rgb * w.z;
	if (toon_scene > 0.5) {
		// 平らな塗りと、目地の線だけにする
		vec3 f = texture(tex, q.zy, 4.5).rgb * w.x + texture(tex, q.xz, 4.5).rgb * w.y + texture(tex, q.xy, 4.5).rgb * w.z;
		c = f * (1.0 - 0.45 * smoothstep(0.62, 0.50, dot(c, vec3(0.333)) / max(dot(f, vec3(0.333)), 1e-3)));
	}
	return c;
}

void vertex() {
	obj_pos = VERTEX;
	obj_normal = NORMAL;
	if (use_world > 0.5) {
		obj_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		obj_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	}
}

void fragment() {
	vec3 base = albedo;
	if (tex_mix > 0.0) {
		base = mix(base, tri_sample(obj_pos, normalize(obj_normal)) * tex_tint, tex_mix);
	}
	if (grain > 0.0) {
		// 手描き風の木目: ゆるく波打つ縞を2階調に量子化する
		vec3 p = obj_pos;
		float along = abs(obj_normal.y) > 0.7 ? p.z : p.y;
		float across = abs(obj_normal.x) > 0.7 ? p.z : p.x;
		float w = along * 34.0 + sin(across * 5.0 + along * 3.0) * 2.4 + sin(across * 13.0) * 0.6;
		float line = smoothstep(0.72, 0.80, sin(w));
		float wide = smoothstep(0.2, 0.3, sin(w * 0.23 + 1.7));
		base *= 1.0 - grain * (0.22 * line + 0.08 * wide);
	}
	if (mottle > 0.0) {
		float m = vnoise(obj_pos * 2.3) * 0.65 + vnoise(obj_pos * 6.1 + 3.0) * 0.35;
		base *= 1.0 - mottle * 0.20 * smoothstep(0.50, 0.53, m);
		// 苔: 上を向いた面ほど付きやすい
		float mossy = smoothstep(0.66, 0.69, vnoise(obj_pos * 1.4 + 7.0) + 0.12 * obj_normal.y);
		base = mix(base, vec3(0.10, 0.24, 0.15), mottle * 0.7 * mossy);
	}
	if (metal > 0.0) {
		// 視線空間の法線の上下で3階調（簡易マットキャップ）＋細い光の筋
		float up = NORMAL.y * 0.5 + 0.5;
		float tone = 0.62 + 0.16 * smoothstep(0.30, 0.42, up) + 0.12 * smoothstep(0.64, 0.76, up);
		float streak = step(0.80, up) * step(up, 0.87);
		float under = step(up, 0.14);
		vec3 m = base * tone;
		m = mix(m, vec3(1.0, 0.93, 0.72), 0.45 * streak);
		m = mix(m, m * vec3(0.55, 0.62, 0.78), under);
		base = mix(base, m, metal);
	}
	ALBEDO = base;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	METALLIC = 0.0;
	vec3 em = emission * emission_energy;
	if (rim > 0.0) {
		float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		em += rim_color * smoothstep(0.62, 0.70, fres) * rim;
	}
	EMISSION = em;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	// 明暗の境目は細く、少しだけ柔らかく
	float lit = smoothstep(-band_soft, band_soft + 0.03, ndl);
	// 距離による減衰と落ち影も2段に切る
	float att = 0.55 * smoothstep(0.03, 0.07, ATTENUATION) + 0.45 * smoothstep(0.46, 0.54, ATTENUATION);
	float fall = 1.0;
	if (smooth_falloff > 0.5 && !LIGHT_IS_DIRECTIONAL) {
		fall = ATTENUATION;
		att = 1.0;
	}
	float bright = lit * att;
	vec3 shade = shade_tint * (1.0 - shade_strength);
	DIFFUSE_LIGHT += LIGHT_COLOR * fall * mix(shade * (0.35 + 0.65 * att), vec3(1.0), bright) / PI;
	// 光の当たる側の縁に入る細い光の帯
	float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float edge = smoothstep(0.66, 0.70, fres) * smoothstep(0.15, 0.30, ndl) * att;
	DIFFUSE_LIGHT += LIGHT_COLOR * fall * edge * light_rim / PI;
	if (gloss > 0.0) {
		vec3 h = normalize(VIEW + LIGHT);
		float s = smoothstep(0.984, 0.987, dot(NORMAL, h));
		SPECULAR_LIGHT += LIGHT_COLOR * att * s * gloss;
	}
}

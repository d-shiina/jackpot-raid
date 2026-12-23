shader_type spatial;
// 戦場の石畳。円形の広場に、運命機関の輪の溝（青緑に光る）と、苔・草への移り変わりを入れる。
// 光は toon.gdshader と同じ 2 階調。色の計算は source_color で線形にそろえる。

uniform sampler2D tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D glyphs : filter_linear_mipmap;
uniform float tex_scale = 0.20;
uniform vec3 stone_tint : source_color = vec3(0.80, 0.82, 0.80);
uniform vec3 grass : source_color = vec3(0.36, 0.52, 0.20);
uniform vec3 moss : source_color = vec3(0.42, 0.53, 0.24);
uniform vec3 groove : source_color = vec3(0.30, 0.95, 0.82);
uniform float groove_energy = 0.55;
uniform float radius = 13.0;
uniform vec3 shade_tint = vec3(0.60, 0.76, 1.0);

#include "res://shaders/toon_scene.gdshaderinc"

varying vec3 pos;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() { pos = VERTEX; }

void fragment() {
	float r = length(pos.xz);
	float a = atan(pos.z, pos.x);
	vec2 q = abs(fract(pos.xz * tex_scale * 0.5) * 2.0 - 1.0);
	vec3 c = texture(tex, q).rgb;
	if (toon_scene > 0.5) {
		// 石畳を 1 枚ずつ平らに塗り、目地と手前の縁だけを線で描く（写真のような模様は使わない）
		vec2 u = pos.xz / vec2(1.55, 0.86);
		float row = floor(u.y);
		u.x += hash(vec2(row, 3.0)) * 0.8 + mod(row, 2.0) * 0.5;
		vec2 id = vec2(floor(u.x), row);
		vec2 f = fract(u);
		if (hash(id + 17.0) > 0.62) {      // 何枚かは半分に割る
			id.x += 0.5 * floor(f.x * 2.0) + 0.25;
			f.x = fract(f.x * 2.0);
			u.x *= 2.0;
		}
		vec2 wide = fwidth(u);
		vec2 m = min(f, 1.0 - f) * vec2(1.55, 0.86) * vec2(fract(id.x * 2.0) > 0.1 ? 0.5 : 1.0, 1.0);
		float edge = min(m.x, m.y) + (vnoise(pos.xz * 6.0) - 0.5) * 0.020;
		float soft = length(fwidth(pos.xz)) * 0.7;
		vec3 paint = mix(vec3(0.20, 0.235, 0.255), vec3(0.31, 0.33, 0.325), floor(hash(id) * 4.0) / 3.0);
		paint = mix(paint, vec3(0.36, 0.31, 0.25), step(0.80, hash(id + 5.0)) * 0.6);
		// 手描きの筆のむらを 1 段だけ
		paint *= 1.0 - 0.10 * smoothstep(0.55, 0.57, vnoise(pos.xz * vec2(1.3, 3.1) + id * 7.0));
		float lip = (1.0 - smoothstep(0.050, 0.055 + soft, edge)) * smoothstep(0.35, 0.65, f.y);
		paint *= 1.0 + 0.28 * lip;
		c = mix(vec3(0.055, 0.070, 0.095), paint, smoothstep(0.018 - soft * 0.5, 0.024 + soft, edge)) * 1.25;
	}
	c = toon_vivid(c * stone_tint, 0.25);
	float n = vnoise(pos.xz * 0.45) * 0.6 + vnoise(pos.xz * 1.7 + 4.0) * 0.4;
	c *= mix(0.86, 1.06, vnoise(pos.xz * 0.23 + 9.0));
	// 石の輪: 溝の線と、間に並ぶ刻印
	float px = fwidth(r) * 1.2;
	float ring = 0.0;
	float dark = 0.0;
	for (int i = 0; i < 3; i++) {
		float rr = i == 0 ? 3.1 : (i == 1 ? 7.3 : 8.5);
		float d = abs(r - rr);
		ring = max(ring, 1.0 - smoothstep(0.018, 0.035 + px, d));
		dark = max(dark, 1.0 - smoothstep(0.07, 0.12 + px, d));
	}
	float band = smoothstep(7.3, 7.36, r) * (1.0 - smoothstep(8.44, 8.5, r));
	float cell = a / 6.28318530718 * 40.0;
	vec2 guv = vec2(fract(cell), (8.35 - r) / 0.9);
	float g = 0.0;
	if (band > 0.0 && guv.y > 0.05 && guv.y < 0.95) {
		float id = floor(cell);
		float col = mod(abs(id) * 5.0, 8.0);
		float row = mod(abs(id), 2.0);
		vec2 u = vec2((col + 0.14 + guv.x * 0.72) / 8.0, (row + guv.y) / 2.0);
		g = textureGrad(glyphs, u, dFdx(pos.xz) * 0.02, dFdy(pos.xz) * 0.02).a;
	}
	c = mix(c, c * vec3(0.62, 0.66, 0.64), max(dark, band * 0.35) * 0.8);
	c = mix(c, c * vec3(0.45, 0.50, 0.48), g * 0.75);
	// 苔と草。外側ほど多い
	float outer = smoothstep(radius - 4.5, radius + 0.5, r + (n - 0.5) * 5.0);
	float mossy = smoothstep(0.60, mix(0.72, 0.625, toon_scene), n + outer * 0.55);
	c = mix(c, moss * mix(0.75, 1.1, vnoise(pos.xz * 5.0)), mossy * 0.62);
	c = mix(c, grass * mix(0.75, 1.15, vnoise(pos.xz * 3.0)), smoothstep(0.35, 0.75, outer));
	float worn = 1.0 - 0.75 * smoothstep(0.45, 0.65, vnoise(pos.xz * 0.6 + 20.0));
	ALBEDO = c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION = c * toon_key(vec3(0.0, 1.0, 0.0)) * 0.40 * toon_scene + groove * (ring * 1.3 + g * 0.35) * groove_energy * worn * (1.0 - mossy) * (1.0 - outer);
}

void light() {
	float lit = smoothstep(-0.2, 0.3, dot(NORMAL, LIGHT));
	float att = 0.55 * smoothstep(0.03, 0.12, ATTENUATION) + 0.45 * smoothstep(0.40, 0.60, ATTENUATION);
	if (!LIGHT_IS_DIRECTIONAL) {
		// 灯火と結晶は、距離でなめらかに暗くなる
		DIFFUSE_LIGHT += mix(LIGHT_COLOR, vec3(dot(LIGHT_COLOR, vec3(0.333))), 0.35 * toon_scene) * mix(1.0, 0.7, toon_scene) * toon_steps(ATTENUATION) * mix(0.35, 1.0, lit) / PI;
	} else {
	DIFFUSE_LIGHT += LIGHT_COLOR * mix(shade_tint * 0.52 * (0.35 + 0.65 * att), vec3(1.0), lit * att) / PI;
	}
}

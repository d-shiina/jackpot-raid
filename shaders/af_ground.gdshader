shader_type spatial;
render_mode specular_disabled;
// 広場の石畳。中心の渦を、輪に並べた大きな石が囲む。模様は計算で描くので、近くで見てもぼやけない。
uniform vec3 stone_a = vec3(0.50, 0.50, 0.44);
uniform vec3 stone_b = vec3(0.63, 0.60, 0.50);
uniform vec3 gap = vec3(0.22, 0.28, 0.25);
uniform vec3 chip = vec3(0.80, 0.77, 0.64);
uniform vec3 moss = vec3(0.36, 0.47, 0.21);
uniform vec3 grass = vec3(0.27, 0.43, 0.19);
uniform vec3 groove = vec3(0.30, 0.95, 0.82);
uniform float groove_energy = 0.55;
uniform float radius = 13.0;
varying vec3 pos;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
// 石の番号（xy）と、縁までの距離（z）
vec3 slab(vec2 p) {
	p += (vec2(vnoise(p * 2.2), vnoise(p * 2.2 + 31.0)) - 0.5) * 0.10;
	float r = length(p);
	float w = 1.22;
	float k = floor((r - 3.1) / w);
	if (r < 3.1) {
		return vec3(0.0, -1.0, 3.1 - r);
	}
	float lo = 3.1 + k * w;
	float n = floor(6.2831853 * (lo + w * 0.5) / 1.95);
	float a = (atan(p.y, p.x) / 6.2831853 + 0.5 + hash(vec2(k, 7.0))) * n;
	float id = mod(floor(a), n);
	float side = min(fract(a), 1.0 - fract(a)) / n * 6.2831853 * r;
	return vec3(id, k, min(min(r - lo, lo + w - r), side));
}
void vertex() { pos = VERTEX; }
void fragment() {
	vec2 p = pos.xz;
	float r = length(p);
	vec3 s = slab(p);
	float px = length(fwidth(p));
	// 石ごとの色と、大きな筆むら
	float tone = hash(s.xy + 3.0);
	float brush = smoothstep(0.42, 0.52, vnoise(p * 0.9 + tone * 20.0)) * 0.5 + smoothstep(0.55, 0.62, vnoise(p * vec2(3.0, 1.1) + tone * 9.0)) * 0.35;
	vec3 c = mix(stone_a, stone_b, clamp(tone * 0.55 + brush * 0.6, 0.0, 1.0));
	c *= mix(0.88, 1.08, hash(s.xy + 11.0));
	c = mix(c, c * vec3(0.84, 0.92, 0.96), smoothstep(0.58, 0.64, vnoise(p * vec2(1.4, 4.6) + tone * 13.0)) * 0.55);   // 冷たい色の筆あと
	float wear = vnoise(p * 4.0) * 0.03;
	c = mix(c, chip, smoothstep(0.095, 0.065, s.z - wear) * smoothstep(0.028, 0.042, s.z - wear) * smoothstep(0.35, 0.55, vnoise(p * 1.6 + 5.0)) * 0.55);
	float crack = 1.0 - smoothstep(0.014, 0.026 + px, s.z - wear * 0.5);
	c = mix(c, c * 0.72, smoothstep(0.16, 0.02, s.z) * 0.5);
	c = mix(c, gap, crack);
	// 中心の渦。3 本の腕が外へ流れる
	float ang = atan(p.y, p.x);
	float arm = abs(fract((ang + log(max(r, 0.05)) * 1.9) / 6.2831853 * 3.0) - 0.5);
	float width = mix(0.10, 0.03, smoothstep(0.3, 2.7, r));
	float line = (1.0 - smoothstep(width, width + 0.012 + px / max(r, 0.2), 0.5 - arm)) * smoothstep(0.42, 0.50, r) * (1.0 - smoothstep(2.45, 2.70, r));
	c = mix(c, gap * 1.25, line * 0.85);
	float disc = abs(r - 0.36);
	line = max(line, 1.0 - smoothstep(0.03, 0.045 + px, disc));
	// 光る輪は 3 本。細く、石の色を邪魔しない
	float ring = 0.0;
	float dark = 0.0;
	for (int i = 0; i < 3; i++) {
		float rr = i == 0 ? 3.1 : (i == 1 ? 7.98 : 8.24);
		float d = abs(r - rr);
		ring = max(ring, 1.0 - smoothstep(0.018, 0.034 + px, d));
		dark = max(dark, 1.0 - smoothstep(0.06, 0.10 + px, d));
	}
	c = mix(c, gap, dark * 0.75);
	// 苔はすき間から広がり、外側ほど多い。草との境は、はっきりした塗りの形
	float n = vnoise(p * 0.45) * 0.55 + vnoise(p * 1.7 + 4.0) * 0.30 + vnoise(p * 6.0) * 0.15;
	float outer = smoothstep(radius - 4.8, radius + 0.3, r + (n - 0.5) * 5.0);
	float mossy = smoothstep(0.66, 0.70, n + outer * 0.55 + smoothstep(0.16, 0.0, s.z) * 0.13);
	c = mix(c, moss * mix(0.80, 1.12, smoothstep(0.45, 0.55, vnoise(p * 4.0))), mossy * 0.88);
	float g = smoothstep(0.46, 0.52, outer + (vnoise(p * 7.0) - 0.5) * 0.16);
	c = mix(c, grass * mix(0.78, 1.22, smoothstep(0.40, 0.60, vnoise(p * 2.4)) * 0.7 + vnoise(p * 9.0) * 0.3), g);
	ALBEDO = pow(c, vec3(2.2));
	ROUGHNESS = 1.0;
	float worn = 1.0 - 0.75 * smoothstep(0.45, 0.65, vnoise(p * 0.6 + 20.0));
	float keep = (1.0 - mossy) * (1.0 - g);
	EMISSION = pow(groove, vec3(2.2)) * (ring * 1.5 + line * 0.28) * groove_energy * worn * keep;
	// 石の角の丸み
	vec2 e = vec2(0.02, 0.0);
	vec2 slope = vec2(slab(p + e.xy).z - s.z, slab(p + e.yx).z - s.z) / 0.02;
	float edge = smoothstep(0.13, 0.03, s.z) * (1.0 - max(mossy, g)) * (1.0 - smoothstep(0.01, 0.03, px));
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(-slope.x, 0.0, -slope.y, 0.0)).xyz * edge * 0.45);
}
void light() {
	float lit = smoothstep(-0.10, 0.25, dot(NORMAL, LIGHT));
	if (LIGHT_IS_DIRECTIONAL) {
		float att = smoothstep(0.10, 0.60, ATTENUATION);
		DIFFUSE_LIGHT += LIGHT_COLOR * mix(vec3(0.31, 0.40, 0.52) * (0.4 + 0.6 * att), vec3(1.0), lit * att) / PI;
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * mix(0.30, 1.0, lit) / PI;
	}
}

shader_type spatial;
render_mode specular_disabled;
// 場面の石畳。大きさの違う丸い石を、世界の位置から計算で並べる（部品を並べても継ぎ目が出ない）。
uniform vec3 stone_a = vec3(0.60, 0.59, 0.53);
uniform vec3 stone_b = vec3(0.73, 0.70, 0.60);
uniform vec3 gap = vec3(0.30, 0.36, 0.31);
uniform vec3 chip = vec3(0.88, 0.85, 0.73);
uniform vec3 moss = vec3(0.36, 0.47, 0.21);
varying vec3 pos;
varying vec3 up;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
// 石の番号（xy）と、縁までの距離（z）。段ごとに幅をずらし、ところどころ 2 つに割る
vec3 slab(vec2 p) {
	p += (vec2(vnoise(p * 0.9), vnoise(p * 0.9 + 31.0)) - 0.5) * 0.20 + (vec2(vnoise(p * 2.6 + 7.0), vnoise(p * 2.6 + 51.0)) - 0.5) * 0.07;
	const float H = 1.10;
	float k = floor(p.y / H);
	float v = p.y - k * H;
	float w = mix(1.35, 1.95, hash(vec2(k, 3.0)));
	float x = p.x / w + hash(vec2(k, 9.0)) * 7.0;
	float n = floor(x);
	float l = 0.24 * (hash(vec2(n, k)) - 0.5);
	float r = 1.0 + 0.24 * (hash(vec2(n + 1.0, k)) - 0.5);
	float f = x - n;
	if (f < l) { n -= 1.0; r = l; l = 0.24 * (hash(vec2(n, k)) - 0.5) - 1.0; }
	else if (f > r) { n += 1.0; l = r; r = 2.0 + 0.24 * (hash(vec2(n + 1.0, k)) - 0.5); }
	float a = (f - l) * w;
	float b = (r - f) * w;
	float lo = v;
	float hi = H - v;
	float part = 0.0;
	if (hash(vec2(n, k) + 17.0) > 0.72) {      // 小さめの石 2 つ
		float m = H * mix(0.42, 0.58, hash(vec2(n, k) + 23.0));
		if (v < m) { hi = m - v; } else { lo = v - m; part = 0.5; }
	}
	float dx = min(a, b);
	float dy = min(lo, hi);
	float e = 0.22;                            // 角の丸み
	float d = (dx < e && dy < e) ? e - length(vec2(e - dx, e - dy)) : min(dx, dy);
	return vec3(n + part, k, d);
}
void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = NORMAL;
}
void fragment() {
	bool top = up.y > 0.5;
	vec2 p = top ? pos.xz : vec2(pos.x + pos.z, pos.y);
	vec3 s = slab(p);
	float px = length(fwidth(p));
	float tone = hash(s.xy + 3.0);
	float brush = smoothstep(0.42, 0.52, vnoise(p * 0.9 + tone * 20.0)) * 0.5 + smoothstep(0.55, 0.62, vnoise(p * vec2(3.0, 1.1) + tone * 9.0)) * 0.35;
	vec3 c = mix(stone_a, stone_b, clamp(tone * 0.55 + brush * 0.6, 0.0, 1.0));
	c *= mix(0.90, 1.07, hash(s.xy + 11.0));
	c = mix(c, c * vec3(0.84, 0.92, 0.96), smoothstep(0.58, 0.64, vnoise(p * vec2(1.4, 4.6) + tone * 13.0)) * 0.5);
	float wear = vnoise(p * 4.0) * 0.03;
	c = mix(c, chip, smoothstep(0.10, 0.07, s.z - wear) * smoothstep(0.03, 0.045, s.z - wear) * smoothstep(0.35, 0.55, vnoise(p * 1.6 + 5.0)) * 0.5);
	c = mix(c, c * 0.74, smoothstep(0.16, 0.02, s.z) * 0.5);
	c = mix(c, gap, 1.0 - smoothstep(0.010, 0.022 + px, s.z - wear * 0.5));
	float n = vnoise(p * 0.45) * 0.55 + vnoise(p * 1.7 + 4.0) * 0.30 + vnoise(p * 6.0) * 0.15;
	float mossy = smoothstep(0.70, 0.735, n + smoothstep(0.16, 0.0, s.z) * 0.13);
	c = mix(c, moss * mix(0.80, 1.12, smoothstep(0.45, 0.55, vnoise(p * 4.0))), mossy * 0.85);
	ALBEDO = pow(c, vec3(2.2));
	ROUGHNESS = 1.0;
	if (top) {
		vec2 e = vec2(0.02, 0.0);
		vec2 slope = vec2(slab(p + e.xy).z - s.z, slab(p + e.yx).z - s.z) / 0.02;
		float edge = smoothstep(0.13, 0.03, s.z) * (1.0 - mossy) * (1.0 - smoothstep(0.01, 0.03, px));
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(-slope.x, 0.0, -slope.y, 0.0)).xyz * edge * 0.45);
	}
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

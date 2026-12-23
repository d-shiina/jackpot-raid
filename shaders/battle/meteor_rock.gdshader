shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
// 隕石: 黒い岩肌に、裂け目から灼けた光が漏れる。前（落ちる側）ほど赤熱する。
uniform vec3 hot = vec3(1.0, 0.42, 0.10);
uniform vec3 fall = vec3(0.0, -1.0, 0.0);
varying vec3 lp;
varying vec3 wn;

float hash(vec3 p) { return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453); }
float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	lp = VERTEX;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float n = noise(lp * 5.0) * 0.6 + noise(lp * 12.0) * 0.4;
	float vein = smoothstep(0.075, 0.0, abs(n - 0.5));
	float front = clamp(dot(wn, normalize(fall)) * 0.5 + 0.5, 0.0, 1.0);
	vec3 rock = vec3(0.10, 0.075, 0.075) * (0.55 + 0.75 * n) + vec3(0.05, 0.07, 0.12) * (1.0 - front);
	vec3 col = mix(rock, hot * (0.5 + 0.8 * n), smoothstep(0.55, 1.0, front) * 0.85);
	col += mix(hot, vec3(1.0, 0.86, 0.5), 0.5) * vein * (0.45 + 0.75 * front);
	float edge = pow(1.0 - abs(dot(normalize(NORMAL), VIEW)), 2.5);
	col += hot * edge * 0.55;
	ALBEDO = pow(max(col, vec3(0.0)), vec3(2.2));
}

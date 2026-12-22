shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
// マップの谷底。青緑の水面に、ゆっくり流れる霧と光の筋。見た目だけ。

uniform vec3 deep = vec3(0.015, 0.09, 0.12);
uniform vec3 water = vec3(0.04, 0.24, 0.28);
uniform vec3 mist = vec3(0.16, 0.38, 0.42);

varying vec2 pos;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1137));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	return vnoise(p) * 0.5 + vnoise(p * 2.1 + 7.3) * 0.28 + vnoise(p * 4.3 + 3.1) * 0.15 + vnoise(p * 8.7) * 0.07;
}

void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 warp = vec2(fbm(pos * 0.16 + TIME * 0.02), fbm(pos * 0.16 + 9.0 - TIME * 0.015));
	float n = fbm(pos * 0.13 + warp * 1.6 + vec2(TIME * 0.03, 0.0));
	float ripple = abs(fbm(pos * 0.55 + warp * 2.0 - TIME * 0.05) - 0.5);
	vec3 col = mix(deep, water, smoothstep(0.25, 0.65, n));
	col += vec3(0.16, 0.42, 0.40) * smoothstep(0.035, 0.0, ripple) * 0.35;
	col = mix(col, mist, smoothstep(0.52, 0.80, fbm(pos * 0.09 - warp + vec2(0.0, TIME * 0.02))) * 0.65);
	ALBEDO = pow(col, vec3(2.2));
}

shader_type spatial;
render_mode cull_disabled, specular_disabled;
// 樹冠。葉の塊のまだらと、縁のぎざぎざを雑音で作る。
uniform vec3 light_col : source_color = vec3(0.52, 0.66, 0.28);
uniform vec3 dark_col : source_color = vec3(0.17, 0.32, 0.16);
varying vec3 pos;
varying vec3 onormal;
float hash(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}
void vertex() {
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	onormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	float n = vnoise(pos * 5.5) * 0.55 + vnoise(pos * 12.0) * 0.45;
	float facing = abs(dot(NORMAL, VIEW));
	if (facing < 0.42 * smoothstep(0.35, 0.65, n)) { discard; }
	float t = smoothstep(-0.7, 0.9, onormal.y + (n - 0.5) * 1.5);
	ALBEDO = mix(dark_col, light_col, floor(t * 4.0 + 0.5) / 4.0 * 0.5 + t * 0.5);
	ROUGHNESS = 1.0;
}
void light() {
	float lit = smoothstep(-0.35, 0.35, dot(NORMAL, LIGHT));
	float att = LIGHT_IS_DIRECTIONAL ? smoothstep(0.05, 0.6, ATTENUATION) : 1.0;
	float fall = LIGHT_IS_DIRECTIONAL ? 1.0 : ATTENUATION;
	DIFFUSE_LIGHT += LIGHT_COLOR * fall * mix(vec3(0.42, 0.55, 0.66), vec3(1.0), lit * att) / PI;
}

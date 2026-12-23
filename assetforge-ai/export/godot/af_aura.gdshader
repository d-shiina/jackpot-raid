shader_type spatial;
render_mode unshaded, blend_add, cull_front, shadows_disabled, depth_draw_never;
// 強化の光の外側に立つ、炎のような輪郭。少しふくらませた裏面だけを描く。
uniform float level = 0.0;
uniform vec3 tint = vec3(0.5, 0.9, 0.8);
uniform vec3 hot = vec3(1.0, 0.52, 0.12);
uniform float size = 0.030;
uniform float calm = 1.0;
uniform float burst = 0.0;
// 光らせない所。xy = 中心、zw = 半分の大きさ（w が 0 以下なら円で、z が半径）。flat_xy なら部品の XY 面、でなければ XZ 面で測る
uniform vec4 hole_a = vec4(0.0);
uniform vec4 hole_b = vec4(0.0);
uniform bool flat_xy = false;
varying vec3 wp;
varying vec2 lp;
float outside(vec4 h) {
	if (h.z <= 0.0) { return 1.0; }
	vec2 d = abs(lp - h.xy);
	float e = h.w > 0.0 ? max(d.x - h.z, d.y - h.w) : length(d) - h.z;
	return smoothstep(0.0, 0.018, e);
}
varying float tip;
float wave(vec3 p, float t) { return sin(p.x * 31.0 + t * 2.1) * sin(p.z * 23.0 - t * 1.7) * 0.5 + sin(p.x * 13.0 - t * 1.3 + p.y * 17.0) * 0.5; }
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lp = flat_xy ? VERTEX.xy : VERTEX.xz;
	vec3 n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	tip = 0.55 + 0.45 * wave(wp, TIME);
	float k = clamp(level - 1.0, 0.0, 2.0) * 0.5 + burst * 0.6;
	vec3 push = n * size * k * (0.45 + 0.55 * tip);
	push.y += max(n.y, 0.0) * size * k * 1.3 * tip * tip;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp + push, 1.0)).xyz;
}
void fragment() {
	float l3 = clamp(level - 2.0, 0.0, 1.0);
	float l4 = clamp(level - 3.0, 0.0, 1.0);
	float on = clamp(level - 1.0, 0.0, 1.0);
	vec3 bow = 0.62 + 0.38 * cos(6.283 * (wp.x * 0.7 + wp.y * 0.5 - TIME * 0.12 + vec3(0.0, 0.33, 0.67)));
	vec3 c = mix(mix(pow(tint, vec3(2.0)), hot, 0.75 * l3 * (1.0 - tip)), pow(bow, vec3(2.4)), l4 * 0.85);
	ALBEDO = c * (on * 0.34 + l3 * 0.50 + burst * 0.5) * (0.5 + 0.5 * tip) * calm * smoothstep(0.02, 0.55, abs(dot(NORMAL, VIEW))) * outside(hole_a) * outside(hole_b);
}

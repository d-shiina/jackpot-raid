shader_type spatial;
render_mode unshaded, blend_mix, shadows_disabled, depth_draw_never;
// 強化の光。部品の表面に重ねる。段階: 1 縁と艶の走り / 2 光の筋が巡る / 3 内から燃える / 4 覚醒（虹）
uniform float level = 0.0;
uniform vec3 tint = vec3(0.5, 0.9, 0.8);
uniform vec3 hot = vec3(1.0, 0.52, 0.12);
uniform float gain = 1.0;         // 透明な部品（文字の上の水晶など）では下げる
uniform float calm = 1.0;         // リールの回転中は下げる
uniform float burst = 0.0;        // 強化した瞬間 1 → 0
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
vec3 deep(vec3 c) { return pow(c, vec3(2.4)); }
float hash(vec3 p) { p = fract(p * 0.3183 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float noise(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; lp = flat_xy ? VERTEX.xy : VERTEX.xz; }
void fragment() {
	float l1 = clamp(level, 0.0, 1.0);
	float l2 = clamp(level - 1.0, 0.0, 1.0);
	float l3 = clamp(level - 2.0, 0.0, 1.0);
	float l4 = clamp(level - 3.0, 0.0, 1.0);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	// 艶が斜めに走る。段が上がるほど間隔が詰まる
	float d = dot(wp, vec3(0.80, 0.50, -0.34));
	float w = fract(d * mix(0.55, 1.1, l2) - TIME * mix(0.22, 0.42, l2));
	float sweep = smoothstep(0.80, 0.93, w) * smoothstep(1.0, 0.95, w);
	// 光の筋: うねる等高線だけを細く光らせる
	vec3 q = wp * 9.0 + vec3(0.0, -TIME * 0.35, TIME * 0.12);
	float n = noise(q) * 0.65 + noise(q * 2.1 + 4.0) * 0.35;
	float vein = smoothstep(0.045, 0.0, abs(n - 0.5)) * (0.55 + 0.45 * sin(TIME * 2.0 + d * 9.0));
	float ember = smoothstep(0.52, 0.80, noise(wp * 5.0 + vec3(0.0, -TIME * 0.8, 0.0)));
	vec3 bow = deep(0.62 + 0.38 * cos(6.283 * (d * 0.9 - TIME * 0.12 + vec3(0.0, 0.33, 0.67)) + fres * 2.0));
	vec3 base = mix(deep(tint), bow, l4 * 0.85);
	vec3 peak = mix(mix(base, vec3(1.0), 0.12), hot, l3 * (1.0 - l4) * 0.85);
	vec3 c = base * fres * (0.45 * l1 + 0.30 * l2 + 0.35 * l3);
	c += peak * sweep * (0.50 * l1 + 0.12 * l2);
	c += peak * vein * (0.75 * l2 + 0.25 * l3);
	c += mix(base, hot, 0.75 * (1.0 - l4)) * ember * 0.42 * l3;
	c += mix(base, vec3(1.0), 0.5) * burst * (0.35 + fres);
	c *= gain * calm * outside(hole_a) * outside(hole_b);
	// 明るい石の上でも色が白く飛ばないよう、加算ではなく色を乗せる
	float a = max(c.r, max(c.g, c.b));
	ALBEDO = c / max(a, 0.001) * (1.0 + 0.5 * smoothstep(0.35, 1.0, a));
	ALPHA = clamp(a * 1.1, 0.0, 0.85);
}

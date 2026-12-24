shader_type spatial;
render_mode unshaded, shadows_disabled;
// 形のある炎。COLOR.r = 熱さ（1 芯 / 0 先）、COLOR.g = 揺れの大きさ、COLOR.b = 揺れのずれ。
uniform vec3 core : source_color = vec3(1.0, 0.95, 0.66);
uniform vec3 body : source_color = vec3(1.0, 0.70, 0.22);
uniform vec3 rim : source_color = vec3(0.96, 0.36, 0.08);
uniform vec3 tip : source_color = vec3(0.80, 0.16, 0.10);
uniform float power = 1.0;
uniform float sway = 1.0;
uniform float unit = 1.0;            // 作ったときの 1 が、いまのモデルでいくつか（全高 1 に縮めた敵は 0.15）
varying vec3 at;

void vertex() {
	vec3 v = VERTEX / unit;
	at = v;
	float p = COLOR.b * 6.283;
	float k = COLOR.g * COLOR.g * sway;
	float t = TIME * 3.2;
	v.x += k * (0.16 * sin(t - at.y * 2.1 + p) + 0.06 * sin(t * 2.3 - at.y * 4.7 + p * 2.0));
	v.z += k * 0.10 * sin(t * 0.8 - at.y * 1.9 + p * 1.7);
	v.y += k * 0.07 * sin(t * 1.7 + p);
	v += NORMAL * 0.025 * COLOR.g * sin(t * 1.9 - at.y * 5.0 + p);   // 太さも脈打つ
	VERTEX = v * unit;
}
void fragment() {
	float f = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	// 下から上へ流れる、大きな筋
	float flow = sin(at.x * 3.1 + at.z * 2.3 + sin(at.y * 1.7 - TIME * 2.6 + COLOR.b * 6.0) * 1.4) * 0.5 + 0.5;
	float h = COLOR.r * 0.80 + (f - 0.55) * 0.62 + (flow - 0.5) * 0.14 * (1.0 - COLOR.r * 0.6);
	vec3 c = mix(tip, rim, smoothstep(0.02, 0.20, h));
	c = mix(c, body, smoothstep(0.34, 0.46, h));
	c = mix(c, core, smoothstep(0.80, 1.02, h));
	ALBEDO = c * power * mix(0.95, 1.18, smoothstep(0.3, 1.0, h));
}

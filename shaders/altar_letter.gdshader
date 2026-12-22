shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;
// 停止結晶の中に浮かぶ、立体の文字（J / K / L）。上の面は明るい象牙色、側面は金。lit で灯る。見た目だけ。

uniform vec3 face = vec3(1.0, 0.97, 0.86);
uniform vec3 side = vec3(0.86, 0.58, 0.20);
uniform vec3 glow = vec3(0.3, 1.0, 0.85);   // 灯ったときに混ざる結晶の色
uniform float lit = 0.5;
uniform float gold = 0.0;                   // PERFECT の白金

varying vec3 n_obj;
varying vec3 at;

void vertex() {
	n_obj = NORMAL;
	at = VERTEX;
}

void fragment() {
	float up = smoothstep(0.5, 0.95, n_obj.z);
	float grad = clamp(at.y * 12.0 + 0.5, 0.0, 1.0);
	vec3 top = mix(face * vec3(0.90, 0.82, 0.66), face, grad);
	vec3 col = mix(side * (0.45 + 0.35 * n_obj.y), top, up);
	col = mix(col, mix(col, glow, 0.22) * 1.12, lit * up);
	col *= 0.80 + 0.28 * clamp(lit, 0.0, 1.2);
	col = mix(col, vec3(1.0, 0.94, 0.70) * (0.75 + 0.45 * up), clamp(gold, 0.0, 1.0));
	ALBEDO = pow(clamp(col, 0.0, 1.2), vec3(2.2));
}

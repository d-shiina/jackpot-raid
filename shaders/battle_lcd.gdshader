shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// 筐体の上部液晶。3D の戦場の映像と、2D の情報（敵の名前・HP・次の行動）を重ねて出す。
// 突入のときは overlay と crt を 0 にして、戦場をそのまま映した絵と同じにする（全画面へのつなぎ目を消すため）。

uniform sampler2D screen : source_color, filter_linear, repeat_disable;
uniform sampler2D overlay_tex : source_color, filter_linear, repeat_disable;
uniform float overlay = 1.0;
uniform float crt = 1.0;
uniform float power = 1.0;          // 0 で消灯
uniform float pulse = 0.0;          // 戦闘へ入る合図の光
uniform vec3 pulse_color : source_color = vec3(0.45, 1.0, 0.88);

void fragment() {
	vec3 c = texture(screen, UV).rgb;
	vec4 o = texture(overlay_tex, UV);
	vec2 p = UV * 2.0 - 1.0;
	float edge = max(abs(p.x), abs(p.y));
	// 画面の縁の落ち込みと、細い走査線、斜めのガラスの映り込み
	c *= 1.0 - crt * 0.38 * smoothstep(0.80, 1.02, edge);
	c *= 1.0 - crt * 0.045 * (0.5 + 0.5 * sin(UV.y * 720.0 * 3.14159));
	c = mix(c, o.rgb / max(o.a, 0.001), o.a * overlay);
	float glare = smoothstep(0.02, 0.0, abs(p.x * 0.55 - p.y * 0.35 + 0.75) - 0.12) * 0.05;
	c += crt * glare;
	c = mix(vec3(0.012, 0.03, 0.035), c, power);
	c += pulse * pulse_color * (0.10 + 0.55 * smoothstep(0.55, 1.0, edge));
	ALBEDO = c;
}

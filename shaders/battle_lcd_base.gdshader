shader_type canvas_item;
// 液晶の映像の合成（BattleLcd3D の add_overlay）。戦場 → 空や粒 → 題字、の順に重ねた 1 枚。この上に、画面全体の 2D の効果が掛かる。
render_mode unshaded, blend_disabled;

uniform sampler2D field : source_color, filter_linear, repeat_disable;
uniform sampler2D inside : source_color, filter_linear, repeat_disable;
uniform sampler2D front : source_color, filter_linear, repeat_disable;
uniform vec3 tint = vec3(1.0);
uniform float inside_amount = 0.0;
uniform float inside_cover = 0.0;
uniform float front_amount = 0.0;

void fragment() {
	// 光の強さのまま足してから、画面の値へ戻す
	vec3 c = texture(field, UV).rgb * tint;
	if (inside_amount > 0.0) {
		c = c * (1.0 - inside_cover) + texture(inside, UV).rgb;
	}
	if (front_amount > 0.0) {
		vec4 f = texture(front, UV);
		c = mix(c, f.rgb, f.a);
	}
	COLOR = vec4(pow(clamp(c, 0.0, 1.0), vec3(1.0 / 2.2)), 1.0);
}

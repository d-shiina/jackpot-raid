shader_type canvas_item;
// パネルの背後だけをぼかして、少し暗くする（背景の局所的なぼかし）。

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float amount = 2.6;
uniform float dim = 0.30;
uniform float radius = 12.0;

void fragment() {
	vec2 size = 1.0 / fwidth(UV);
	vec2 p = (UV - 0.5) * size;
	vec2 q = abs(p) - size * 0.5 + radius;
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
	vec3 c = textureLod(screen, SCREEN_UV, amount).rgb;
	COLOR = vec4(mix(c, vec3(0.0), dim), 1.0 - smoothstep(-1.0, 0.5, d));
}

shader_type canvas_item;
// パスワードの画面の地。暗い赤に走査線。点くとき（power 0 → 1）は、中央の横線から上下に開く。

uniform float power = 0.0;
uniform float wrong = 0.0;
uniform bool linear_out = false;

void fragment() {
	float open = smoothstep(0.0, 0.03, power * 0.55 - abs(UV.y - 0.5));
	vec2 d = UV - 0.5;
	vec3 col = mix(vec3(0.16, 0.035, 0.075), vec3(0.035, 0.012, 0.03), smoothstep(0.1, 0.75, length(d)));
	col += vec3(0.30, 0.02, 0.02) * wrong;
	col *= 0.80 + 0.20 * step(0.5, fract(UV.y * 180.0));
	col += vec3(0.10, 0.045, 0.02) * smoothstep(0.06, 0.0, abs(fract(UV.y - TIME * 0.12) - 0.5));
	col += vec3(1.0, 0.75, 0.4) * smoothstep(0.012, 0.0, abs(abs(UV.y - 0.5) - power * 0.55)) * (1.0 - power);
	if (linear_out) {
		col = pow(col, vec3(2.2));
	}
	COLOR = vec4(col, open);
}

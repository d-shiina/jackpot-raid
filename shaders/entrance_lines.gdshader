shader_type canvas_item;
// 登場シーンの集中線。中央は抜いて、人物に重ねない。

uniform float strength = 0.0;
uniform vec3 tint = vec3(1.0, 0.94, 0.74);
uniform vec2 hole = vec2(0.27, 0.52);
uniform bool linear_out = false;

float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

void fragment() {
	vec2 p = UV - 0.5;
	float ang = atan(p.y * 0.5625, p.x) / 6.2831853 + 0.5;
	float beat = floor(TIME * 14.0);
	float a = 0.0;
	for (int i = 0; i < 2; i++) {
		float n = i == 0 ? 90.0 : 160.0;
		float id = floor(ang * n);
		float h = hash(id + beat * 3.7 + float(i) * 51.0);
		float w = 0.5 - abs(fract(ang * n) - 0.5);
		float from = 1.0 + h * 0.7;
		a += step(0.45, h) * smoothstep(0.0, 0.22, w) * smoothstep(from, from + 0.7, length(p / hole));
	}
	vec3 col = tint;
	if (linear_out) {
		col = pow(col, vec3(2.2));
	}
	COLOR = vec4(col, min(a, 1.0) * strength);
}

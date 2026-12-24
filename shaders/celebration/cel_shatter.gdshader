shader_type canvas_item;
// 元の世界の写しを、ガラスのようなかけらにして手前へ飛ばす。UV = 写しの位置、CUSTOM0 = かけらの中心（画面座標 0〜1）、COLOR = 乱数と縁。
render_mode unshaded;

uniform sampler2D shot : repeat_disable, filter_linear;
uniform float t = 0.0;             // 解放からの秒数
uniform float aspect = 1.7778;
uniform vec2 view = vec2(1920.0, 1080.0);
uniform vec3 color = vec3(1.0, 0.95, 0.8);
uniform bool linear_canvas = false;

varying float edge;
varying float fade;
varying float glint;

void vertex() {
	vec2 c = CUSTOM0.xy;
	vec4 s = COLOR;
	vec2 p = (c - 0.5) * vec2(aspect, 1.0);
	float d = length(p);
	// 中心から外へ、順にはがれる
	float age = max(0.0, t - d * 0.10 - s.r * 0.05);
	float z = 1.0 + age * mix(0.6, 3.6, s.g) + age * age * 2.2;   // 手前へ迫る
	float ang = age * (s.b - 0.5) * 7.0;
	float tilt = cos(age * mix(2.0, 8.0, s.r));
	vec2 local = (UV - c) * vec2(aspect, 1.0);
	local = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang))) * vec2(local.x * tilt, local.y);
	vec2 q = (p + local) * z + vec2(0.0, 0.55 * age * age);
	VERTEX = (q / vec2(aspect, 1.0) + 0.5) * view;
	edge = s.a;
	glint = pow(abs(1.0 - abs(tilt)), 2.0) * 0.9;
	fade = 1.0 - smoothstep(0.35, 0.95, age);
}

void fragment() {
	vec3 c = texture(shot, UV).rgb;
	if (linear_canvas) {
		c = pow(max(c, vec3(0.0)), vec3(1.0 / 2.2));
	}
	float line = smoothstep(0.10, 0.0, edge);
	c = c * (0.95 + glint) + color * (line * 0.95 + glint * 0.30);
	COLOR = vec4(linear_canvas ? pow(max(c, vec3(0.0)), vec3(2.2)) : c, fade);
}

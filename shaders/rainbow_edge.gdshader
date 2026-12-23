shader_type canvas_item;
// 虹 7 のテンパイ中、画面の縁だけをめぐる虹の光。中央（リール）には何も描かない。見た目だけ。
render_mode unshaded, blend_add;

uniform float amount = 0.0;
uniform float time = 0.0;
uniform float aspect = 1.7778;
uniform bool linear_canvas = false;

vec3 hue(float h) { return clamp(abs(mod(h * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0); }

void fragment() {
	vec2 q = min(UV, 1.0 - UV) * vec2(aspect, 1.0);
	float d = min(q.x, q.y);                          // 画面の端からの距離（高さ = 1）
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0);
	float a = atan(p.y, p.x) / 6.28318;
	float glow = exp(-d * 13.0) + 0.7 * smoothstep(0.012, 0.0, d);
	float run = 0.65 + 0.35 * cos((a * 2.0 - time * 0.35) * 6.28318);
	vec3 c = hue(a * 2.0 - time * 0.18) * glow * run * smoothstep(0.24, 0.08, d);
	c = min(c, vec3(1.0)) * amount;
	COLOR = vec4(linear_canvas ? pow(c, vec3(2.2)) : c, 1.0);
}

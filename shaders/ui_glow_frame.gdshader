shader_type canvas_item;
render_mode blend_add;
// 選択中の細い金の発光。sweep を 0→1 に動かすと、光が枠線を一周する（強化成功）。

uniform vec2 rect_size = vec2(200.0, 100.0);
uniform float margin = 24.0;
uniform float radius = 14.0;
uniform vec3 tint = vec3(1.0, 0.86, 0.50);
uniform float strength = 1.0;
uniform float sweep = -1.0;
uniform bool linear_out = false;

void fragment() {
	vec2 full = rect_size + vec2(margin * 2.0);
	vec2 p = UV * full - full * 0.5;
	vec2 q = abs(p) - rect_size * 0.5 + radius;
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
	float line = exp(-abs(d) * 0.9);
	float halo = exp(-max(d, 0.0) * 0.16) * step(0.0, d) * 0.35;
	float pulse = 0.78 + 0.22 * sin(TIME * 3.2);
	float a = (line + halo) * pulse * strength;
	if (sweep >= 0.0) {
		float ang = atan(p.y, p.x) / 6.2831853 + 0.5;
		float k = abs(fract(ang - sweep + 0.5) - 0.5);
		a += exp(-k * k * 900.0) * exp(-abs(d) * 0.25) * 2.2;
	}
	vec3 col = tint * a;
	if (linear_out) {
		col = pow(col, vec3(2.2));
	}
	COLOR = vec4(col, 1.0);
}

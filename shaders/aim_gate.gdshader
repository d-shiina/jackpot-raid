shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// 刻印した絵柄が窓に入る前の合図（AimAssist）。左右の端から光が寄り、真ん中で合わさると絵柄が入ってくる。
uniform float near = 0.0;    // 0 出始め 〜 1 窓に入る
uniform float aspect = 10.0;
uniform vec3 color = vec3(1.0, 0.86, 0.45);

void fragment() {
	vec2 q = vec2(abs(UV.x - 0.5) * 2.0, (UV.y - 0.5) * 2.0);
	float head = 1.0 - near;                                    // 光の先端（1 端 〜 0 真ん中）
	float d = q.x - head;
	float tail = step(0.0, d) * exp(-d * 3.2);                  // 通ったあとに尾を引く
	float body = tail * exp(-q.y * q.y * 26.0) * 0.75;
	vec2 g = vec2(d * aspect * 0.5, q.y * 0.5);
	float spark = exp(-dot(g, g) * 22.0);
	float a = clamp((body + spark) * smoothstep(0.0, 0.12, near), 0.0, 1.0);
	vec3 col = mix(color, vec3(1.0, 0.98, 0.90), spark);
	ALBEDO = pow(col, vec3(2.2));
	ALPHA = a;
}

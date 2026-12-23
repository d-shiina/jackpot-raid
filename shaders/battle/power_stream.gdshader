shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
// 筐体の核から主人公へ流れる力の帯。UV.x = 核 0 → 主人公 1、UV.y = 帯の幅、COLOR = 色と濃さ
uniform float head = 0.0;
uniform float tail = 0.0;
uniform float flow = 0.0;
void fragment() {
	float x = abs(UV.y * 2.0 - 1.0);
	float body = smoothstep(head, head - 0.10, UV.x) * smoothstep(tail - 0.02, tail + 0.16, UV.x);
	float core = smoothstep(0.30, 0.05, x);
	float halo = exp(-x * x * 5.0) * smoothstep(1.0, 0.7, x);
	// 主人公へ向かって走る濃淡と、先頭の強い光
	float run = 0.55 + 0.45 * sin((UV.x * 5.0 - flow) * 6.2832);
	float tip = exp(-abs(head - 0.08 - UV.x) * 16.0) * step(head, 1.2);
	vec3 col = COLOR.rgb * halo * (0.45 + 0.45 * run) + mix(COLOR.rgb, vec3(1.0), 0.6) * core * (0.45 * run + 0.9 * tip);
	ALBEDO = pow(max(col * body * COLOR.a, vec3(0.0)), vec3(2.2));
}

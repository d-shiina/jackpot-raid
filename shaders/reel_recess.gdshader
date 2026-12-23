shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never, blend_premul_alpha;
// リールの窓にはまった薄い保護ガラス。上のふちの影（奥にあることが分かる遮蔽）と、3 つの窓を通してつながる淡い映り込み。
// 絵柄のある中央の色は変えない。

uniform vec2 half_size = vec2(0.232, 0.420);
uniform float strength = 0.50;
uniform float glass = 0.040;
uniform float center_x = 0.0;       // 3 つの窓の中での横の位置（映り込みを 1 枚のガラスとしてつなげる）

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * half_size;
	vec2 q = half_size - abs(p);
	float top = half_size.y + p.y;
	float a = max(smoothstep(0.014, 0.0, q.x) * 0.55, smoothstep(0.020, 0.0, q.y) * 0.6);
	a = max(a, smoothstep(0.050, 0.0, top) * 0.9) * strength;
	float d = (p.x + center_x) + p.y * 0.55;
	float sheen = smoothstep(-0.62, -0.50, d) * smoothstep(-0.26, -0.40, d) + 0.6 * smoothstep(-0.20, -0.17, d) * smoothstep(-0.10, -0.13, d);
	float lip = smoothstep(0.0035, 0.0, abs(q.x - 0.004)) + smoothstep(0.0035, 0.0, abs(top - 0.004));
	vec3 add = vec3(0.80, 0.94, 1.0) * (glass * sheen * smoothstep(half_size.y, -half_size.y, p.y) + 0.030 * lip);
	ALBEDO = vec3(0.006, 0.012, 0.014) * a + add * (1.0 - a);
	ALPHA = a;
}

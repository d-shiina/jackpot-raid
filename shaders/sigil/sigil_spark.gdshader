shader_type spatial;
// 魔法陣の粒（GPUParticles3D の描画用）。進む向きに伸びる光の筋、丸い光、三角のかけら。見た目だけ。
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform int shape = 0;           // 0 丸 / 1 筋 / 2 かけら
uniform float power = 2.0;
uniform float energy = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float a;
	if (shape == 0) {
		float r = length(p);
		a = exp(-r * r * 5.0) * (1.0 - smoothstep(0.7, 1.0, r)) + 0.6 * exp(-r * r * 40.0);
	} else if (shape == 1) {
		a = exp(-p.x * p.x * 9.0) * (1.0 - p.y * p.y);
	} else {
		// 枠だけが光る三角のかけら
		float d = max(abs(p.x) * 0.866 + p.y * 0.5, -p.y) - 0.5;
		a = smoothstep(0.02, -0.04, d) * 0.22 + smoothstep(0.10, 0.0, abs(d));
	}
	ALBEDO = pow(max(COLOR.rgb * a * power * energy * COLOR.a, vec3(0.0)), vec3(2.2));
}

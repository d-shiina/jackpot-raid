shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_add;
// PERFECT で止めたリールの判定ラインの光（PerfectLine3D）。link が 1 のときだけ、リールの間もつなぐ。
uniform vec3 level = vec3(0.0);
uniform float link = 0.0;

void fragment() {
	float x = UV.x * 3.0;
	int i = int(clamp(floor(x), 0.0, 2.0));
	float f = fract(x);
	float own = level[i];
	float side = f < 0.5 ? level[max(i - 1, 0)] : level[min(i + 1, 2)];
	float edge = smoothstep(0.0, 0.05, min(f, 1.0 - f));
	float a = own * mix(edge, 1.0, link * step(0.001, side));
	float y = abs(UV.y - 0.5) * 2.0;
	float core = exp(-y * y * 60.0);
	float halo = exp(-y * 4.5) * 0.45 * (1.0 - smoothstep(0.8, 1.0, y));
	vec3 col = vec3(1.0, 0.98, 0.90) * core + vec3(1.0, 0.76, 0.30) * halo;
	ALBEDO = col * a;
}

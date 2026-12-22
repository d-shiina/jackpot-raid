shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 tint = vec3(1.0, 0.92, 0.4);
uniform float power = 1.0;
void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);
	float core = smoothstep(0.24, 0.06, x);
	float halo = exp(-x * x * 5.0) * smoothstep(1.0, 0.7, x);
	vec3 col = tint * halo * 0.75 + mix(tint, vec3(1.0), 0.85) * core * 1.25;
	ALBEDO = pow(max(col * power * COLOR.a, vec3(0.0)), vec3(2.2));
}

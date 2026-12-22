shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
// 停止結晶を押したときに広がる光の波紋。

uniform vec3 color = vec3(0.6, 1.0, 0.92);
uniform float t = 1.0;             // 0..1（1 で消える）

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float at = 0.40 + 0.56 * (1.0 - pow(1.0 - t, 2.2));
	float w = mix(0.10, 0.02, t);
	float g = smoothstep(w, 0.0, abs(r - at)) + 0.5 * smoothstep(w * 0.6, 0.0, abs(r - at * 0.82));
	ALBEDO = pow(clamp(color * g * (1.0 - t) * 1.3, 0.0, 1.4), vec3(2.2));
}

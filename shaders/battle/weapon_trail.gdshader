shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// 武器の軌跡の帯。COLOR.a = 新しさ（1 が刃）、UV.y = 根元 0 → 刃先 1
uniform vec3 tint = vec3(0.4, 1.0, 0.85);
void fragment() {
	float life = COLOR.a;
	float edge = smoothstep(0.72, 0.98, UV.y);
	float s = sin(UV.y * 41.0) * 0.5 + 0.5;
	vec3 col = tint * (0.22 + 0.40 * s) * UV.y * life + mix(tint, vec3(1.0), 0.6) * edge * life * life * 1.3;
	ALBEDO = pow(max(col, vec3(0.0)), vec3(2.2));
}

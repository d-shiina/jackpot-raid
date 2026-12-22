shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, shadows_disabled;
// 当たった瞬間、体の縁から光が走る（体の材質の上に重ねる）
uniform vec3 tint = vec3(1.0);
uniform float amount = 0.0;
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.5);
	ALBEDO = pow(max(mix(tint, vec3(1.0), 0.15) * amount * (0.10 + rim * 0.85), vec3(0.0)), vec3(2.2));
}

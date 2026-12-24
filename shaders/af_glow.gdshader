shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform float power = 1.25;
void fragment() {
	float f = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 c = pow(clamp(COLOR.rgb, vec3(0.0), vec3(1.0)), vec3(1.0));
	ALBEDO = mix(c * 0.75, mix(c, vec3(1.0), 0.16), smoothstep(0.45, 0.95, f)) * power * (0.92 + 0.08 * sin(TIME * 1.6));
}

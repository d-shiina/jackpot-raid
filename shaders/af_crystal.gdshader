shader_type spatial;
render_mode specular_disabled;
// 遺跡の水晶。頂点の色に根元から先への明るさが入っている。面ごとの照り返しと、内側から透ける光を足す。
uniform float inner = 0.55;
void fragment() {
	vec3 c = pow(clamp(COLOR.rgb, vec3(0.0), vec3(1.0)), vec3(1.0));
	vec3 r = reflect(-VIEW, NORMAL);
	float face = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float sky = smoothstep(0.25, 0.40, r.y);
	float hot = smoothstep(0.62, 0.70, r.y) * smoothstep(0.96, 0.88, r.y);
	c = mix(c * 0.72, c * 1.12, sky) + mix(c, vec3(1.0), 0.6) * hot * 0.35;
	c = mix(c, mix(c, vec3(1.0), 0.45), smoothstep(0.55, 0.95, 1.0 - face) * 0.7);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	EMISSION = c * inner * (0.94 + 0.06 * sin(TIME * 1.3));
}
void light() {
	float lit = smoothstep(-0.10, 0.25, dot(NORMAL, LIGHT));
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * mix(0.25, 1.0, lit) * ATTENUATION;
}

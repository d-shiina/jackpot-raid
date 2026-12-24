shader_type spatial;
render_mode specular_disabled, cull_disabled;
// 草木の葉。頂点の色に葉ごとの明るさ、法線にかたまりの向きが入っている（葉 1 枚ずつではなく、かたまりとして陰影が付く）。
uniform float sway = 0.035;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float k = sway * clamp(abs(VERTEX.y), 0.0, 1.5);
	VERTEX.xz += vec2(sin(TIME * 1.3 + w.x * 0.9 + w.y * 1.4), cos(TIME * 1.1 + w.z * 1.1 + w.y)) * k + sin(TIME * 4.1 + w.x * 7.0 + w.y * 9.0) * k * 0.25;
}
void fragment() {
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz * 0.001 + (FRONT_FACING ? NORMAL : -NORMAL));
	vec3 c = clamp(COLOR.rgb, vec3(0.0), vec3(1.0));
	ALBEDO = c;
	ROUGHNESS = 1.0;
	EMISSION = c * vec3(0.10, 0.12, 0.12);
}
void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = smoothstep(-0.10, 0.12, ndl) * 0.7 + smoothstep(0.35, 0.55, ndl) * 0.3;
	vec3 through = ALBEDO * 0.35 * smoothstep(0.1, -0.6, ndl);          // 葉を透ける光
	vec3 dark = LIGHT_IS_DIRECTIONAL ? vec3(0.21, 0.26, 0.33) : vec3(0.0);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * (mix(dark, vec3(1.0), lit * ATTENUATION) + through * ATTENUATION);
}

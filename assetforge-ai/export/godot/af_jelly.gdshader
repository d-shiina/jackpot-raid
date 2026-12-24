shader_type spatial;
render_mode specular_disabled;
// 水のしずくのような体。中が透けて見えるように、奥の色・芯の光・ふちの光を塗り分ける（実際には透けない）。COLOR.r = 高さ（0 下 / 1 上）。
uniform vec3 deep : source_color = vec3(0.05, 0.34, 0.36);
uniform vec3 body : source_color = vec3(0.16, 0.66, 0.56);
uniform vec3 lit : source_color = vec3(0.70, 0.95, 0.70);
uniform float charge = 0.0;        // 溜まった力（0〜1）。芯が明るくなる

void fragment() {
	float f = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float low = 1.0 - COLOR.r;
	vec3 c = mix(deep, body, smoothstep(0.10, 0.75, f * 0.75 + low * 0.35));
	c = mix(c, lit, smoothstep(0.45, 1.05, f * 0.45 + low * 0.62) * (0.52 + 0.35 * charge));   // 下のほうに光がたまる
	float edge = smoothstep(0.42, 0.30, f) * smoothstep(0.06, 0.20, f);                       // 水の膜のふち
	c = mix(c, lit, edge * 0.40);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	EMISSION = c * (0.20 + 0.20 * low + 0.45 * charge * smoothstep(0.5, 1.0, f));
}
void light() {
	float ndl = dot(NORMAL, LIGHT);
	float l = smoothstep(-0.35, 0.45, ndl);                      // 回りこむ、やわらかい光
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * (0.35 + 0.65 * l);
	float hot = (LIGHT_IS_DIRECTIONAL ? 1.0 : 0.0) * smoothstep(0.984, 0.990, dot(normalize(LIGHT + VIEW), NORMAL));
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * hot * 1.6;
}

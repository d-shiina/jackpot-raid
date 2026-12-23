shader_type spatial;
render_mode specular_disabled;
// 手塗りのテクスチャに、はっきりした 2 段の光・冷たい影・縁の光を付ける。
uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic;
uniform int kind = 0;             // 0 石 / 1 金属 / 2 七宝 / 3 葉
uniform vec3 shade = vec3(0.50, 0.60, 0.80);
uniform vec3 sun = vec3(1.0, 0.96, 0.86);
uniform float lift = 1.0;
void fragment() {
	vec3 c = texture(paint, UV).rgb * lift;
	vec3 r = reflect(-VIEW, NORMAL);
	float up = NORMAL.y * 0.5 + 0.5;
	if (kind == 1) {              // 金属: 空と地面が映ったような、幅の広い塗りの帯
		float sky = smoothstep(0.30, 0.42, r.y);
		float hot = smoothstep(0.62, 0.70, r.y) * smoothstep(0.92, 0.86, r.y);
		float low = smoothstep(-0.05, -0.25, r.y);
		c = c * (0.86 + 0.34 * sky) + vec3(1.0, 0.93, 0.74) * hot * 0.22;
		c = mix(c, c * vec3(0.62, 0.52, 0.60), low * 0.6);
	} else if (kind == 2) {       // 七宝: なめらかな艶
		float hot = smoothstep(0.70, 0.76, r.y) * smoothstep(0.95, 0.90, r.y);
		c = c * (0.92 + 0.22 * smoothstep(0.2, 0.7, r.y)) + vec3(0.60, 0.80, 1.0) * hot * 0.16;
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
	EMISSION = c * mix(vec3(0.05, 0.07, 0.10), vec3(0.10, 0.11, 0.11), up);
}
void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = smoothstep(0.02, 0.14, ndl) * 0.82 + smoothstep(0.45, 0.60, ndl) * 0.18;
	vec3 c = LIGHT_COLOR / PI;
	vec3 dark = LIGHT_IS_DIRECTIONAL ? shade * 0.42 * c : vec3(0.0);
	DIFFUSE_LIGHT += mix(dark, sun * c, lit * ATTENUATION);
	float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	DIFFUSE_LIGHT += c * ATTENUATION * smoothstep(0.66, 0.74, fres) * smoothstep(0.0, 0.3, ndl) * 0.45;
}

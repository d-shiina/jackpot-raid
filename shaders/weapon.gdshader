shader_type spatial;
render_mode specular_disabled, ambient_light_disabled;
// 主人公が持つ武器。陰の境目・陰の色・縁の光は、主人公の服（hero_cloth）と敵（af_figure）にそろえる。
// COLOR.r = 金属の度合い（石と布 0、七宝 .35、金属 1）

#include "hero_light.gdshaderinc"

uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 shade_tone = vec3(0.31, 0.36, 0.44);
uniform float rim = 0.30;

varying float metal;

void vertex() {
	metal = COLOR.r;
}

void fragment() {
	vec3 c = texture(paint, UV).rgb;
	vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	// 金属は、空と地面が映ったような幅の広い塗りの帯
	float h = dot(reflect(-VIEW, NORMAL), up);
	float sky = smoothstep(0.30, 0.42, h);
	float hot = smoothstep(0.62, 0.70, h) * smoothstep(0.96, 0.88, h);
	float low = smoothstep(-0.05, -0.25, h);
	c = mix(c, c * (0.88 + 0.30 * sky) * mix(vec3(1.0), vec3(0.70, 0.62, 0.68), low * 0.6), metal);
	vec3 col = c * studio(NORMAL, up, shade_tone, -0.45, 0.95);
	col += mix(c, vec3(1.0), 0.5) * hot * metal * 0.16;
	col += rim_light(c, NORMAL, VIEW, up, rim);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	EMISSION = col * figure_studio;
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * smoothstep(0.10, 0.30, dot(NORMAL, LIGHT)) * lamp / PI;
}

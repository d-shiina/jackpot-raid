shader_type spatial;
render_mode cull_back, ambient_light_disabled;
// 主人公の肌。耳・首・額と、顔の正面（目・まゆ・口の層を重ねる）で同じ色と陰にする。

#include "hero_light.gdshaderinc"

uniform vec4 skin : source_color = vec4(0.925, 0.740, 0.600, 1.0);
uniform vec4 shadow : source_color = vec4(0.76, 0.52, 0.39, 1.0);
uniform vec4 scalp : source_color = vec4(0.200, 0.125, 0.100, 1.0);
uniform vec4 blush : source_color = vec4(0.93, 0.50, 0.40, 1.0);
uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_transparent;
uniform bool is_face = false;
uniform float blush_amount = 0.17;

varying vec3 mark;

void vertex() {
	mark = COLOR.rgb;
}

void fragment() {
	vec3 c = skin.rgb;
	c = mix(c, shadow.rgb, clamp(0.5 - mark.r, 0.0, 0.5) * 1.1);
	float ink = 0.0;
	if (is_face) {
		vec2 q = vec2((abs(UV.x - 0.490) - 0.262) / 0.105, (UV.y - 0.755) / 0.125);
		c = mix(c, blush.rgb, exp(-dot(q, q) * 1.8) * blush_amount);
		vec4 p = texture(paint, UV);
		c = mix(c, p.rgb, p.a);
		ink = p.a;
	}
	// 髪の下: 肌 → 赤みの陰 → 頭皮
	c = mix(c, shadow.rgb * 0.8, smoothstep(0.0, 0.5, mark.g));
	c = mix(c, scalp.rgb, smoothstep(0.4, 1.0, mark.g)) * tint.rgb;
	vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	float d = dot(NORMAL, studio_key(up));
	float lit = smoothstep(-0.55, 0.75, d);
	// 陰は赤みへ寄せ、境目にも少し赤みを出す
	vec3 light = studio(NORMAL, up, vec3(0.50, 0.365, 0.345), -0.55, 0.75);
	light += vec3(0.06, 0.018, 0.0) * lit * (1.0 - lit) * 2.0;
	vec3 col = c * mix(light, key_color, ink * 0.5);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	col += shadow.rgb * edge * 0.08 * (1.0 - mark.g) * (1.0 - ink);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION = col * figure_studio;
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * smoothstep(-0.60, 1.0, dot(NORMAL, LIGHT)) * lamp / PI;
}

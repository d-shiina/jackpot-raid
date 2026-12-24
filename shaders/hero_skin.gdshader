shader_type spatial;
render_mode cull_back, ambient_light_disabled;
// 主人公の肌。耳・首・額と、顔の正面（目・まゆ・口の層を重ねる）で同じ色と陰にする。

#include "hero_light.gdshaderinc"

uniform vec4 skin : source_color = vec4(0.905, 0.742, 0.605, 1.0);
uniform vec4 shadow : source_color = vec4(0.76, 0.52, 0.39, 1.0);
uniform vec4 scalp : source_color = vec4(0.200, 0.125, 0.100, 1.0);
uniform vec4 blush : source_color = vec4(0.93, 0.50, 0.40, 1.0);
uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_transparent;
uniform bool is_face = false;
uniform float blush_amount = 0.17;

varying vec4 mark;

// 顎の下と首の上は、光がどこから来ても 1 つの影にする（首だけ明るいと、もう 1 つの顎に見える）
float chin_shadow(float r) {
	return smoothstep(0.22, 0.40, 0.5 - r);
}

void vertex() {
	mark = COLOR;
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
	// 肌は光が少し通るので、陰と影のふちが赤みへ寄る
	float lit = smoothstep(-0.35, 0.85, dot(NORMAL, soft_key(up, VIEW)));
	float chin = chin_shadow(mark.r);
	vec3 light = mix(vec3(0.50, 0.385, 0.33) * mix(0.85, 1.1, dot(NORMAL, up) * 0.5 + 0.5), key_color, lit);
	light += vec3(0.05, 0.012, 0.0) * lit * (1.0 - lit) * 2.0;
	light = mix(light, vec3(0.80, 0.68, 0.62), chin);
	light *= nook(mark.a, 1.35, vec3(0.36, 0.22, 0.15));
	vec3 col = c * mix(light, key_color, ink * 0.35);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	col += shadow.rgb * edge * 0.05 * (1.0 - chin) * (1.0 - mark.g) * (1.0 - ink);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION = col * figure_studio;
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * smoothstep(-0.60, 1.0, dot(NORMAL, LIGHT)) * lamp / PI * (1.0 - 0.8 * chin_shadow(mark.r));
}

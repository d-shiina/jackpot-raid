shader_type spatial;
render_mode cull_disabled, ambient_light_disabled;
// 主人公の髪。色・溝の暗さ・毛筋・つや・縁の光を、光の向きに合わせて出す。
// TANGENT = 毛の流れ、COLOR = (溝 0〜平ら .5〜峰 1, 毛筋の濃淡, つむじ 0〜毛先 1, 開け具合)

#include "hero_light.gdshaderinc"

uniform vec4 base : source_color = vec4(0.318, 0.243, 0.202, 1.0);
uniform vec4 deep : source_color = vec4(0.200, 0.138, 0.108, 1.0);
uniform vec4 gloss : source_color = vec4(0.86, 0.70, 0.58, 1.0);
uniform vec4 tint : source_color = vec4(1.0);
uniform float groove = 0.55;
uniform float streak = 0.13;
uniform float shine = 0.12;
uniform float shine_width = 16.0;
uniform float shine_shift = -0.12;
uniform float rim = 0.10;

varying vec3 flow;
varying vec4 mark;

void vertex() {
	flow = normalize((MODELVIEW_MATRIX * vec4(TANGENT, 0.0)).xyz);
	mark = COLOR;
}

void fragment() {
	float ridge = mark.r - 0.5;
	vec3 c = base.rgb * (1.0 + (mark.g - 0.5) * 2.0 * streak);
	c = mix(c, deep.rgb, clamp(-ridge * 2.0, 0.0, 1.0) * groove);
	c *= 1.0 + max(ridge, 0.0) * 0.5;
	c *= mix(1.16, 0.90, smoothstep(0.1, 1.0, mark.b)) * tint.rgb;
	vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 key = soft_key(up, VIEW);
	vec3 light = mix(vec3(0.36, 0.31, 0.30) * mix(0.85, 1.1, dot(NORMAL, up) * 0.5 + 0.5), key_color, smoothstep(-0.35, 1.0, dot(NORMAL, key)));
	vec3 col = c * light * nook(mark.a, 1.6, vec3(0.16, 0.12, 0.10));
	// 流れに直角な、帯のつや
	vec3 t = normalize(flow + NORMAL * (shine_shift + (mark.g - 0.5) * 0.16));
	float s = pow(max(1.0 - pow(dot(t, normalize(key + VIEW)), 2.0), 0.0), shine_width);
	col += gloss.rgb * s * shine * smoothstep(0.0, 0.5, dot(NORMAL, key)) * smoothstep(0.30, 0.65, mark.r);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	col += gloss.rgb * edge * rim * clamp(dot(NORMAL, up) * 0.5 + 0.5, 0.0, 1.0) * smoothstep(0.3, 0.6, mark.r);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION = col * figure_studio;
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * smoothstep(-0.35, 1.0, dot(NORMAL, LIGHT)) * lamp / PI;
}

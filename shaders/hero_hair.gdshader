shader_type spatial;
render_mode cull_disabled, ambient_light_disabled;
// 主人公の髪。色・溝の暗さ・毛筋・つや・縁の光を、光の向きに合わせて出す。
// TANGENT = 毛の流れ、COLOR = (溝 0〜平ら .5〜峰 1, 毛筋の濃淡, つむじ 0〜毛先 1)

#include "hero_light.gdshaderinc"

uniform vec4 base : source_color = vec4(0.310, 0.215, 0.172, 1.0);
uniform vec4 deep : source_color = vec4(0.150, 0.088, 0.075, 1.0);
uniform vec4 gloss : source_color = vec4(0.86, 0.70, 0.58, 1.0);
uniform vec4 tint : source_color = vec4(1.0);
uniform float groove = 0.75;
uniform float streak = 0.22;
uniform float shine = 0.10;
uniform float shine_width = 26.0;
uniform float shine_shift = -0.12;
uniform float rim = 0.10;

varying vec3 flow;
varying vec3 mark;

void vertex() {
	flow = normalize((MODELVIEW_MATRIX * vec4(TANGENT, 0.0)).xyz);
	mark = COLOR.rgb;
}

void fragment() {
	float ridge = mark.r - 0.5;
	vec3 c = base.rgb * (1.0 + (mark.g - 0.5) * 2.0 * streak);
	c = mix(c, deep.rgb, clamp(-ridge * 2.0, 0.0, 1.0) * groove);
	c *= 1.0 + max(ridge, 0.0) * 0.5;
	c *= tint.rgb;
	vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 key = studio_key(up);
	vec3 col = c * studio(NORMAL, up, vec3(0.27, 0.20, 0.22), -0.45, 1.05);
	// 流れに直角な、帯のつや
	vec3 t = normalize(flow + NORMAL * (shine_shift + (mark.g - 0.5) * 0.22));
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

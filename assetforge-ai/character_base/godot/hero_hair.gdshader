shader_type spatial;
render_mode cull_disabled;
// 主人公の髪。色・溝の暗さ・毛筋・つや・縁の光を、光の向きに合わせて出す。
// TANGENT = 毛の流れ、COLOR = (溝 0〜平ら .5〜峰 1, 毛筋の濃淡, つむじ 0〜毛先 1)

uniform vec4 base : source_color = vec4(0.310, 0.215, 0.172, 1.0);
uniform vec4 deep : source_color = vec4(0.150, 0.088, 0.075, 1.0);
uniform vec4 gloss : source_color = vec4(0.86, 0.70, 0.58, 1.0);
uniform vec4 tint : source_color = vec4(1.0);
uniform float groove = 0.75;
uniform float streak = 0.22;
uniform float shine = 0.038;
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
	ALBEDO = c * tint.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	EMISSION = gloss.rgb * edge * rim * clamp(NORMAL.y * 0.5 + 0.5, 0.0, 1.0) * smoothstep(0.3, 0.6, mark.r);
}

void light() {
	float d = dot(NORMAL, LIGHT);
	float lit = smoothstep(-0.45, 1.05, d);
	vec3 tone = mix(vec3(0.34, 0.24, 0.24), vec3(1.0), lit);
	DIFFUSE_LIGHT += LIGHT_COLOR * mix(0.25, 1.0, ATTENUATION) * tone / PI;
	// 流れに直角な、帯のつや
	vec3 t = normalize(flow + NORMAL * (shine_shift + (mark.g - 0.5) * 0.22));
	vec3 h = normalize(LIGHT + VIEW);
	float s = pow(max(1.0 - pow(dot(t, h), 2.0), 0.0), shine_width);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * gloss.rgb * s * shine * smoothstep(0.0, 0.5, d) * smoothstep(0.30, 0.65, mark.r);
}

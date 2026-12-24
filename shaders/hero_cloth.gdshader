shader_type spatial;
render_mode cull_disabled, ambient_light_disabled;
// 主人公の服と装備。画像は素材の色だけを持ち、陰・くぼみ・金属の照り・宝石の光はここで付ける。
// paint = 色、stuff = (粗さ, 金属, 宝石)、COLOR.r = くぼみ 0〜平ら .5〜出っ張り 1、COLOR.a = 開け具合

#include "hero_light.gdshaderinc"

uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D stuff : filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 above : source_color = vec4(0.93, 0.95, 1.0, 1.0);
uniform vec4 below : source_color = vec4(0.42, 0.33, 0.27, 1.0);
uniform vec3 dip_tone = vec3(0.50, 0.58, 0.60);
uniform vec3 shade_tone = vec3(0.25, 0.28, 0.33);
uniform float crease = 0.85;
uniform float glow = 0.25;
uniform float rim = 0.10;

varying vec2 mark;

void vertex() {
	mark = COLOR.ra;
}

void fragment() {
	vec3 c = texture(paint, UV).rgb;
	vec3 m = texture(stuff, UV).rgb;
	float rough = m.r;
	float metal = m.g;
	float dip = clamp(0.5 - mark.x, 0.0, 0.5) * 2.0;
	float ridge = clamp(mark.x - 0.5, 0.0, 0.5) * 2.0;
	// くぼみは、黒ではなく、dip_tone の方へ
	c = mix(c, c * c * dip_tone, dip * crease);
	c *= 1.0 + ridge * mix(0.10, 0.35, metal) * (1.0 + band);
	// 鋲・縫い目・しわの細かい凹凸
	vec3 b = texture(bumps, UV).xyz * 2.0 - 1.0;
	b.z = sqrt(max(1.0 - dot(b.xy, b.xy), 0.0));
	vec3 n = normalize(TANGENT * b.x + BINORMAL * b.y + NORMAL * b.z);
	NORMAL = n;
	// 金属: まわりの明るさを、上と下の 2 色で映す
	vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 r = reflect(-VIEW, n);
	float h = dot(r, up);
	vec3 seen = mix(below.rgb, above.rgb, smoothstep(-0.35, 0.75, h));
	seen += vec3(0.55) * smoothstep(0.55, 0.85, h) ;
	vec3 key = studio_key(up);
	c *= tint.rgb;
	vec3 col = c * studio(n, up, shade_tone, -0.45, 0.95) * mix(1.0, 0.62, metal);
	col += c * seen * metal * 0.52 * (1.0 - dip * 0.7);
	col *= nook(mark.y, 1.2, vec3(0.26, 0.20, 0.18));
	float s = pow(max(dot(n, normalize(key + VIEW)), 0.0), mix(90.0, 6.0, rough));
	col += s * mix(c * 0.12 + 0.004, c * 0.55, vec3(metal));
	col += vec3(0.75) * s * m.b * 0.5;
	float edge = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 4.0);
	col += mix(c, vec3(1.0), 0.25) * edge * rim * clamp(dot(n, up) * 0.5 + 0.5, 0.0, 1.0);
	ALBEDO = c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION = col * figure_studio + c * m.b * glow;
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * smoothstep(-0.35, 1.0, dot(NORMAL, LIGHT)) * lamp / PI;
}

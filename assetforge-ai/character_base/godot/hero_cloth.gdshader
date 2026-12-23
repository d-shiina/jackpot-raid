shader_type spatial;
render_mode cull_disabled;
// 主人公の服と装備。画像は素材の色だけを持ち、陰・くぼみ・金属の照り・宝石の光はここで付ける。
// paint = 色、stuff = (粗さ, 金属, 宝石)、COLOR.r = くぼみ 0〜平ら .5〜出っ張り 1

uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D stuff : filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 sky : source_color = vec4(0.93, 0.95, 1.0, 1.0);
uniform vec4 ground : source_color = vec4(0.42, 0.33, 0.27, 1.0);
uniform float crease = 0.85;
uniform float glow = 0.25;
uniform float rim = 0.10;

varying float mark;
varying float metal;
varying float rough;

void vertex() {
	mark = COLOR.r;
}

void fragment() {
	vec3 c = texture(paint, UV).rgb;
	vec3 m = texture(stuff, UV).rgb;
	rough = m.r;
	metal = m.g;
	float dip = clamp(0.5 - mark, 0.0, 0.5) * 2.0;
	float ridge = clamp(mark - 0.5, 0.0, 0.5) * 2.0;
	// くぼみは、黒ではなく、その色の濃い方へ
	c = mix(c, c * c * 0.55, dip * crease);
	c *= 1.0 + ridge * mix(0.10, 0.35, metal);
	// 鋲・縫い目・しわの細かい凹凸
	vec3 b = texture(bumps, UV).xyz * 2.0 - 1.0;
	b.z = sqrt(max(1.0 - dot(b.xy, b.xy), 0.0));
	vec3 n = normalize(TANGENT * b.x + BINORMAL * b.y + NORMAL * b.z);
	NORMAL = n;
	// 金属: まわりの明るさを、上と下の 2 色で映す
	vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 r = reflect(-VIEW, n);
	float h = dot(r, up);
	vec3 seen = mix(ground.rgb, sky.rgb, smoothstep(-0.35, 0.75, h));
	seen += vec3(0.55) * smoothstep(0.55, 0.85, h) ;
	ALBEDO = c * mix(1.0, 0.62, metal) * tint.rgb;
	EMISSION = c * seen * metal * 0.52 * (1.0 - dip * 0.7) * tint.rgb;
	EMISSION += c * m.b * glow;
	float edge = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 4.0);
	EMISSION += mix(c, vec3(1.0), 0.25) * edge * rim * clamp(dot(n, up) * 0.5 + 0.5, 0.0, 1.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float d = dot(NORMAL, LIGHT);
	float lit = smoothstep(-0.45, 0.95, d);
	vec3 tone = mix(vec3(0.30, 0.27, 0.31), vec3(1.0), lit);
	DIFFUSE_LIGHT += LIGHT_COLOR * mix(0.35, 1.0, ATTENUATION) * tone * 0.92 / PI;
	vec3 h = normalize(LIGHT + VIEW);
	float s = pow(max(dot(NORMAL, h), 0.0), mix(160.0, 7.0, rough));
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * s * mix(0.02, 0.30, 1.0 - rough) * mix(ALBEDO * 1.6 + 0.03, ALBEDO * 2.2, metal) * (1.0 + 1.5 * (1.0 - metal));
}

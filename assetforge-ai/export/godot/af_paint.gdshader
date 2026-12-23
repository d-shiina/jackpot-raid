shader_type spatial;
render_mode specular_disabled;
// 手塗りのテクスチャに、はっきりした 2 段の光・冷たい影・縁の光を付ける。
uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic;
uniform int kind = 0;             // 0 石 / 1 金属 / 2 七宝 / 3 葉 / 4 布
uniform vec3 shade = vec3(0.50, 0.60, 0.80);
uniform vec3 sun = vec3(1.0, 0.96, 0.86);
uniform float lift = 1.0;
uniform vec3 tint = vec3(1.0);     // 全体に掛ける色（マップで、通れる部屋と通れない部屋を分ける）
uniform float moss = 0.0;          // 上を向いた石に付く苔（遺跡の背景だけで使う）
varying vec3 world;
varying vec3 facing;

float hash(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	if (kind == 4) {              // 布: 吊り元（y = 0）から離れるほど、風で大きく揺れる
		vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		VERTEX.z += -VERTEX.y * 0.045 * (sin(TIME * 1.5 + w.x + VERTEX.y * 1.6) + 0.4 * sin(TIME * 3.4 + w.x * 3.0 + VERTEX.y * 3.0));
	}
}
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
	if (moss > 0.0 && kind == 0) {
		float n = vnoise(world * 1.3) * 0.5 + vnoise(world * 4.2) * 0.3 + vnoise(world * 11.0) * 0.2;
		float low = smoothstep(1.4, 0.0, world.y) * 0.16;           // 地面に近い所と、上を向いた面に付く
		float m = smoothstep(0.62, 0.66, n * 0.62 + moss * (0.42 * smoothstep(0.1, 0.9, facing.y) + low));
		vec3 g = mix(vec3(0.080, 0.150, 0.042), vec3(0.150, 0.230, 0.060), smoothstep(0.35, 0.65, vnoise(world * 5.0)));
		c = mix(c, g, m * 0.92);
	}
	c *= tint;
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

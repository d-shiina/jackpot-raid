shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled;
// タイトルの空。受け取った遠景の絵（昼の雲海）を、月夜の青緑へ塗り替え、塔の後ろに大きな月と星を置く。見た目だけ。

uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 moon = vec2(0.66, 0.30);     // 月の中心（UV）
uniform float moon_radius = 0.17;         // 高さに対する半径
uniform float aspect = 1.7778;
uniform float gain = 1.0;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1137));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

vec3 night(float l) {
	vec3 c = mix(vec3(0.010, 0.045, 0.080), vec3(0.030, 0.150, 0.205), smoothstep(0.15, 0.55, l));
	c = mix(c, vec3(0.110, 0.330, 0.380), smoothstep(0.50, 0.80, l));
	return mix(c, vec3(0.460, 0.640, 0.620), smoothstep(0.78, 1.0, l));
}

void fragment() {
	vec3 src = pow(texture(picture, UV).rgb, vec3(1.0 / 2.2));
	float l = dot(src, vec3(0.30, 0.55, 0.15));
	// 青空は暗く、雲と石は明るく残す
	float blue = clamp((src.b - src.r) * 1.7, 0.0, 1.0);
	l = clamp(l * (1.0 - 0.34 * blue), 0.0, 1.0);
	vec3 col = night(l);
	col += vec3(0.10, 0.07, 0.02) * clamp((src.r - src.b) * 2.0, 0.0, 1.0);

	vec2 d = (UV - moon) * vec2(aspect, 1.0);
	float r = length(d);
	float glow = exp(-max(r - moon_radius, 0.0) * 5.0);
	col += vec3(0.30, 0.32, 0.22) * glow * (0.35 + 0.65 * l);
	// 星（空の部分だけ）
	vec2 g = UV * vec2(aspect, 1.0) * 95.0;
	vec2 c = floor(g);
	float k = hash(c + 3.7);
	vec2 at = vec2(hash(c + 11.0), hash(c + 27.0)) * 0.6 + 0.2;
	float star = smoothstep(0.10, 0.0, length(fract(g) - at)) * step(0.90, k) * (0.65 + 0.35 * sin(TIME * (0.6 + k * 2.0) + k * 60.0));
	float sky = smoothstep(0.34, 0.10, UV.y) * blue;
	col += vec3(0.75, 0.88, 0.95) * star * sky;
	// 月。雲と山は月の手前に残す
	float disc = smoothstep(moon_radius, moon_radius - 0.004, r);
	vec2 q = d / moon_radius;
	float mare = vnoise(q * 1.9 + 4.0) * 0.50 + vnoise(q * 4.7 + 1.0) * 0.26 + vnoise(q * 11.0 + 8.0) * 0.15 + vnoise(q * 25.0) * 0.09;
	vec3 face = mix(vec3(0.90, 0.93, 0.82), vec3(0.50, 0.64, 0.63), smoothstep(0.42, 0.66, mare));
	face *= 1.0 - 0.28 * smoothstep(0.55, 1.0, length(q));
	float front = smoothstep(0.33, 0.45, UV.y + (l - 0.5) * 0.14 + (vnoise(UV * vec2(14.0, 26.0) + vec2(TIME * 0.02, 0.0)) - 0.5) * 0.16);
	col = mix(col, face, disc * (1.0 - front));
	ALBEDO = pow(max(col * gain, vec3(0.0)), vec3(2.2));
}

shader_type canvas_item;
// 幕の主の影。絵の形だけを使い、中は暗く、縁と明るいところだけをうっすら光らせる。
uniform vec3 rim = vec3(0.30, 0.89, 0.81);
uniform vec2 texel = vec2(0.0045);
uniform bool linear_out = false;

void fragment() {
	vec4 t = texture(TEXTURE, UV);
	float a = t.a;
	float near = 0.0;
	float far = 0.0;
	for (int i = 0; i < 12; i++) {
		float r = 6.2832 * float(i) / 12.0;
		vec2 d = vec2(cos(r), sin(r)) * texel;
		near += texture(TEXTURE, UV + d * 2.0).a / 12.0;
		far += texture(TEXTURE, UV + d * 8.0).a / 12.0;
	}
	float lum = dot(t.rgb, vec3(0.30, 0.59, 0.11));
	float edge = a * (1.0 - near) * 3.6;
	float breathe = 0.82 + 0.18 * sin(TIME * 1.6);
	vec3 col = mix(vec3(0.012, 0.035, 0.045), rim, clamp(edge * breathe + smoothstep(0.55, 1.0, lum) * 0.35, 0.0, 0.9));
	float halo = far * (1.0 - a) * 0.42 * breathe;
	COLOR = vec4(mix(rim, col, a), max(a, halo));
	if (linear_out) {
		COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
	}
}

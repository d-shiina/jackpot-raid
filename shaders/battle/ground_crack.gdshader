shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// 地割れ。中心から枝分かれした裂け目が走り、奥が光って、やがて黒く冷える。
uniform vec3 tint = vec3(1.0, 0.5, 0.2);
uniform float progress = 0.0;
uniform float seed = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed) * 43758.5453); }
vec2 hash2(vec2 p) { return vec2(hash(p), hash(p + 17.3)); }
// 升目ごとの点までの距離の差（= 割れ目までの近さ）
float cracks(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float a = 8.0;
	float b = 8.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 g = vec2(float(x), float(y));
		float d = length(g + hash2(i + g) - f);
		if (d < a) { b = a; a = d; } else if (d < b) { b = d; }
	}
	return b - a;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float reach = smoothstep(0.0, 0.10, progress) * (0.62 + 0.36 * hash(vec2(floor(ang * 3.2), 3.0)));
	vec2 q = vec2(ang * 1.9, pow(r, 0.55) * 3.2);
	float w = mix(0.13, 0.02, r);
	float c = smoothstep(w, w * 0.25, cracks(q)) ;
	c = max(c, smoothstep(w * 0.9, w * 0.2, cracks(p * 4.5 + 3.0)) * smoothstep(0.55, 0.15, r));
	float mask = smoothstep(reach, reach * 0.72, r);
	float heat = 1.0 - smoothstep(0.08, 0.62, progress);
	float gone = 1.0 - smoothstep(0.75, 1.0, progress);
	vec3 glow = tint * heat * (1.6 - r) * 1.5 + vec3(1.0) * heat * heat * smoothstep(0.35, 0.0, r) * 0.6;
	float scorch = smoothstep(0.62, 0.0, r) * 0.55;
	ALBEDO = pow(mix(vec3(0.015, 0.02, 0.025), glow, c * step(0.01, heat)), vec3(2.2));
	ALPHA = clamp(max(c * mask, scorch * mask), 0.0, 1.0) * gone;
}

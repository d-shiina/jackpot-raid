shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_add, depth_draw_never, fog_disabled;
// 床の輪。mode 0: 走る衝撃波、mode 1: 回る魔法陣（二重の輪・星・目盛り）。
uniform vec3 tint = vec3(0.5, 1.0, 0.85);
uniform float mode = 0.0;
uniform float progress = 0.0;
uniform float power = 1.0;

float band(float x, float at, float w) {
	return smoothstep(w, 0.0, abs(x - at));
}

// 正三角形の縁までの距離
float tri(vec2 p) {
	return max(abs(p.x) * 0.8660254 + p.y * 0.5, -p.y);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = 0.0;
	if (mode < 0.5) {
		float at = mix(0.12, 0.94, 1.0 - pow(1.0 - progress, 2.5));
		float tail = smoothstep(at - 0.34, at, r) * step(r, at);
		float ray = 0.6 + 0.4 * sin(atan(p.y, p.x) * 23.0 + sin(r * 9.0) * 2.0);
		a = (band(r, at, 0.05) + tail * 0.45 * ray) * (1.0 - progress);
	} else {
		float ang = atan(p.y, p.x) + TIME * 0.9;
		vec2 q = r * vec2(cos(ang), sin(ang));
		a = band(r, 0.93, 0.020) + band(r, 0.80, 0.012) + band(r, 0.36, 0.014);
		a += band(tri(q), 0.40, 0.014) * step(r, 0.81) + band(tri(-q), 0.40, 0.014) * step(r, 0.81);
		a += step(0.82, r) * step(r, 0.91) * smoothstep(0.55, 0.75, sin(ang * 36.0)) * 0.6;
		a += exp(-r * r * 5.0) * 0.18;
		// 外側から描き上がり、最後に消える
		a *= smoothstep(0.0, 0.25, progress - (1.0 - r) * 0.2) * (1.0 - smoothstep(0.75, 1.0, progress));
	}
	ALBEDO = pow(max(tint * a * power, vec3(0.0)), vec3(2.2));
}

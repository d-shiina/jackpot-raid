shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;
// 停止結晶の底。水晶を通して見える、彫り込まれた文様の盤。中心ほど深く、縁に光がたまる。見た目だけ。

uniform vec3 color = vec3(0.26, 0.95, 0.80);
uniform vec3 deep = vec3(0.02, 0.10, 0.11);
uniform float lit = 0.4;
uniform float hit = 0.0;
uniform float rays = 24.0;
uniform float spin = 0.0;

float ring(float r, float at, float w) {
	return smoothstep(w, w * 0.35, abs(r - at));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float a = atan(p.y, p.x) + spin;
	float k = abs(fract(a / TAU * rays) - 0.5) * 2.0;
	float ray = smoothstep(0.62, 0.92, k) * smoothstep(0.50, 0.58, r) * smoothstep(0.86, 0.80, r);
	float a2 = atan(p.y, p.x) - spin * 0.6;
	float dots = smoothstep(0.10, 0.04, length(vec2((fract(a2 / TAU * 12.0) - 0.5) * 0.52, r - 0.46)));
	float line = ring(r, 0.90, 0.030) + 0.8 * ring(r, 0.50, 0.022) + ray * 0.8 + dots;
	// 手前の縁に光がたまる（水晶が奥の光を集める）
	float pool = smoothstep(0.25, 1.0, r) * (0.45 + 0.55 * smoothstep(-0.6, 0.9, p.y));
	vec3 col = mix(deep, color * 0.34, pool * (0.35 + 0.65 * lit));
	col += color * line * (0.16 + 0.62 * lit + 0.9 * hit);
	col += mix(color, vec3(1.0), 0.4) * exp(-r * r * 5.0) * (0.05 + 0.20 * lit + 0.9 * hit);
	ALBEDO = pow(clamp(col, 0.0, 1.3), vec3(2.2));
}

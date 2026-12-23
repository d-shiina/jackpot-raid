shader_type canvas_item;
// FULL BOARD の全画面演出。暗転 → 静寂 → 十字と X の魔法陣 → 爆発。色は sRGB で計算し、最後に linear_out で変換する。

uniform bool linear_out = false;
uniform vec2 view = vec2(1920.0, 1080.0);
uniform vec2 focus = vec2(960.0, 600.0);   // 魔法陣の中心（画素）
uniform vec4 window = vec4(660.0, 380.0, 1260.0, 800.0);   // リール窓（暗くしすぎない）
uniform vec3 color = vec3(0.3, 1.0, 0.6);
uniform float dark = 0.0;
uniform float cross_open = 0.0;
uniform float x_open = 0.0;
uniform float ring_open = 0.0;
uniform float gather = 0.0;
uniform float burst = -1.0;       // 0..1
uniform float flash = 0.0;
uniform float time_sec = 0.0;

float line(float d, float w) {
	float v = w / (d + w);
	return v * v;
}

float hash(float n) {
	return fract(sin(n * 91.7) * 43758.5);
}

float arm(vec2 p, vec2 dir, float len) {
	float along = abs(dot(p, dir));
	float d = abs(dot(p, vec2(-dir.y, dir.x)));
	float tip = smoothstep(len, len * 0.75, along);
	float thin = mix(0.010, 0.002, clamp(along / max(len, 0.001), 0.0, 1.0));
	return (line(d, thin) * 1.4 + exp(-d * 60.0) * 0.35 + line(abs(d - 0.030), 0.0016) * 0.5) * tip * step(0.001, len);
}

void fragment() {
	vec2 px = UV * view;
	vec2 p = (px - focus) / view.y;
	float r = length(p);
	float a = atan(p.y, p.x);
	vec2 lo = smoothstep(window.xy - 30.0, window.xy + 10.0, px);
	vec2 hi = smoothstep(window.zw + 30.0, window.zw - 10.0, px);
	float inside = lo.x * lo.y * hi.x * hi.y;
	float veil = dark * mix(0.95, 0.62, inside);
	float light = 0.0;
	light += arm(p, vec2(0.0, 1.0), cross_open * 0.75) + arm(p, vec2(1.0, 0.0), cross_open * 1.0);
	light += (arm(p, normalize(vec2(1.0, 0.72)), x_open * 0.85) + arm(p, normalize(vec2(1.0, -0.72)), x_open * 0.85)) * 0.8;
	for (int i = 0; i < 4; i++) {
		float k = float(i);
		float rr = (0.17 + 0.095 * k) * mix(0.7, 1.0, ring_open);
		float turn = (mod(k, 2.0) * 2.0 - 1.0) * time_sec * (0.5 - 0.08 * k);
		float drawn = smoothstep(0.0, 0.08, ring_open * 1.1 - fract(a / 6.28318 + turn * 0.1 + k * 0.27));
		float n = 12.0 + 12.0 * k;
		float marks = smoothstep(0.86, 1.0, cos(a * n + turn * n * 0.4)) * smoothstep(0.016, 0.006, abs(r - rr - 0.018));
		light += (line(abs(r - rr), 0.0022) + line(abs(r - rr - 0.036), 0.0014) * 0.7 + marks * 0.8) * drawn;
	}
	// 中心へ吸い込まれる光
	float cell = floor((a + 3.14159) * 24.0);
	float run = fract(hash(cell) + time_sec * (0.9 + hash(cell + 7.0)));
	float at = mix(0.95, 0.03, run * run);
	light += gather * smoothstep(0.05, 0.0, abs(r - at)) * smoothstep(0.35, 0.0, abs(fract((a + 3.14159) * 24.0) - 0.5)) * 0.8;
	light += gather * 0.020 / (r + 0.020) * 0.8;
	// 爆発: 放射する光と広がる輪
	if (burst >= 0.0) {
		float fade = 1.0 - burst;
		float ray = pow(0.5 + 0.5 * sin(a * 23.0 + sin(a * 7.0) * 3.0 + time_sec * 1.5), 5.0);
		float grow = 1.0 - pow(1.0 - burst, 3.0);
		light += (ray * 1.1 + 0.25) * fade * fade * smoothstep(grow * 1.5, 0.0, r) * 1.3;
		light += exp(-pow((r - grow * 1.25) * 12.0, 2.0)) * fade * 1.5;
	}
	vec3 col = mix(color, vec3(1.0, 0.97, 0.90), clamp(light * 0.4, 0.0, 0.85)) * light;
	col = min(col, vec3(1.0)) + vec3(1.0, 0.98, 0.93) * flash;
	float alpha = clamp(max(veil, max(min(light, 1.0) * 0.85, flash)), 0.0, 1.0);
	vec3 rgb = min(col / max(alpha, 0.001), vec3(1.0));
	if (linear_out) {
		rgb = pow(rgb, vec3(2.2));
	}
	COLOR = vec4(rgb, alpha);
}

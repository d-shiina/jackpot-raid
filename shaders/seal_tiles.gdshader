shader_type canvas_item;
// 封印の石板。菱形のますが、上から順に赤から青緑へ裏返る（SecretUnlock）。

uniform float progress = 0.0;   // 0 全部赤、1 全部青緑
uniform float zoom = 1.0;
uniform float glow = 0.0;       // 全部そろったあとの白い光
uniform float aspect = 1.7778;
uniform bool linear_out = false;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0) * 7.5 / zoom;
	vec2 q = vec2(p.x + p.y, p.y - p.x) * 0.70710678;
	vec2 id = floor(q);
	vec2 c = q - id - 0.5;
	vec2 mid = id + 0.5;
	float h = (mid.x + mid.y) * 0.70710678 / 7.5 * zoom + 0.5;   // ますの中心の高さ（0 上、1 下）
	float turn = smoothstep(0.0, 0.22, progress * 1.75 - 0.25 - h - hash(id) * 0.25);
	// 縦の軸で回す
	float sx = (c.x - c.y) * 0.70710678;
	float sy = (c.x + c.y) * 0.70710678;
	float w = max(abs(cos(turn * 3.14159265)), 0.02);
	sx /= w;
	vec2 r = vec2(sx + sy, sy - sx) * 0.70710678;
	float e = max(abs(r.x), abs(r.y));
	vec3 red = mix(vec3(0.34, 0.02, 0.07), vec3(0.78, 0.08, 0.16), hash(id + 3.0));
	vec3 teal = mix(vec3(0.02, 0.32, 0.36), vec3(0.10, 0.72, 0.68), hash(id + 7.0));
	vec3 face = turn < 0.5 ? red : teal;
	face *= 0.75 + 0.5 * (0.5 - r.y);
	float ring = smoothstep(0.02, 0.0, abs(e - 0.27)) + smoothstep(0.05, 0.02, abs(r.x) + abs(r.y) - 0.06);
	vec3 gold = vec3(1.0, 0.76, 0.36);
	face = mix(face, gold, ring * (turn < 0.5 ? 0.35 : 0.8));
	face += vec3(1.0, 0.9, 0.7) * (1.0 - w) * 0.6;
	float tile = smoothstep(0.47, 0.455, e);
	vec3 back = vec3(0.05, 0.02, 0.03) + gold * 0.18 * smoothstep(0.5, 0.49, max(abs(c.x), abs(c.y))) * step(0.48, max(abs(c.x), abs(c.y)));
	vec3 col = mix(back, face, tile);
	float d = length((UV - 0.5) * vec2(aspect, 1.0));
	col *= 1.0 - 0.55 * smoothstep(0.35, 1.05, d);
	col = mix(col, vec3(1.0), clamp(glow * (1.6 - d), 0.0, 1.0));
	if (linear_out) {
		col = pow(col, vec3(2.2));
	}
	COLOR = vec4(col, 1.0);
}

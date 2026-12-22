shader_type particles;
// 解放された魔力が、弧を描いて敵へ流れ込む粒の動き。見た目だけ。

uniform vec3 from = vec3(0.0);
uniform vec3 to = vec3(0.0, 4.0, -3.6);
uniform float spread = 1.6;
uniform vec4 color_a = vec4(1.0, 0.78, 0.32, 1.0);
uniform vec4 color_b = vec4(0.25, 1.0, 0.92, 1.0);

float rnd(uint n) {
	n = (n << 13u) ^ n;
	n = n * (n * n * 15731u + 789221u) + 1376312589u;
	return float(n & 0x7fffffffu) / 2147483647.0;
}

vec3 path(uint i, float t) {
	float a = rnd(i * 3u + 1u) * 6.28318;
	float r = spread * (0.35 + 0.65 * rnd(i * 5u + 2u));
	vec3 side = vec3(cos(a), sin(a) * 0.75, 0.25 + 0.5 * rnd(i * 7u + 3u));
	vec3 p0 = from + side * r * 0.35;
	vec3 p1 = from + side * r * 1.5 + vec3(0.0, 0.5, 0.4);
	vec3 p2 = to + (vec3(rnd(i * 11u + 4u), rnd(i * 13u + 5u), rnd(i * 17u + 6u)) - 0.5) * 0.7;
	return mix(mix(p0, p1, t), mix(p1, p2, t), t);
}

void start() {
	CUSTOM = vec4(0.0);
	COLOR = mix(color_a, color_b, step(0.5, rnd(INDEX * 19u + 7u)));
	TRANSFORM = mat4(1.0);
	TRANSFORM[3].xyz = path(INDEX, 0.0);
}

void process() {
	CUSTOM.y += DELTA / LIFETIME;
	float t = clamp(CUSTOM.y, 0.0, 1.0);
	float e = t * t * (1.6 - 0.6 * t);
	vec3 p = path(INDEX, e);
	vec3 ahead = path(INDEX, min(e + 0.03, 1.0)) - p;
	VELOCITY = vec3(0.0);
	float len = length(ahead);
	vec3 y = len > 1e-4 ? ahead / len : vec3(0.0, 1.0, 0.0);
	vec3 x = normalize(cross(y, vec3(0.0, 0.0, 1.0)) + vec3(1e-4, 0.0, 0.0));
	vec3 z = cross(x, y);
	float w = 0.030 * (0.6 + 0.9 * rnd(INDEX * 23u + 8u)) * smoothstep(0.0, 0.10, t);
	TRANSFORM[0] = vec4(x * w, 0.0);
	TRANSFORM[1] = vec4(y * (w + len * 1.8), 0.0);
	TRANSFORM[2] = vec4(z * w, 0.0);
	TRANSFORM[3] = vec4(p, 1.0);
	COLOR.a = smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.90, 1.0, t));
	if (CUSTOM.y >= 1.0) ACTIVE = false;
}

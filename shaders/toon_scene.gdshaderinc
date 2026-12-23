// 背景・小物・床・筐体で共通の、アニメ調の光（D-072）。toon_scene が 0 なら何もしない。
global uniform float toon_scene;

const vec3 TOON_KEY = vec3(0.36, 0.44, 0.46);      // 光の当たる側
const vec3 TOON_SHADE = vec3(0.045, 0.085, 0.18);  // 陰: 青へ寄せる

// 左上の手前から当たる、場面共通の 1 灯。境目のくっきりした 2 段に、上を向いた面の明るい段を足す。
vec3 toon_key(vec3 world_n) {
	vec3 n = normalize(world_n);
	float d = dot(n, normalize(vec3(-0.50, 0.70, 0.52)));
	return mix(TOON_SHADE, TOON_KEY, smoothstep(0.24, 0.29, d)) + TOON_KEY * 0.28 * smoothstep(0.80, 0.84, d);
}

// 点光源の減衰を 3 段に切る（境目は少しだけ柔らかい）
float toon_steps(float att) {
	float s = 0.05 * smoothstep(0.015, 0.03, att) + 0.15 * smoothstep(0.09, 0.115, att) + 0.30 * smoothstep(0.27, 0.31, att) + 0.4 * smoothstep(0.6, 0.66, att);
	return mix(att, s, toon_scene * 0.8);
}

vec3 toon_vivid(vec3 c, float amount) {
	return max(mix(vec3(dot(c, vec3(0.30, 0.59, 0.11))), c, 1.0 + amount * toon_scene), vec3(0.0));
}

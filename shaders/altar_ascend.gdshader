shader_type spatial;
render_mode specular_disabled, shadows_disabled, depth_draw_never;
// 上位 RUSH の間だけ、祭壇の石の面に重ねる専用の質感（見た目だけ）。中央から外へ、光るふちを引いて入れ替わる。
// kind 0 天の門: 金の筋が入った白い大理石 / 1 神域: 星の浮かぶ深い藍の石。どちらも照明を受ける。

uniform float amount = 0.0;            // 0 もとの石 〜 1 すべて入れ替わった
uniform float kind = 0.0;
uniform float reach = 2.9;             // 中央から端までの距離
uniform vec3 edge_color = vec3(1.0, 0.86, 0.46);
uniform float origin_x = 0.0;          // 部品の原点の、祭壇の中での横の位置
uniform float detail = 1.0;            // 0 にすると細かな星と細い筋を省く

varying vec3 pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float vein(vec2 p, float w) {
	float n = vnoise(p) + 0.5 * vnoise(p * 2.1 + 7.0) + 0.25 * vnoise(p * 4.3 + 3.0);
	return smoothstep(w, 0.0, abs(n - 0.87));
}

float stars(vec2 p, float density) {
	vec2 c = floor(p);
	float h = hash(c);
	vec2 at = vec2(hash(c + 3.1), hash(c + 9.7)) * 0.6 + 0.2;
	float tw = 0.65 + 0.35 * sin(TIME * (1.0 + 2.0 * h) + h * 40.0);
	return step(1.0 - density, h) * smoothstep(0.13, 0.0, length(fract(p) - at)) * tw;
}

void vertex() {
	pos = VERTEX + vec3(origin_x, 0.0, 0.0);
	VERTEX += NORMAL * 0.0004;
}

void fragment() {
	// 操作台の面に沿った座標（奥行きは手前ほど下がるので、高さと奥行きをまとめて 1 軸にする）
	vec2 q = vec2(pos.x, pos.z - pos.y * 0.8);
	float d = abs(pos.x) / reach + 0.10 * (vnoise(q * 5.0) - 0.5);
	float front = amount * 1.25 - 0.10;
	float mask = smoothstep(front, front - 0.05, d);
	float line = smoothstep(0.07, 0.0, abs(d - front + 0.02)) * step(0.001, amount) * step(amount, 0.999);
	vec3 vcol = clamp(COLOR.rgb, vec3(0.0), vec3(1.0));
	float shade = clamp(dot(vcol, vec3(0.40)) + 0.12, 0.25, 1.0);
	float v = vein(q * 2.6, 0.035) + 0.5 * detail * vein(q * 6.0 + 5.0, 0.03);
	vec3 marble = mix(vec3(0.60, 0.68, 0.76), vec3(0.80, 0.87, 0.88), vnoise(q * 3.0)) * mix(0.55, 1.0, shade);
	vec3 night = mix(vec3(0.045, 0.05, 0.16), vec3(0.17, 0.09, 0.30), smoothstep(0.35, 0.85, vnoise(q * 2.2 + 1.7))) * mix(0.7, 1.15, shade);
	float s = stars(q * 26.0, 0.30) + detail * 0.7 * stars(q * 57.0 + 11.0, 0.22);
	vec3 base = mix(marble, night, kind);
	base = mix(base, vec3(0.95, 0.70, 0.28), clamp(v, 0.0, 1.0) * mix(0.75, 0.45, kind));
	ALBEDO = pow(base, vec3(2.2));
	ROUGHNESS = 1.0;
	float pulse = 0.75 + 0.25 * sin(TIME * 1.8 - abs(pos.x) * 3.0);
	EMISSION = pow(vec3(1.0, 0.74, 0.30), vec3(2.2)) * v * mix(0.18, 0.45, kind) * pulse
			+ pow(vec3(0.82, 0.90, 1.0), vec3(2.2)) * s * kind * 1.1
			+ pow(edge_color, vec3(2.2)) * line * 1.6;
	ALPHA = clamp(mask + line, 0.0, 1.0);
}

void light() {
	float lit = smoothstep(-0.22, 0.42, dot(NORMAL, LIGHT));
	DIFFUSE_LIGHT += LIGHT_COLOR * lit * ATTENUATION / PI;
}

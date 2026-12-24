shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, depth_test_disabled, blend_premul_alpha;
// 役が揃ったラインの光。左から右へ走る光の先端・白熱した芯・より合わさる 2 本の糸・流れる脈。
// リールの明るい石の上でも沈まないよう、光の下に薄い影を敷く（加算だけだと白い紙の上で見えない）。
// UV.x = 左端から右端（0..1）、UV.y = 帯の幅方向（-1..1）。

uniform vec3 color = vec3(0.3, 1.0, 0.85);
uniform float strength = 0.0;
uniform float head = 0.0;            // 光の先端の位置（1 を超えると走り終わり）
uniform float width_m = 1.3;         // ラインの長さ（m）
uniform float nodes[8];              // 絵柄の中心の位置（UV.x）
uniform int node_count = 3;
uniform float node_half = 0.15;      // 絵柄の半分の幅（m）
uniform float over_symbol = 0.22;
uniform float time_sec = 0.0;

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float x = u * width_m;
	float behind = (head - u) * width_m;            // 先端から後ろへの距離（m）
	float drawn = smoothstep(-0.004, 0.012, behind);
	// 絵柄の上では薄く
	float near = 10.0;
	for (int i = 0; i < node_count; i++) {
		near = min(near, abs(u - nodes[i]) * width_m);
	}
	float body = mix(over_symbol, 1.0, smoothstep(node_half * 0.80, node_half * 1.05, near));
	// 糸: 互い違いにうねり、細かい揺れで電気のように震える
	float jitter = 0.10 * sin(x * 91.0 + time_sec * 31.0) + 0.07 * sin(x * 173.0 - time_sec * 47.0);
	float wave = 0.42 * sin(x * 30.0 - time_sec * 10.0);
	float a = 0.050 / (abs(v - wave - jitter) + 0.050);
	float b = 0.050 / (abs(v + wave - jitter * 0.7) + 0.050);
	float edge = smoothstep(1.0, 0.55, abs(v)) * smoothstep(0.0, 0.12, u) * smoothstep(1.0, 0.88, u);
	float core = smoothstep(0.15, 0.05, abs(v));
	float soft = exp(-v * v * 7.0);
	float flow = pow(0.5 + 0.5 * sin(x * 13.0 - time_sec * 12.0), 6.0);
	float comet = exp(-max(behind, 0.0) * 14.0) * step(head, 1.3);

	float light = (core * (0.95 + 0.6 * flow) + (a * a + b * b) * 0.55 + soft * (0.22 + 0.25 * flow)) * body;
	light += comet * (soft * 1.1 + core * 1.2);
	light *= edge * drawn * strength;
	float white = clamp(core * 0.75 + (a * a + b * b) * 0.25 + comet * 0.6, 0.0, 1.0);
	vec3 col = mix(color, vec3(1.0), white * 0.8) * light;
	float shadow = soft * edge * drawn * clamp(strength, 0.0, 1.0) * 0.55 * max(body, comet);
	ALBEDO = pow(max(min(col, vec3(1.35)), vec3(0.0)), vec3(2.2));
	ALPHA = clamp(max(shadow, min(light, 1.0) * 0.8), 0.0, 1.0);
}

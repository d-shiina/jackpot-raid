shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, depth_test_disabled, blend_premul_alpha;
// 複合役の魔法陣。成立したラインの形（segs）に沿って、中心から光の腕が伸びる。
// CROSS なら十字、T なら T 字、X なら斜め十字になる。座標は板の中心を原点とするワールドの長さ（m）。

uniform vec2 size = vec2(2.4, 1.8);
uniform vec4 segs[8];             // ラインの両端（xy, zw）
uniform int seg_count = 0;
uniform vec2 center = vec2(0.0);  // 腕の中心（ラインの交点）
uniform float radius = 0.62;      // 円環の半径
uniform vec3 color = vec3(0.3, 1.0, 0.6);
uniform float open = 0.0;         // 0..1 描かれ具合
uniform float level = 0.0;        // 明るさ
uniform float wave = -1.0;        // 0..1 衝撃波の広がり（負なら無し）
uniform float ring_level = 1.0;   // 円環の濃さ
uniform float time_sec = 0.0;

float seg(vec2 p, vec2 a, vec2 b, out float along) {
	vec2 ab = b - a;
	along = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-5), 0.0, 1.0);
	return length(p - a - ab * along);
}

float line(float d, float w) {
	float v = w / (d + w);
	return v * v;
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.0, -1.0) * size;
	float light = 0.0;
	float shadow = 0.0;
	float reach = open * 1.45;
	for (int i = 0; i < seg_count; i++) {
		float along;
		float d = seg(p, segs[i].xy, segs[i].zw, along);
		vec2 at = mix(segs[i].xy, segs[i].zw, along);
		float drawn = smoothstep(reach, reach - 0.08, length(at - center));
		float beat = 0.75 + 0.35 * sin(length(at - center) * 22.0 - time_sec * 14.0);
		light += (line(d, 0.010) * 1.3 + line(abs(d - 0.060), 0.004) * 0.55 + exp(-d * 24.0) * 0.30 * beat) * drawn;
		shadow = max(shadow, exp(-d * 14.0) * drawn);
		// 両端の飾り（ひし形）
		for (int k = 0; k < 2; k++) {
			vec2 q = abs(p - (k == 0 ? segs[i].xy : segs[i].zw));
			light += line(abs(q.x + q.y - 0.085), 0.006) * drawn * step(q.x + q.y, 0.16);
		}
	}
	// 円環: 2 重の輪、目盛り、逆に回る飾り
	vec2 c = p - center;
	float r = length(c);
	float a = atan(c.y, c.x);
	float rr = radius * mix(0.6, 1.0, open);
	float arc = smoothstep(0.0, 0.05, open * 1.05 - fract(a / 6.28318 + time_sec * 0.06));
	float ticks = smoothstep(0.80, 1.0, cos(a * 48.0 + time_sec * 1.4)) * smoothstep(0.034, 0.014, abs(r - rr * 1.07));
	float marks = smoothstep(0.90, 1.0, cos(a * 8.0 - time_sec * 1.1)) * smoothstep(0.040, 0.020, abs(r - rr * 0.90));
	float rings = line(abs(r - rr), 0.006) + line(abs(r - rr * 1.14), 0.004) * 0.8 + line(abs(r - rr * 0.83), 0.003) * 0.6 + ticks * 0.6 + marks * 0.9;
	light += rings * arc * ring_level;
	// 中心の覚醒
	light += (0.030 / (r + 0.030)) * open * 0.9 * exp(-r * 5.0);
	// 衝撃波
	if (wave >= 0.0) {
		float at = wave * 1.5;
		float w = exp(-pow((r - at) * 11.0, 2.0)) * (1.0 - wave);
		light += w * 1.3 / max(level, 0.2);
	}
	light *= level * smoothstep(0.0, 0.06, UV.x) * smoothstep(1.0, 0.94, UV.x) * smoothstep(0.0, 0.06, UV.y) * smoothstep(1.0, 0.94, UV.y);
	vec3 col = mix(color, vec3(1.0, 0.97, 0.90), clamp(light * 0.45, 0.0, 0.8)) * light;
	ALBEDO = pow(clamp(col, vec3(0.0), vec3(1.6)), vec3(2.2));
	ALPHA = clamp(max(shadow * level * 0.45, min(light, 1.0) * 0.7), 0.0, 1.0);
}

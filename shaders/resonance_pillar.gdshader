shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, depth_test_disabled, blend_premul_alpha;
// 縦役（共鳴）の光の柱。上下の光が中央へ集まり、出会った瞬間に柱が立って、縁の細い光だけが残る。
// そのリールの幅からはみ出さない（ほかのリールの目押しを邪魔しないため）。絵柄の上は薄くする。
// UV: 0..1。上が 0。

uniform vec3 color = vec3(0.3, 1.0, 0.6);
uniform float converge = 0.0;     // 0 上下の端 〜 1 中央で出会った
uniform float column = 0.0;       // 柱の明るさ
uniform float rest = 0.0;         // 縁に残る光
uniform float gold = 0.0;         // PERFECT 共鳴
uniform float aspect = 1.7;       // 高さ / 幅
uniform float time_sec = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5);
}

void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float y = (UV.y * 2.0 - 1.0) * aspect;
	float ends = smoothstep(0.0, 0.10, UV.y) * smoothstep(1.0, 0.90, UV.y);
	float d = abs(abs(x) - 0.90);                                   // 縁の線までの距離
	float flow = 0.6 + 0.4 * sin(y * 9.0 + time_sec * 9.0 * sign(y));
	float edge = 0.018 / (d + 0.018);
	edge = edge * edge * 1.1 + exp(-d * 13.0) * 0.45;
	// 上下から中央へ走る光の先端と、その通り道
	float head = mix(aspect, 0.0, converge);
	float going = 1.0 - smoothstep(0.96, 1.0, converge);
	float comet = exp(-abs(abs(y) - head) * 9.0) * going;
	float trail = smoothstep(head - 0.02, head + 0.25, abs(y));
	// 中央の柱: 縦に流れる光の筋
	float streak = hash(vec2(floor((x + 1.0) * 17.0), floor(y * 2.0 - time_sec * 7.0)));
	float body = (0.42 + 0.75 * smoothstep(0.62, 1.0, streak)) * smoothstep(1.0, 0.35, abs(x));
	float cross_flash = exp(-abs(y) * 5.0) * exp(-abs(x) * 0.7);    // 出会った瞬間の横の閃光
	// 金: 縁の内側にもう 1 本の線と、上下の三角の飾り
	float d2 = abs(abs(x) - 0.76);
	float inner = 0.012 / (d2 + 0.012);
	float tri = 1.0 - smoothstep(0.0, 0.035, abs(aspect - 0.10 - abs(y) - (0.42 - abs(x)) * 0.6));
	tri *= step(abs(x), 0.42);

	float light = edge * flow * (max(column, comet) + rest) * max(trail, column);
	light += edge * rest * 0.6;
	light += comet * smoothstep(1.0, 0.3, abs(x)) * 0.9;
	light += body * column + cross_flash * column * column * 0.9;
	light += gold * (inner * inner * 0.9 + tri * 0.8) * (column * 1.2 + rest * 1.6);
	light *= ends;
	vec3 tint = mix(color, vec3(1.0, 0.80, 0.32), gold * 0.75);
	vec3 col = mix(tint, vec3(1.0, 0.98, 0.92), clamp(edge * 0.35 + cross_flash * column * 0.6 + comet * 0.4, 0.0, 0.8)) * light;
	ALBEDO = pow(clamp(col, vec3(0.0), vec3(1.5)), vec3(2.2));
	// 明るい石のリールの上でも沈まないように、縁の下に薄い影を敷く
	float shadow = exp(-d * 7.0) * ends * clamp(column + rest, 0.0, 1.0) * 0.55;
	ALPHA = clamp(max(shadow, min(light, 1.0) * 0.75), 0.0, 1.0);
}

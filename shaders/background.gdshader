shader_type canvas_item;
// 背景: 暗い深紅の壁紙にアンティークゴールドの菱格子。中央だけ薄く照らされている。

uniform float time_sec = 0.0;
uniform bool linear_out = false;
uniform vec2 center = vec2(0.5, 0.46);

void fragment() {
	vec2 res = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 p = (UV - center) * vec2(res.x / res.y, 1.0);
	float d = length(p);
	vec3 col = mix(vec3(0.34, 0.06, 0.09), vec3(0.03, 0.014, 0.02), smoothstep(0.05, 1.05, d));
	// 菱格子
	vec2 q = p * 9.0;
	q = vec2(q.x + q.y, q.x - q.y);
	vec2 f = abs(fract(q) - 0.5);
	float line = smoothstep(0.468, 0.5, max(f.x, f.y));
	float dotm = 1.0 - smoothstep(0.03, 0.06, length(fract(q) - 0.5));
	float fade = clamp(1.0 - d * 1.05, 0.0, 1.0);
	col += vec3(0.83, 0.64, 0.27) * (line * 0.10 + dotm * 0.16) * fade;
	// ゆっくり揺れる灯り
	col *= 0.94 + 0.06 * sin(time_sec * 0.7 + p.x * 2.0);
	// 下は緑のフェルトの台
	float table = smoothstep(0.36, 0.40, p.y + 0.02 * sin(p.x * 3.0));
	vec3 felt = vec3(0.05, 0.24, 0.16) * (1.0 - 0.75 * smoothstep(0.0, 1.1, abs(p.x))) * (0.6 + 0.4 * smoothstep(0.7, 0.36, p.y));
	col = mix(col, felt, table);
	col += vec3(0.83, 0.64, 0.27) * 0.25 * (smoothstep(0.352, 0.36, p.y) - smoothstep(0.36, 0.368, p.y)) * fade;
	// 周辺減光
	col *= 1.0 - 0.55 * smoothstep(0.55, 1.15, d);
	if (linear_out) {
		col = pow(max(col, vec3(0.0)), vec3(2.2));
	}
	COLOR = vec4(col, 1.0);
}

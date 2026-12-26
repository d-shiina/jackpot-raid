shader_type canvas_item;
// 登場シーンの大きな名前。白い文字の部分だけを、金から虹へ流れる色に塗る（縁取りの黒はそのまま）。

uniform float rainbow = 0.0;   // 0 金、1 虹
uniform float heat = 0.0;      // 打ち込んだ瞬間の白熱
uniform float height = 300.0;
uniform bool linear_out = false;
varying float v_y;
varying float v_x;

void vertex() {
	v_y = VERTEX.y / height;
	v_x = VERTEX.x / height;
}

void fragment() {
	float ink = smoothstep(0.35, 0.65, COLOR.r);
	vec3 gold = mix(vec3(1.0, 0.95, 0.66), vec3(0.93, 0.47, 0.10), smoothstep(0.15, 0.95, v_y));
	gold = mix(gold, vec3(1.0, 0.98, 0.84), smoothstep(0.05, 0.0, abs(v_y - 0.52)) * 0.8);
	vec3 bow = 0.5 + 0.5 * cos(6.2831853 * (v_y * 0.55 + v_x * 0.20 - TIME * 0.45 + vec3(0.0, 0.33, 0.67)));
	bow = mix(bow, vec3(1.0), 0.28);
	vec3 col = mix(gold, bow, rainbow);
	float shine = smoothstep(0.12, 0.0, abs(fract(v_x * 0.35 + v_y * 0.18 - TIME * 0.55) - 0.5));
	col = mix(col, vec3(1.0), max(shine * 0.55, heat));
	col = mix(vec3(0.10, 0.02, 0.01), col, ink);
	if (linear_out) {
		col = pow(col, vec3(2.2));
	}
	COLOR = vec4(col, COLOR.a);
}

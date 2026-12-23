shader_type spatial;
render_mode cull_front, unshaded, shadows_disabled;
// キャラクターの輪郭線。面を法線の向きへ膨らませ、裏側だけを描く。色は体の色を暗くしたもの（黒い線にしない）。

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec4 tint = vec4(1.0);
uniform float width = 1.8;             // 画面の高さ 1080 のときの太さ（画素）
uniform float max_width = 0.012;       // 近づいたときの太さの上限（メートル）
uniform vec3 ink = vec3(0.20, 0.13, 0.16);

void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float px = clip.w * 2.0 / (1080.0 * PROJECTION_MATRIX[1][1]);   // 1 画素ぶんの長さ（メートル）
	float size = length(MODEL_MATRIX[1].xyz);
	VERTEX += normalize(NORMAL) * min(px * width, max_width) / max(abs(size), 1e-4);
}

void fragment() {
	ALBEDO = textureLod(tex, UV, 4.0).rgb * tint.rgb * ink;
}

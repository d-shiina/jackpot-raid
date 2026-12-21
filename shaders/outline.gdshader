shader_type spatial;
render_mode cull_front, unshaded, shadows_disabled;
// 輪郭線。法線方向へ膨らませた裏面だけを暗い色で描く（次のパスとして重ねる）。

uniform float width = 0.006;
uniform vec3 color : source_color = vec3(0.11, 0.06, 0.05);

void vertex() {
	// カメラからの距離に比例させ、画面上の太さをほぼ一定にする
	float dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	VERTEX += NORMAL * width * dist * 0.55;
}

void fragment() {
	ALBEDO = color;
}

shader_type spatial;
render_mode cull_front, unshaded, shadows_disabled;
// 輪郭線。法線方向へ膨らませた裏面だけを暗い色で描く（次のパスとして重ねる）。

uniform float width = 0.006;
uniform vec3 color : source_color = vec3(0.05, 0.03, 0.02);

void vertex() {
	VERTEX += NORMAL * width;
}

void fragment() {
	ALBEDO = color;
}

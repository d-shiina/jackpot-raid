shader_type spatial;
// 原画（手描きの絵）を貼った部品用。絵にはすでに陰影が描かれているので、
// 3D の照明はごく弱く重ねるだけにして、二重に暗くならないようにする。
// self_light: 照明と無関係に出す明るさ（絵そのもの）。lit_part: 3D の光と影を受ける割合。

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float self_light = 0.74;
uniform float lit_part = 0.26;
uniform float dim = 1.0;          // 演出用の明るさ（0 で消灯）

void fragment() {
	vec3 c = texture(tex, UV).rgb;
	ALBEDO = c * lit_part;
	EMISSION = c * self_light * dim;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	METALLIC = 0.0;
}

void light() {
	// なだらかな陰影だけ（くっきりした2階調にはしない）
	float ndl = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (0.62 + 0.38 * clamp(ndl, 0.0, 1.0)) / PI;
}

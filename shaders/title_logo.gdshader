shader_type canvas_item;
// タイトルのロゴ。ときどき、金の面を光が斜めに走る。

uniform float period = 8.0;
uniform float strength = 0.55;

void fragment() {
	float t = fract(TIME / period) * 3.2 - 0.6;
	float band = exp(-pow((UV.x + UV.y * 0.35 - t) * 9.0, 2.0));
	float lum = dot(COLOR.rgb, vec3(0.35, 0.5, 0.15));
	COLOR.rgb += vec3(1.0, 0.93, 0.72) * band * strength * smoothstep(0.12, 0.5, lum);
}

shader_type spatial;
render_mode unshaded, shadows_disabled, blend_add, cull_disabled, depth_draw_never;
// 流れる光の帯。U が流れの向き、V が幅。
uniform float speed = 0.35;
uniform float power = 0.9;
uniform float show = 1.0;
void fragment() {
	float across = 1.0 - abs(UV.y * 2.0 - 1.0);
	float ends = smoothstep(0.0, 0.12, UV.x) * smoothstep(1.0, 0.88, UV.x);
	float wave = fract(UV.x * 2.0 - TIME * speed);
	float head = pow(wave, 3.0) * smoothstep(1.0, 0.94, wave);
	float a = (0.16 + head) * ends * show;
	ALBEDO = mix(COLOR.rgb, vec3(1.0), smoothstep(0.55, 1.0, across) * head * 0.7) * power;
	ALPHA = a * smoothstep(0.0, 0.7, across);
}

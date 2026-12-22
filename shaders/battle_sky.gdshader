shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// 戦場の遠景。絵の上端より上は、空の色へなめらかに溶かす（COLOR.r = 溶かす量）。
uniform sampler2D tex : source_color, repeat_disable, filter_linear_mipmap;
uniform vec3 zenith : source_color = vec3(0.33, 0.60, 0.92);
void fragment() {
	ALBEDO = mix(texture(tex, UV).rgb, zenith, smoothstep(0.0, 1.0, COLOR.r));
}

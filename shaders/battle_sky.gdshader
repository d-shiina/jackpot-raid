shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// 戦場の遠景。絵の上端より上は、空の色へなめらかに溶かす（COLOR.r = 溶かす量）。
uniform sampler2D tex : source_color, repeat_disable, filter_linear_mipmap;
uniform vec3 zenith : source_color = vec3(0.26, 0.48, 0.66);
uniform vec3 grade : source_color = vec3(1.0);
void fragment() {
	vec3 c = mix(texture(tex, UV).rgb, zenith, smoothstep(0.0, 0.6, COLOR.r)) * grade;
	ALBEDO = mix(vec3(dot(c, vec3(0.25, 0.62, 0.13))) * vec3(0.72, 1.06, 1.10), c, 0.45);
}

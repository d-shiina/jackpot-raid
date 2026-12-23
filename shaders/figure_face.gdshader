shader_type spatial;
render_mode cull_disabled, ambient_light_disabled;
// 主人公の顔。色の作り方は hero_face.gdshader と同じで、光だけを figure.gdshader とそろえる（首・耳・手と明るさが合う）。
// 主人公のモデルを作り直したら、専用の肌のシェーダーに替える。

uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 skin : source_color;
uniform vec4 tint : source_color;
uniform vec3 key_color = vec3(0.72, 0.69, 0.65);
uniform vec3 shade_color = vec3(0.46, 0.34, 0.33);   // 肌の陰は赤みへ寄せる
uniform float lamp = 0.45;

global uniform float figure_studio;

void fragment() {
	vec3 ink = texture(paint, UV).rgb;
	float similarity = 1.0 - smoothstep(0.07, 0.25, length(ink - skin.rgb));
	float mouth = smoothstep(0.74, 0.84, UV.y) * (1.0 - smoothstep(0.08, 0.14, abs(UV.x - 0.5)));
	vec3 base = mix(ink, skin.rgb, 0.56 * similarity * (1.0 - mouth));
	float edge = smoothstep(0.375, 0.435, abs(UV.x - 0.5));
	float corner = max(1.0 - smoothstep(0.18, 0.32, UV.y), smoothstep(0.74, 0.86, UV.y));
	base = mix(base, skin.rgb, edge * corner) * tint.rgb;

	vec3 up = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 key = normalize(vec3(-0.50, 0.0, 0.62) + up * 0.62);
	// 顔は凹凸の陰を出さず、向きだけで広くぼかす
	vec3 light = mix(shade_color, key_color, smoothstep(-0.70, 0.75, dot(NORMAL, key)));
	ALBEDO = base;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION = base * light * figure_studio;
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * smoothstep(-0.60, 1.0, dot(NORMAL, LIGHT)) * lamp / PI;
}

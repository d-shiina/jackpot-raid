shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform sampler2D paint : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 skin : source_color;
uniform vec4 tint : source_color;

void fragment() {
	vec3 ink = texture(paint, UV).rgb;
	// Keep eyes, brows and smile intact. Suppress baked lighting in skin tones only.
	float similarity = 1.0 - smoothstep(0.07, 0.25, length(ink - skin.rgb));
	float mouth = smoothstep(0.74, 0.84, UV.y) * (1.0 - smoothstep(0.08, 0.14, abs(UV.x - 0.5)));
	vec3 base = mix(ink, skin.rgb, 0.56 * similarity * (1.0 - mouth));
	// The outer corners of the projected map include stray hat/scarf pixels.
	float edge = smoothstep(0.375, 0.435, abs(UV.x - 0.5));
	float corner = max(1.0 - smoothstep(0.18, 0.32, UV.y), smoothstep(0.74, 0.86, UV.y));
	base = mix(base, skin.rgb, edge * corner);
	float underside = smoothstep(0.899, 0.979, UV.y);
	base *= mix(vec3(1.0), vec3(0.82, 0.66, 0.62), underside);
	ALBEDO = base * tint.rgb;
	ROUGHNESS = 1.0;
	// Smooth normals on the face keep point lights from drawing a second eyelid.
}

void light() {
	float band = smoothstep(-0.42, 0.14, dot(NORMAL, LIGHT));
	vec3 tone = mix(vec3(0.41, 0.32, 0.30), vec3(0.84), band);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * tone / PI;
}

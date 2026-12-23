shader_type spatial;
render_mode cull_disabled, specular_disabled;
// 葉・草（PropLib）。絵の抜きは切り抜き。裏から日が当たると透けて明るくなる。風で揺れる量は頂点の A。

uniform sampler2D leaf : source_color, filter_linear_mipmap, hint_default_white;
uniform float cut = 0.42;
uniform vec3 tint = vec3(1.0);
uniform float sway = 0.05;
uniform vec3 shade_tint = vec3(0.46, 0.60, 0.66);

#include "res://shaders/toon_scene.gdshaderinc"

varying vec3 world_n;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = sin(TIME * 1.3 + wp.x * 0.9 + wp.z * 0.7) + 0.45 * sin(TIME * 3.1 + wp.x * 3.0 + wp.y * 2.0);
	world_n = MODEL_NORMAL_MATRIX * NORMAL;
	VERTEX += vec3(1.0, 0.25, 0.5) * t * sway * COLOR.a;
}

void fragment() {
	vec4 t = texture(leaf, UV);
	t.rgb = mix(t.rgb, texture(leaf, UV, 3.0).rgb, 0.75 * toon_scene);
	ALBEDO = t.rgb * pow(clamp(COLOR.rgb * tint, vec3(0.0), vec3(1.0)), vec3(2.2));
	ALBEDO = toon_vivid(ALBEDO, 0.3);
	EMISSION = ALBEDO * toon_key(world_n) * toon_scene;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = cut;
	NORMAL = NORMAL / max(length(NORMAL), 1e-3);
	ROUGHNESS = 1.0;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = smoothstep(mix(-0.55, 0.0, toon_scene), mix(0.55, 0.08, toon_scene), ndl);
	float back = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 3.0) * 0.5;
	vec3 dark = LIGHT_IS_DIRECTIONAL ? shade_tint * 0.34 * LIGHT_COLOR / PI : vec3(0.0);
	DIFFUSE_LIGHT += mix(dark, LIGHT_COLOR / PI, (0.12 + 0.88 * lit) * mix(0.35, 1.0, ATTENUATION) * (LIGHT_IS_DIRECTIONAL ? 1.0 : ATTENUATION));
	DIFFUSE_LIGHT += LIGHT_COLOR * back * ATTENUATION / PI;
}

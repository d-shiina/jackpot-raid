shader_type spatial;
// 魔法陣の後ろに敷く、やわらかい影。明るい空の前でも黄金と青緑の光が沈まないようにする。見た目だけ。
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float amount = 0.35;
uniform float inner = 0.55;

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	ALBEDO = vec3(0.002, 0.010, 0.016);
	ALPHA = amount * (1.0 - smoothstep(inner, 1.0, r));
}

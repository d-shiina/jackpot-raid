shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never, blend_mix;
// 液晶の窓の奥にあるリールへ落ちる影。ふちだけを暗くし、絵柄のある中央には掛けない。

uniform vec2 half_size = vec2(0.198, 0.291);
uniform float strength = 0.62;

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * half_size;
	vec2 q = half_size - abs(p);
	float top = half_size.y + p.y;
	float a = max(smoothstep(0.030, 0.0, q.x) * 0.75, smoothstep(0.028, 0.0, q.y) * 0.7);
	a = max(a, smoothstep(0.060, 0.0, top));
	ALBEDO = vec3(0.006, 0.012, 0.014);
	ALPHA = a * strength;
}

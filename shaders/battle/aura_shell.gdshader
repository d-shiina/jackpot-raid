shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, blend_add, depth_draw_never, fog_disabled;
// 鉄壁の敵を包むバリア。六角の網目と縁の光。level が減るほど薄く、途切れて見える。
uniform vec3 tint = vec3(0.55, 0.75, 1.0);
uniform float level = 1.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec2 g = vec2(UV.x * 22.0, UV.y * 13.0);
	vec2 rr = vec2(1.0, 1.7320508);
	vec2 a = mod(g, rr) - rr * 0.5;
	vec2 b = mod(g - rr * 0.5, rr) - rr * 0.5;
	vec2 c = dot(a, a) < dot(b, b) ? a : b;
	vec2 id = g - c;
	vec2 h = abs(c);
	float edge = smoothstep(0.42, 0.49, max(h.x, h.x * 0.5 + h.y * 0.8660254));
	float on = step(hash(floor(id * 2.0 + 0.5)), 0.25 + level * 0.8);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	float sweep = exp(-pow(fract(UV.y - TIME * 0.16) - 0.5, 2.0) * 60.0);
	float v = (edge * (0.16 + rim * 0.8 + sweep * 0.35) + rim * 0.38) * on * (0.45 + 0.55 * level);
	ALBEDO = pow(max(tint * v, vec3(0.0)), vec3(2.2));
}

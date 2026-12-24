shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
// 宝箱が開いたときに、箱の口から広がる光の筋（TreasureHall3D）。power で強さ、中心ほど明るい。

uniform vec3 color : source_color = vec3(1.0, 0.8, 0.4);
uniform float power = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	// 一周でつながるように、角度には整数だけを掛ける
	float rays = 0.5 + 0.5 * sin(a * 9.0 + TIME * 0.35) * sin(a * 14.0 - TIME * 0.22);
	rays = smoothstep(0.35, 0.95, rays);
	float core = exp(-r * 5.0);
	float fade = smoothstep(1.0, 0.15, r);
	ALBEDO = mix(color, vec3(1.0, 0.96, 0.86), core * 0.7);
	ALPHA = clamp((rays * 0.62 * fade * fade + core * 0.85) * power, 0.0, 1.0);
}

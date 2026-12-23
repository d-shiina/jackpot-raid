shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, depth_test_disabled, blend_add;
// 停止結晶の外周の光と、結晶からリールへ昇る魔力。mode 0 = 輪、1 = 昇る光。

uniform int mode = 0;
uniform vec3 color = vec3(0.3, 1.0, 0.6);
uniform float gold = 0.0;
uniform float t = 0.0;            // 0..1
uniform float amount = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float light;
	if (mode == 0) {
		float r = length(p);
		float a = atan(p.y, p.x);
		float at = mix(0.52, 0.74, 1.0 - pow(1.0 - t, 3.0));
		float ring = 0.022 / (abs(r - at) + 0.022);
		float sweep = 0.55 + 0.45 * sin(a * 3.0 - t * 16.0);
		light = ring * ring * sweep;
		float at2 = at + 0.14;
		float beads = smoothstep(0.55, 1.0, cos(a * 12.0 + t * 9.0));
		light += gold * (0.020 / (abs(r - at2) + 0.020)) * beads * 1.2;
		light *= smoothstep(1.0, 0.92, r) * (1.0 - t * t);
	} else {
		float y = 1.0 - UV.y;       // 下から上へ
		float head = t * 1.35;
		float body = exp(-pow((y - head) * 3.2, 2.0)) * step(y, head + 0.4);
		float wob = 0.16 * sin(y * 14.0 - t * 22.0);
		light = (0.05 / (abs(p.x - wob) + 0.05) + 0.05 / (abs(p.x + wob) + 0.05)) * body * 0.7;
		light *= smoothstep(1.0, 0.6, abs(p.x)) * smoothstep(0.0, 0.1, y) * smoothstep(1.0, 0.8, y);
	}
	vec3 tint = mix(color, vec3(1.0, 0.80, 0.32), gold * 0.8);
	ALBEDO = pow(clamp(mix(tint, vec3(1.0), clamp(light * 0.35, 0.0, 0.7)) * light * amount, vec3(0.0), vec3(1.6)), vec3(2.2));
}

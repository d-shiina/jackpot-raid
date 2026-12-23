shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never, blend_premul_alpha;
// リールの窓のふち。枠に接する所だけを細く暗くして、リールが枠の奥にあることを見せる。
// ガラスの映り込みは付けない（上のコマに膜や影が掛かって見える、という指摘。2026-12-23）。
// 絵柄のある中央の色は変えない。

uniform vec2 half_size = vec2(0.232, 0.420);
uniform float strength = 0.50;

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * half_size;
	vec2 q = half_size - abs(p);
	float a = max(smoothstep(0.014, 0.0, q.x) * 0.55, smoothstep(0.012, 0.0, q.y) * 0.6) * strength;
	ALBEDO = vec3(0.006, 0.012, 0.014) * a;
	ALPHA = a;
}

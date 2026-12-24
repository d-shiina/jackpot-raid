shader_type spatial;
// 魔法陣の金属の部品（歯車・輪の縁）。古びた黄金に、溝を流れる青緑の魔力。見た目だけ。
render_mode blend_mix, cull_back, depth_draw_opaque, shadows_disabled, specular_schlick_ggx;
#include "res://shaders/sigil/sigil_common.gdshaderinc"

uniform float sweep = 0.0;       // 1 なら真上から時計回りに現れる（輪の縁用）
uniform float groove = 0.0;      // 溝の光の半径（0 で無し）

varying vec3 lp;

void vertex() {
	lp = VERTEX;
}

void fragment() {
	vec2 p = lp.xy;
	if (sweep > 0.5) p = vec2(lp.x, lp.z);           // TorusMesh は寝ているので、起こした座標で見る
	float turn = fract(atan(p.x, sweep > 0.5 ? -p.y : p.y) / TAU_);
	float tip = 0.0;
	if (sweep > 0.5 && draw < 1.0) {
		if (turn > draw) discard;
		tip = exp(-(draw - turn) * 30.0);
	}
	// 砕けるときは、かたまりごとに消える
	if (crack > 0.001 && h1(floor(turn * 40.0) + 3.0) < crack * 1.3 - 0.1) discard;
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	vec3 dark = gold * vec3(0.42, 0.34, 0.26);
	vec3 base = mix(dark, gold * vec3(0.98, 0.92, 0.80), smoothstep(0.15, 0.95, ndv) * 0.75);
	float r = length(p);
	float flow_line = groove > 0.0 ? smoothstep(0.035 * groove, 0.0, abs(r - groove)) : 0.0;
	float pulse = 0.55 + 0.45 * sin(turn * TAU_ * 2.0 - clock * 4.0);
	ALBEDO = to_linear(base);
	METALLIC = 0.6;
	ROUGHNESS = 0.32;
	SPECULAR = 0.7;
	vec3 em = gold * 0.30 * energy + gold * pow(1.0 - ndv, 2.5) * 0.7 * energy + teal * flow_line * pulse * 1.3 * energy + vec3(1.0, 0.95, 0.8) * tip * 2.0;
	EMISSION = to_linear(em);
}

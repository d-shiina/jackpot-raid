shader_type spatial;
// 魔法陣のまわりに浮かぶクリスタル。面ごとに明るさが変わり、芯が光る。見た目だけ。
render_mode blend_mix, unshaded, cull_back, depth_draw_opaque, shadows_disabled;

uniform vec3 gold = vec3(1.0, 0.76, 0.30);
uniform vec3 teal = vec3(0.22, 1.0, 0.90);
uniform float energy = 1.0;
uniform float clock = 0.0;
uniform float seed = 0.0;

varying vec3 lp;
varying vec3 wn;

void vertex() {
	lp = VERTEX;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float facet = 0.5 + 0.5 * dot(wn, normalize(vec3(-0.5, 0.75, 0.45)));
	float core = exp(-dot(lp.xz, lp.xz) * 60.0) * (0.75 + 0.25 * sin(clock * 3.0 + seed * 6.0));
	float vein = pow(0.5 + 0.5 * sin(lp.y * 38.0 - clock * 5.0 + seed * 9.0), 12.0);
	vec3 col = mix(teal * vec3(0.10, 0.38, 0.42), teal * vec3(0.8, 0.95, 0.95) + 0.12, facet * facet);
	col += teal * (core * 0.5 + vein * 0.25) * energy;
	col += mix(vec3(1.0), gold, 0.35) * pow(1.0 - ndv, 3.0) * 0.9;
	col += vec3(1.0) * smoothstep(0.93, 1.0, facet) * 0.7;
	ALBEDO = pow(max(col * (0.55 + 0.6 * energy), vec3(0.0)), vec3(2.2));
}

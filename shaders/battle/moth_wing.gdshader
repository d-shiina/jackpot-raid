shader_type spatial;
// 蛾の仮面の主の翅。地の紫、脈の筋、縁の金、目玉模様。目玉の色が、かぶっている仮面の役を表す。
render_mode unshaded, cull_disabled, shadows_disabled;

uniform vec3 eye = vec3(0.70, 0.62, 0.95);
uniform float masked = 0.35;

varying float rim;

void vertex() {
	rim = COLOR.r;
}

void fragment() {
	vec2 p = UV;
	float d = length(p);
	float a = atan(p.y, p.x + 0.0001);
	vec3 base = mix(vec3(0.10, 0.06, 0.17), vec3(0.34, 0.22, 0.46), smoothstep(0.05, 0.85, d));
	base *= 0.86 + 0.14 * sin(d * 46.0 + sin(a * 9.0) * 1.6);            // 鱗粉の段
	float vein = smoothstep(0.93, 1.0, abs(sin(a * 11.0))) * smoothstep(0.06, 0.2, d);
	base = mix(base, vec3(0.56, 0.42, 0.52), vein * 0.45);
	float band = smoothstep(0.74, 0.80, rim) * (1.0 - smoothstep(0.86, 0.90, rim));
	base = mix(base, vec3(0.80, 0.60, 0.32), band * 0.8);
	base = mix(base, vec3(0.10, 0.06, 0.12), smoothstep(0.93, 0.97, rim));
	float e = length((p - UV2) * vec2(1.0, 1.15));
	base = mix(base, vec3(0.86, 0.66, 0.34), 1.0 - smoothstep(0.120, 0.126, e));
	base = mix(base, vec3(0.07, 0.04, 0.10), 1.0 - smoothstep(0.104, 0.110, e));
	float iris = 1.0 - smoothstep(0.078, 0.086, e);
	base = mix(base, eye * (0.65 + 0.5 * masked), iris);
	base = mix(base, vec3(0.04, 0.02, 0.06), 1.0 - smoothstep(0.034, 0.040, e));
	base = mix(base, vec3(1.0), (1.0 - smoothstep(0.010, 0.015, length(p - UV2 - vec2(0.018, 0.020)))) * 0.9);
	ALBEDO = pow(base, vec3(2.2)) * (1.0 + iris * masked * 1.6);
}

shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, blend_add, depth_draw_never, fog_disabled;
// 灯火。板 1 枚をカメラへ向け、揺れる炎を描く。
uniform float clock = 0.0;
uniform float seed = 0.0;
uniform vec3 outer : source_color = vec3(1.0, 0.42, 0.10);
uniform vec3 inner : source_color = vec3(1.0, 0.88, 0.55);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	// 縦の軸は保ったまま、横だけカメラを向く
	vec3 side = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(side, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(cross(side, vec3(0.0, 1.0, 0.0)), 0.0), MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float t = clock * 1.7 + seed * 7.0;
	p.x += (vnoise(vec2(p.y * 3.0 - t * 1.6, seed)) - 0.5) * 0.55 * p.y;
	float width = 0.52 * pow(max(1.0 - p.y, 0.0), 0.75) * smoothstep(0.0, 0.16, p.y);
	float n = vnoise(vec2(p.x * 4.0 + seed, p.y * 4.0 - t * 2.4));
	float body = 1.0 - smoothstep(width * 0.55, width + 0.02, abs(p.x) + (n - 0.5) * 0.18 * p.y);
	float core = 1.0 - smoothstep(width * 0.12, width * 0.60, abs(p.x) + p.y * 0.16);
	float halo = exp(-dot(vec2(p.x, p.y - 0.32), vec2(p.x, p.y - 0.32)) * 5.0) * 0.20;
	vec2 e = abs(UV * 2.0 - 1.0);
	halo *= 1.0 - smoothstep(0.6, 1.0, max(e.x, e.y));
	ALBEDO = (mix(outer, inner, core) * body + outer * halo) * 1.05;
}

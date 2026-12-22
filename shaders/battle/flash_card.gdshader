shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
// カメラを向く閃光。mode 0: 当たりの星（十字の光条＋とげ）/ 1: 丸い衝撃の輪 / 2: 柔らかい光の玉 / 3: 絵（図柄の幻影）
uniform vec3 tint = vec3(1.0);
uniform float mode = 0.0;
uniform float progress = 0.0;
uniform float power = 1.0;
uniform float roll = 0.0;
uniform float seed = 0.0;
uniform sampler2D tex : source_color, filter_linear_mipmap;

float hash(float p) { return fract(sin(p * 127.1 + seed) * 43758.5453); }

void vertex() {
	mat4 m = VIEW_MATRIX * MODEL_MATRIX;
	vec2 size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	float c = cos(roll);
	float s = sin(roll);
	vec2 v = mat2(vec2(c, s), vec2(-s, c)) * (VERTEX.xy * size);
	POSITION = PROJECTION_MATRIX * (vec4(m[3].xyz, 1.0) + vec4(v, 0.0, 0.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	vec3 col = vec3(0.0);
	float out_t = 1.0 - progress;
	if (mode < 0.5) {
		float ang = atan(p.y, p.x) / 6.28318 + 0.5;
		float k = floor(ang * 26.0);
		float f = abs(fract(ang * 26.0) - 0.5) * 2.0;
		float len = (0.30 + 0.65 * hash(k)) * smoothstep(0.0, 0.25, progress + 0.12);
		float spike = smoothstep(len, len * 0.15, r) * smoothstep(1.0, 0.25, f + r * 0.6) * step(0.45, hash(k + 7.0));
		float cross_ = exp(-abs(p.y) * 60.0 / (0.25 + out_t)) * smoothstep(1.0, 0.0, abs(p.x)) + exp(-abs(p.x) * 90.0 / (0.25 + out_t)) * smoothstep(0.62, 0.0, abs(p.y));
		float core = exp(-r * r * (26.0 + 60.0 * progress));
		col = tint * (spike * 0.8 + cross_ * 0.8) + mix(tint, vec3(1.0), 0.8) * (core * 1.05 + cross_ * cross_ * 0.55);
		col *= out_t * out_t;
	} else if (mode < 1.5) {
		float at = mix(0.18, 0.93, 1.0 - pow(out_t, 3.0));
		float ring = smoothstep(0.10 * out_t + 0.01, 0.0, abs(r - at));
		float fill = smoothstep(at - 0.5, at, r) * step(r, at) * 0.28;
		col = mix(tint, vec3(1.0), ring * 0.5) * (ring + fill) * out_t;
	} else if (mode < 2.5) {
		col = tint * exp(-r * r * 4.5) * smoothstep(1.0, 0.6, r) * out_t;
	} else {
		vec4 t = texture(tex, UV);
		float line = 0.8 + 0.2 * sin(UV.y * 90.0 - TIME * 12.0);
		float rise = smoothstep(0.0, 0.2, progress) * (1.0 - smoothstep(0.55, 1.0, progress));
		float g = dot(t.rgb, vec3(0.35, 0.5, 0.15));
		col = pow(tint, vec3(1.0)) * (0.35 + g * 1.3) * t.a * line * rise;
	}
	ALBEDO = pow(max(col * power, vec3(0.0)), vec3(2.2));
}

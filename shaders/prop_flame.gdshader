shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
// 炎。縦の軸だけカメラを向く板に、揺らぎの画像を流して、芯・炎・縁の 3 段に塗り分ける。

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 core : source_color = vec3(1.0, 0.93, 0.62);
uniform vec3 body : source_color = vec3(1.0, 0.55, 0.12);
uniform vec3 edge : source_color = vec3(0.86, 0.17, 0.04);
uniform float energy = 1.6;
uniform float seed = 0.0;

void vertex() {
	// 縦軸ビルボード
	vec3 c = MODEL_MATRIX[3].xyz;
	vec3 f = CAMERA_POSITION_WORLD - c;
	f.y = 0.0;
	f = normalize(f + vec3(0.0, 0.0, 0.0001));
	vec3 r = normalize(cross(vec3(0.0, 1.0, 0.0), f));
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	vec3 w = c + r * VERTEX.x * sx + vec3(0.0, 1.0, 0.0) * VERTEX.y * sy;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}

void fragment() {
	vec2 uv = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float t = TIME + seed * 7.3;
	float n1 = texture(noise_tex, vec2(UV.x * 0.55 + seed, UV.y * 0.55 + t * 0.62)).r;
	float n2 = texture(noise_tex, vec2(UV.x * 0.9 - seed, UV.y * 0.8 + t * 1.05)).g;
	float n = n1 * 0.6 + n2 * 0.4 - 0.5;
	uv.x += n * 0.95 * uv.y + 0.10 * sin(t * 3.1 + uv.y * 4.0) * uv.y;
	// しずく形: 下が丸く、上へ細る
	float width = 0.62 * pow(clamp(1.0 - uv.y, 0.0, 1.0), 0.75) * smoothstep(-0.06, 0.20, uv.y);
	float d = 1.0 - abs(uv.x) / max(width, 0.001);
	float h = d - uv.y * 0.32 + n * 1.25;
	float a = smoothstep(0.02, 0.12, h) * smoothstep(0.0, 0.10, uv.y + 0.02);
	vec3 col = edge;
	col = mix(col, body, smoothstep(0.14, 0.24, h));
	col = mix(col, core, smoothstep(0.52, 0.66, h));
	ALBEDO = col * energy;
	ALPHA = a * clamp(d * 6.0, 0.0, 1.0);
}

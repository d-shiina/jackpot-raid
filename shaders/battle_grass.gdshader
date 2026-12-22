shader_type spatial;
render_mode cull_disabled, specular_disabled;
// 草むら。根元を暗く、先を明るく。風でゆっくり揺れる。time_scale は時間干渉の演出で遅くする。
uniform vec3 root : source_color = vec3(0.20, 0.34, 0.13);
uniform vec3 tip : source_color = vec3(0.66, 0.74, 0.30);
uniform float wind = 0.10;
uniform float clock = 0.0;
varying float h;
varying float shade;
void vertex() {
	h = UV.y;
	vec3 w = MODEL_MATRIX[3].xyz;
	shade = fract(sin(dot(w.xz, vec2(12.9, 78.2))) * 43758.5);
	float s = sin(clock * 1.6 + w.x * 0.7 + w.z * 0.5) + 0.4 * sin(clock * 3.7 + w.x * 2.0);
	VERTEX.x += s * wind * h * h;
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
	ALBEDO = mix(root, tip, h * h) * mix(0.82, 1.12, shade);
	ROUGHNESS = 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}

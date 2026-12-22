shader_type canvas_item;
render_mode unshaded;
// 着弾の瞬間だけの、画面のぶれ（中心から外へのぼかし）・色ずれ・集中線
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform vec2 center = vec2(0.5);
uniform float blur = 0.0;
uniform float lines = 0.0;
uniform float aspect = 1.7778;
uniform float seed = 0.0;
uniform vec3 tint = vec3(1.0);
float hash(float p) { return fract(sin(p * 127.1 + seed) * 43758.5453); }
void fragment() {
	vec2 d = SCREEN_UV - center;
	float r = length(d * vec2(aspect, 1.0));
	vec3 col = vec3(0.0);
	float amt = blur * smoothstep(0.05, 0.75, r);
	for (int i = 0; i < 9; i++) {
		float k = float(i) / 8.0;
		vec2 uv = SCREEN_UV - d * amt * k;
		col += vec3(texture(screen, uv + d * amt * 0.10).r, texture(screen, uv).g, texture(screen, uv - d * amt * 0.10).b);
	}
	col /= 9.0;
	float ang = atan(d.y, d.x * aspect) / 6.28318 + 0.5;
	float k = floor(ang * 140.0);
	float f = 1.0 - abs(fract(ang * 140.0) - 0.5) * 2.0;
	float start = 0.42 + 0.40 * hash(k);
	float line = step(0.62, hash(k + 3.0)) * smoothstep(start, start + 0.25, r) * smoothstep(0.0, 0.6, f);
	col = mix(col, tint, line * lines * 0.75);
	COLOR = vec4(col, 1.0);
}

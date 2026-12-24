shader_type spatial;
// 攻撃の斬撃・衝撃の板（加算）。progress 0→1 で弧が走って消える。見た目だけ。
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 tint = vec3(1.0, 0.95, 0.7);
uniform vec3 tint2 = vec3(1.0, 1.0, 1.0);
uniform float gain = 2.2;   // 明るさ。全画面の戦場では白く飛ばないよう下げる
uniform float progress = 0.0;
uniform float noise_amount = 0.0;
uniform float shape = 0.0;      // 0 三日月の斬撃、1 稲妻、2 六角の盾、3 輪（衝撃波）
uniform float seed = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7)) + seed) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float a = 0.0;
	float fade = 1.0 - smoothstep(0.55, 1.0, progress);
	if (shape < 0.5) {
		// 三日月: 外側の円から、ずらした内側の円を引く。左から右へ走る
		float outer = smoothstep(0.92, 0.84, length(p));
		float inner = smoothstep(0.80, 0.88, length(p - vec2(0.0, -0.22)));
		float wipe = smoothstep(progress * 3.2 - 1.2, progress * 3.2 - 0.6, p.x) ;
		a = outer * inner * (1.0 - wipe) * step(-0.25, p.y);
	} else if (shape < 1.5) {
		// 稲妻: 上から下へ折れ曲がる線
		float x = p.x + (vnoise(vec2(p.y * 5.0, 1.0)) - 0.5) * 0.7 + (vnoise(vec2(p.y * 17.0, 7.0)) - 0.5) * 0.18;
		float core = smoothstep(0.07, 0.0, abs(x));
		float halo = smoothstep(0.35, 0.0, abs(x)) * 0.35;
		float reach = step(1.0 - progress * 5.0, -p.y * 0.5 + 0.5);
		a = (core + halo) * reach * (0.6 + 0.4 * step(0.5, fract(progress * 9.0)));
	} else if (shape < 2.5) {
		// 六角の盾
		vec2 q = abs(p);
		float hex = max(q.x * 0.866 + q.y * 0.5, q.y);
		a = smoothstep(0.86, 0.80, hex) * (0.25 + 0.75 * smoothstep(0.62, 0.80, hex));
	} else {
		// 輪
		float r = length(p);
		float rr = mix(0.15, 0.9, progress);
		a = smoothstep(0.10, 0.0, abs(r - rr));
	}
	float n = vnoise(p * 6.0 + vec2(0.0, -TIME * 3.0));
	a *= mix(1.0, 0.4 + 1.2 * n, noise_amount);
	vec3 col = mix(tint, tint2, smoothstep(0.3, 1.0, a)) * a * fade * gain;
	ALBEDO = pow(max(col, vec3(0.0)), vec3(2.2));
}

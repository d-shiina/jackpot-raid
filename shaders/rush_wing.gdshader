shader_type spatial;
// 黄金の蝶の羽（半透明の魔力の膜）。板 1 枚に羽の形・翅脈・流れる光を描く。筐体の 3D 座標に付ける。
// UV: x は付け根（0）から先端（1）、y は幅方向。見た目だけ。
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 color = vec3(1.0, 0.74, 0.25);
uniform vec3 color2 = vec3(1.0, 0.97, 0.80);
uniform float amount = 1.0;
uniform float open = 1.0;       // 0 で閉じている、1 で先端まで開く
uniform float dissolve = 0.0;   // 崩壊（1 で消える）
uniform float lower = 0.0;      // 1 で後ろ羽（丸い形）
uniform float flow = 1.0;
uniform float veins = 1.0;      // 翅脈の細かさ（品質設定）

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

float cell_edge(vec2 x) {
	vec2 n = floor(x);
	vec2 f = fract(x);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 r = g + hash2(n + g) - f;
			float d = dot(r, r);
			if (d < f1) { f2 = f1; f1 = d; } else if (d < f2) { f2 = d; }
		}
	}
	return sqrt(f2) - sqrt(f1);
}

void fragment() {
	float u = UV.x;
	float v = UV.y - 0.5;
	// 羽の輪郭: 前羽は長く先が尖る、後ろ羽は丸い
	float prof_fore = 0.44 * pow(sin(3.14159 * pow(u, 0.50)), 0.8) * (1.0 - 0.45 * u);
	float prof_hind = 0.48 * pow(sin(3.14159 * pow(u, 0.8)), 0.6);
	float prof = mix(prof_fore, prof_hind, lower);
	float bend = mix(-0.10 * u * u + 0.03 * sin(u * 6.0), 0.06 * u, lower);   // 前縁をゆるく反らせる
	float inside = prof - abs(v - bend);
	float shape = smoothstep(0.0, 0.035, inside);
	float rim = smoothstep(0.07, 0.0, inside) * shape;
	// 付け根から放射状に伸びる太い翅脈と、あいだの網目
	float ang = atan(v - bend * 0.6, u + 0.04);
	float rays = smoothstep(0.42, 0.5, abs(fract(ang * 7.0 + 0.5) - 0.5) * 2.0 * 0.5 + 0.25) ;
	float main_vein = smoothstep(0.07, 0.0, abs(fract(ang * 3.6) - 0.5)) * smoothstep(0.02, 0.12, u);
	float net = smoothstep(0.07, 0.0, cell_edge(vec2(u * 9.0, v * 7.0) * (0.6 + 0.4 * veins)));
	// 羽の中を付け根から先へ流れる光
	float run = pow(0.5 + 0.5 * sin(u * 16.0 - TIME * flow * 3.5 + ang * 2.0), 4.0);
	float shimmer = noise(vec2(u * 6.0 - TIME * 0.3, v * 8.0 + TIME * 0.2));
	float membrane = 0.22 + 0.12 * shimmer + 0.25 * smoothstep(0.18, 0.0, inside);
	float lines = clamp(main_vein * 0.9 + net * 0.55 * veins + rays * 0.0, 0.0, 1.5);
	float glow = membrane * (0.7 + 0.6 * run) + lines * (0.6 + 0.9 * run) + rim * 1.4;
	// 膜は見る向きと位置でほんのり色が変わる（緑〜桃）
	vec3 iri = 0.5 + 0.5 * cos(6.2831 * (u * 0.9 + v * 1.3 + shimmer * 0.25 + vec3(0.0, 0.33, 0.67)));
	vec3 col = mix(color, color2, clamp(lines * run + rim * 0.5, 0.0, 1.0));
	col = mix(col, col * (0.6 + 0.8 * iri), 0.35 * (1.0 - lines));
	// 開き具合（付け根から先へ）と崩壊（穴が広がって消える）
	float reveal = smoothstep(open, open - 0.25, u) * step(0.001, open);
	float holes = smoothstep(dissolve * 1.2 - 0.2, dissolve * 1.2, noise(vec2(u * 14.0, v * 14.0)) + (1.0 - u) * 0.15);
	// 付け根は抑える（敵や紋章が白く飛ばないように）
	col *= glow * shape * reveal * holes * amount * (0.35 + 0.65 * smoothstep(0.0, 0.35, u));
	ALBEDO = pow(max(col, vec3(0.0)), vec3(2.2));
}

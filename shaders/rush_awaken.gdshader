shader_type spatial;
// RUSH 中の筐体の覚醒（石の亀裂から漏れる黄金の光と、表面を流れる魔力）。
// 装備の発光（equip_aura）の next_pass として石の部品に重ねる加算の膜。見た目だけで、結果には関与しない。
// 亀裂は物体の位置から作る模様なので、モデルの形に沿って出る。リールには掛けない。
render_mode blend_add, unshaded, cull_back, depth_draw_never, shadows_disabled;

uniform vec3 color = vec3(1.0, 0.72, 0.22);    // sRGB 相当
uniform vec3 color2 = vec3(1.0, 0.90, 0.55);   // 亀裂の芯・流れる光
uniform float amount = 0.0;                    // 全体の強さ（0 で見えない）
uniform float spread = 9.0;                    // origin から光が届いている距離（突入時に広げる）
uniform vec3 origin = vec3(0.0, 2.2, 1.0);     // 蝶の紋章の位置（ワールド）
uniform float crack_scale = 2.3;
uniform float flow = 0.6;                      // 魔力の流れの速さ
uniform float face = 0.06;                     // 面全体のうっすらした光
uniform float detail = 1.0;                    // 細い亀裂の量（品質設定で 0 にできる）

varying vec3 wp;

vec3 hash3(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453);
}

// セルの境目までの近さ（0 が境目）。亀裂の線に使う。
float cell_edge(vec3 x) {
	vec3 n = floor(x);
	vec3 f = fract(x);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int k = -1; k <= 1; k++) {
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec3 g = vec3(float(i), float(j), float(k));
				vec3 r = g + hash3(n + g) - f;
				float d = dot(r, r);
				if (d < f1) { f2 = f1; f1 = d; } else if (d < f2) { f2 = d; }
			}
		}
	}
	return sqrt(f2) - sqrt(f1);
}

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float e = cell_edge(wp * crack_scale);
	float line = smoothstep(0.030, 0.0, e);
	float halo = smoothstep(0.16, 0.0, e) * 0.16;
	if (detail > 0.01) {
		float e2 = cell_edge(wp * crack_scale * 2.6 + vec3(7.3, 1.1, 4.2));
		line += 0.35 * detail * smoothstep(0.03, 0.0, e2);
	}
	// 亀裂に沿って流れる光（下から上、中心から外へ）
	float d = distance(wp, origin);
	float run = 0.5 + 0.5 * sin(d * 5.0 - TIME * flow * 6.0 + wp.y * 3.0);
	run = pow(run, 3.0);
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fres = pow(1.0 - ndv, 2.4);
	// 届いている範囲と、その先端の明るい縁
	float reach = smoothstep(spread, spread - 0.5, d);
	float front = smoothstep(0.35, 0.0, abs(d - spread)) * step(spread, 8.0);
	float glow = (line * (0.55 + 0.9 * run) + halo + face * (0.4 + fres * 2.0)) * reach;
	vec3 col = mix(color, color2, clamp(line * (0.3 + run), 0.0, 1.0)) * glow;
	col += color2 * front * (0.25 + line);
	col *= amount;
	ALBEDO = pow(max(col, vec3(0.0)), vec3(2.2));
}

shader_type spatial;
// 祝福演出の粒（MultiMesh 1 枚ごとに 1 種類）。位置は時刻 t だけから決まるので、止める・巻き戻す・遅くするがそのまま効く。見た目だけ。
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;

uniform int mode = 0;                 // 0 吸い込み / 1 破片の飛散 / 2 光の帯 / 3 黄金の滝 / 4 噴き上がるコイン
uniform float t = 0.0;                // 0: 演出の時刻、1・2: 解放からの秒数、3: 落ちた距離
uniform float amount = 0.0;           // 明るさ
uniform float rush = 0.0;             // 0: 吸い込みの勢い（0〜1）
uniform vec3 focus = vec3(0.0, 1.6, 1.0);
uniform vec3 color = vec3(1.0, 0.76, 0.3);     // sRGB
uniform vec3 color2 = vec3(1.0, 0.96, 0.8);
uniform float rainbow = 0.0;
uniform float glint_time = 0.0;
uniform float rise = 0.0;             // 3: 1 なら下から舞い上がる（火の粉）
uniform float until = 3.0;            // 4: 噴き出しが止まる時刻

varying vec4 seed;
varying float bright;

vec3 hue(float h) {
	return clamp(abs(mod(h * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
}

vec3 dir_of(vec4 s) {
	float z = s.y * 2.0 - 1.0;
	float a = s.x * 6.28318;
	return vec3(sqrt(1.0 - z * z) * vec2(cos(a), sin(a)), z);
}

void vertex() {
	seed = INSTANCE_CUSTOM;
	vec3 at = focus;
	vec2 corner = VERTEX.xy;          // 1×1 の板
	bright = 1.0;
	vec3 view_off;
	if (mode == 0) {
		// 外側の球面から、回り込みながら中心へ吸い込まれる
		vec3 d = dir_of(seed);
		d.z = d.z * 0.5 + 0.1;
		float k = fract(seed.z + t * mix(0.35, 1.1, seed.w));
		float fall = 1.0 - pow(k, 1.6);
		float r = mix(1.4, 4.2, seed.w) * fall;
		float a = (1.0 - fall) * 2.6 * (fract(seed.w * 13.0) > 0.5 ? 1.0 : -1.0);
		d.xy = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * d.xy;
		at += d * r;
		bright = smoothstep(0.0, 0.25, k) * (0.4 + 0.9 * k);
		vec3 c = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
		vec3 dv = normalize((VIEW_MATRIX * vec4(d, 0.0)).xyz + vec3(1e-4));
		vec2 along = normalize(dv.xy + vec2(1e-4));
		float len = 0.05 + 0.30 * k * rush;
		view_off = vec3(along * corner.y * len + vec2(-along.y, along.x) * corner.x * mix(0.025, 0.055, seed.w), 0.0);
		VERTEX = c + view_off;
	} else if (mode == 1) {
		// 黄金の破片: 弾け飛び、空気に止められ、回りながら落ちる
		vec3 d = dir_of(seed);
		d.z = d.z * 0.6 + 0.35;
		d.y += 0.25;
		float v = mix(3.5, 13.0, seed.w * seed.w);
		float drag = mix(1.6, 3.2, seed.z);
		at += d * v * (1.0 - exp(-drag * t)) / drag;
		at.y -= 0.9 * t * t * mix(0.4, 1.0, seed.z);
		float sp = mix(3.0, 11.0, seed.z);
		float a1 = seed.x * 6.28 + t * sp;
		float a2 = seed.y * 6.28 + t * sp * 0.7;
		vec3 ax = vec3(cos(a1), sin(a1), 0.0);
		vec3 ay = vec3(-sin(a1) * cos(a2), cos(a1) * cos(a2), sin(a2));
		float size = mix(0.035, 0.13, seed.w * seed.x);
		// 三角のかけら（板の角を 1 つへ寄せる）
		vec2 tri = vec2(corner.x * (0.5 - corner.y) * 1.6, corner.y);
		vec3 w = at + (ax * tri.x + ay * tri.y) * size;
		vec3 nrm = cross(ax, ay);
		bright = (0.25 + 1.5 * pow(abs(dot(nrm, normalize(vec3(0.3, 0.5, 0.8)))), 4.0)) * smoothstep(2.6, 0.8, t);
		VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	} else if (mode == 2) {
		// 光の帯: 中心から放射状に伸び、先へ抜けて消える
		vec3 d = dir_of(seed);
		d.z = d.z * 0.35 + 0.15;
		d = normalize(d);
		float sp = mix(5.0, 12.0, seed.w);
		float head = sp * (1.0 - exp(-2.4 * t)) / 2.4 * 1.6;
		float tail = max(0.0, head - mix(0.8, 2.8, seed.z) * exp(-1.2 * t));
		float r = mix(tail, head, corner.y + 0.5) + 0.25;
		vec3 c = (VIEW_MATRIX * vec4(at + d * r, 1.0)).xyz;
		vec3 dv = (VIEW_MATRIX * vec4(d, 0.0)).xyz;
		vec2 side = normalize(vec2(-dv.y, dv.x) + vec2(1e-4));
		float wide = mix(0.012, 0.075, seed.x * seed.z) * (0.4 + 0.6 * (corner.y + 0.5));
		VERTEX = c + vec3(side * corner.x * wide, 0.0);
		bright = smoothstep(1.1, 0.15, t) * mix(0.5, 1.4, seed.w);
	} else if (mode == 4) {
		// ドパドパ噴き上がるコイン: 筐体の左右から柱のように上がり、受け皿からは手前へこぼれる
		float period = mix(1.05, 1.65, seed.w);
		float cyc = t / period + seed.y;
		float age = fract(cyc) * period;
		float born = t - age;
		float r2 = fract(seed.x * 57.3 + floor(cyc) * 0.37);
		float side = seed.x < 0.5 ? -1.0 : 1.0;
		vec3 v;
		if (seed.z < 0.78) {
			at = vec3(side * 1.22, 0.75, 1.0);
			v = vec3(side * mix(-0.15, 1.5, r2 * r2), mix(4.2, 7.2, seed.w), mix(-0.4, 0.9, r2));
		} else {
			at = vec3(side * 0.55 * r2, 0.62, 1.5);
			v = vec3(side * mix(0.4, 2.2, r2), mix(1.6, 2.8, seed.w), mix(0.4, 1.5, r2));
		}
		at += v * age - vec3(0.0, 4.3 * age * age, 0.0);
		float on = step(0.0, born) * step(born, until);
		float spin = seed.w * 6.28 + age * mix(7.0, 16.0, r2);
		float face = abs(cos(spin));
		bright = on * (0.35 + 1.5 * pow(face, 6.0)) * smoothstep(0.0, 0.06, age) * smoothstep(period, period - 0.15, age);
		float size = mix(0.050, 0.115, r2 * seed.w) * on;
		VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz + vec3(corner.x * size * max(face, 0.12), corner.y * size, 0.0);
	} else {
		// 黄金の粒の滝: 上から降り続け、舞い落ちる。t は落ちた距離（速さの変化は CPU 側で積分）
		float w01 = seed.x * 2.0 - 1.0;
		at = vec3(w01 * 3.6, 0.0, mix(-1.6, 2.4, seed.z));
		float drop = fract(seed.y + t * mix(0.10, 0.20, seed.w));
		at.y = mix(4.6, -0.1, mix(drop, 1.0 - drop, rise));
		at.x += sin(drop * 9.0 + seed.w * 20.0) * 0.14;
		// 幕のような濃淡（滝の筋）
		float curtain = 0.45 + 0.55 * sin(w01 * 14.0 + seed.z * 2.0);
		// リールの正面は薄くする
		float front = smoothstep(0.55, 1.1, abs(at.x)) + step(at.z, 0.6);
		bright = max(curtain, 0.15) * smoothstep(0.0, 0.08, drop) * smoothstep(1.0, 0.85, drop) * clamp(front, 0.4, 1.0);
		bright *= 0.55 + 0.9 * pow(0.5 + 0.5 * sin(glint_time * mix(4.0, 11.0, seed.w) + seed.x * 40.0), 6.0);
		vec3 c = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
		float size = mix(0.026, 0.080, seed.w * seed.w);
		VERTEX = c + vec3(corner.x * size, corner.y * size * 2.6, 0.0);
	}
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float shape;
	if (mode == 1) {
		shape = 1.0;
	} else if (mode == 2) {
		shape = (1.0 - p.x * p.x) * smoothstep(1.0, 0.6, abs(p.y));
	} else if (mode == 4) {
		float d = length(p);
		shape = smoothstep(1.0, 0.86, d) * (0.45 + 0.75 * smoothstep(0.16, 0.0, abs(d - 0.76)) + 0.5 * smoothstep(0.5, 0.0, length(p - vec2(-0.3))));
	} else {
		float d = dot(p, p);
		shape = max(0.0, 1.0 - d);
		shape = shape * shape + 0.8 * smoothstep(0.10, 0.0, d);
	}
	vec3 c = mix(color, color2, clamp(seed.z * 0.7 + shape * 0.3, 0.0, 1.0));
	c = mix(c, mix(vec3(1.0), hue(seed.x + seed.y + glint_time * 0.25), 0.88), step(1.0 - rainbow, fract(seed.w * 7.0 + 0.001)));
	vec3 col = c * shape * bright * amount;
	ALBEDO = pow(max(col, vec3(0.0)), vec3(2.2));
}

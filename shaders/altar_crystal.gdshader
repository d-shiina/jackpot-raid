shader_type spatial;
render_mode blend_mix, unshaded, cull_back, shadows_disabled, fog_disabled;
// 祭壇の水晶（起動核・停止結晶・運命の欠片）。半透明の殻で、奥に置いた紋章や文字が透けて見える。
// 面ごとの映り込み・縁の明るさ・内側の光・星屑・亀裂を重ねる。見た目だけで、結果には関与しない。

uniform vec3 tint = vec3(1.0);          // 頂点の色に掛ける色（sRGB 相当）
uniform float energy = 0.4;             // 0 で減光、1 で点灯
uniform float flash = 0.0;              // 押した瞬間の白い光
uniform float core = 0.4;               // 中心の光
uniform vec3 center = vec3(0.0, 0.03, 0.0);
uniform float core_size = 0.05;
uniform float facet = 1.0;              // 1 で面を平らに見せる（0 はなめらかな面）
uniform float clarity = 0.42;           // 正面から見たときの不透明度
uniform float dust = 1.0;               // 星屑の量
uniform float dust_scale = 60.0;
uniform float crack = 0.0;              // 0..1 亀裂
uniform float swirl = 0.0;              // 中の光が中心へ集まる量
uniform float sheen = 1.0;              // 空の映り込みの量
uniform float glint = 0.0;              // 磨いた石の、小さく鋭い映り込みと、奥の縁の光
uniform float fade = 1.0;               // 0 で見えない

varying vec3 obj;
varying vec3 eye;

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	obj = VERTEX;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

void fragment() {
	vec3 n = NORMAL;
	if (facet > 0.5) {
		n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		n *= sign(dot(n, VIEW) + 1e-5);
	}
	float ndv = clamp(dot(n, VIEW), 0.0, 1.0);
	float fres = pow(1.0 - ndv, 2.0);
	vec3 r = reflect(-VIEW, n);
	float band = 0.45 * smoothstep(0.20, 0.55, r.y) + 0.75 * smoothstep(0.72, 0.90, r.y) * smoothstep(1.0, 0.95, r.y);
	band += 0.20 * smoothstep(0.55, 0.85, r.x);
	band *= sheen;
	vec3 base = clamp(COLOR.rgb, 0.0, 1.2) * tint;
	vec3 dir = normalize(obj - eye);
	// 視線が中心のどれだけ近くを通るか（奥行きのある光に見える）
	float d = length(cross(dir, obj - center)) / core_size;
	float heart = exp(-d * d * 1.4);
	float halo = exp(-d * 1.3);
	// 星屑: 奥行きの違う 3 枚の層
	float stars = 0.0;
	for (int i = 0; i < 3; i++) {
		vec3 p = obj + dir * (0.012 + 0.018 * float(i));
		p = mix(p, center + (p - center) * (1.0 + 0.5 * fract(TIME * 0.9 + float(i) * 0.33)), swirl);
		p = p * dust_scale + vec3(0.0, -TIME * (0.25 + 0.2 * float(i)), float(i) * 7.3);
		vec3 c = floor(p);
		float h = hash(c);
		vec3 f = fract(p) - 0.5 - (vec3(hash(c + 3.1), hash(c + 5.7), hash(c + 9.2)) - 0.5) * 0.6;
		stars += step(0.80, h) * smoothstep(0.20, 0.02, length(f)) * (0.5 + 0.5 * sin(TIME * 3.0 + h * 60.0));
	}
	vec3 pale = mix(base, vec3(1.0), 0.55);
	vec3 col = base * (0.16 + 0.42 * energy);
	col += base * fres * (0.35 + 0.65 * energy);
	col += pale * band * (0.18 + 0.30 * energy);
	col += pale * heart * core * (0.25 + 0.75 * energy);
	col += base * halo * core * 0.55 * energy;
	col += pale * stars * dust * (0.15 + 0.85 * energy);
	float a = clarity + 0.45 * fres + 0.35 * band + 0.4 * heart * core * energy + stars * dust * 0.4;
	if (glint > 0.0) {
		// 奥の左肩に沿う細い三日月と、その向かいの淡い返り
		vec2 q = obj.xz / 0.093;
		float arc_r = length(q);
		float back = dot(normalize(q + 1e-5), normalize(vec2(-0.45, -0.90)));
		float spot = smoothstep(0.62, 0.70, arc_r) * smoothstep(0.84, 0.78, arc_r) * smoothstep(0.74, 0.95, back);
		spot += 0.30 * smoothstep(0.70, 0.76, arc_r) * smoothstep(0.86, 0.81, arc_r) * smoothstep(0.80, 0.96, -back);
		float rim = smoothstep(0.72, 0.30, ndv);
		col += (vec3(1.0) * spot * 0.62 + pale * rim * (0.16 + 0.34 * energy)) * glint;
		a += (spot * 0.5 + rim * 0.35) * glint;
	}
	if (crack > 0.0) {
		// 亀裂: 細かいかけらの境目
		vec3 q = obj * 46.0;
		vec3 c = floor(q);
		float m1 = 9.0;
		float m2 = 9.0;
		for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) for (int z = -1; z <= 1; z++) {
			vec3 g = c + vec3(float(x), float(y), float(z));
			vec3 o = vec3(hash(g), hash(g + 17.0), hash(g + 31.0));
			float dd = length(g + o - q);
			if (dd < m1) { m2 = m1; m1 = dd; } else if (dd < m2) { m2 = dd; }
		}
		float line = smoothstep(0.10 * crack + 0.01, 0.0, m2 - m1) * crack;
		col += vec3(1.0) * line * 1.3;
		a += line;
	}
	col += mix(pale, vec3(1.0), 0.6) * flash * (0.35 + 0.65 * halo);
	a += flash * 0.5;
	ALBEDO = pow(clamp(col, 0.0, 1.35), vec3(2.2));
	ALPHA = clamp(a, 0.0, 0.97) * fade;
}

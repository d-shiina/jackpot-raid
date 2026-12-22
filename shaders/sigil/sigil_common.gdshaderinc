// PERFECT 魔法陣の共通部品: 色、線、ひび割れ、リール窓とボタンの抜き。色の計算は sRGB 相当で行い、最後に直す。
// 板 1 枚の中心が原点、板の端が ±1。回転はノードの回転で行う（シェーダーでは回さない）。

uniform vec3 gold = vec3(1.0, 0.76, 0.30);
uniform vec3 teal = vec3(0.22, 1.0, 0.90);
uniform float energy = 1.0;
uniform float draw : hint_range(0.0, 1.0) = 1.0;     // 真上から時計回りに描けた割合
uniform float lit : hint_range(0.0, 1.2) = 1.0;      // 古代文字が点いた割合
uniform float clock = 0.0;                           // 魔力の流れの時刻（止めれば流れも止まる）
uniform float flow = 0.5;                            // 流れる魔力の量
uniform float backing : hint_range(0.0, 1.0) = 0.45; // 線の下に敷く暗さ（明るい空や石の上でも線が見えるように）
uniform float crack : hint_range(0.0, 1.0) = 0.0;    // 0 無傷 → 1 砕けて消える
uniform float scatter = 0.35;                        // 砕けたかけらが外へ飛ぶ距離
// リール窓（中心 xy・半径 zw）と停止ボタン（xy・半径 z）。絵柄・判定ライン・ボタンの上には何も描かない
uniform float mask_on = 0.0;
uniform vec3 origin = vec3(0.0);
uniform vec4 window = vec4(0.0, 0.0, 0.7, 0.4);
uniform vec3 button_0 = vec3(0.0);
uniform vec3 button_1 = vec3(0.0);
uniform vec3 button_2 = vec3(0.0);

const float TAU_ = 6.28318531;

float h1(float n) { return fract(sin(n * 127.1) * 43758.5453); }
vec2 h2(vec2 p) { return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453); }

// 太さ w の線。fw は 1 画素の大きさ。遠くでも途切れないように 1 画素より細くしない
float line(float d, float w, float fw) {
	float hw = max(w, fw * 0.75);
	return 1.0 - smoothstep(hw - fw * 0.5, hw + fw, d);
}
// 線のまわりのにじみ
float halo(float d, float size) { return exp(-max(d, 0.0) / size); }

float seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	return length(pa - ba * clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0));
}

float rect_sd(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

// 窓とボタンの外なら 1。wp は魔法陣の中心からのワールド座標
float keep_clear(vec2 wp) {
	if (mask_on < 0.001) return 1.0;
	float d = rect_sd(wp - window.xy, window.zw, 0.03);
	d = min(d, length(wp - button_0.xy) - button_0.z);
	d = min(d, length(wp - button_1.xy) - button_1.z);
	d = min(d, length(wp - button_2.xy) - button_2.z);
	return mix(1.0, smoothstep(0.0, 0.035, d), mask_on);
}

// ひび割れ。x: かけらが残っている量、y: 割れ目の光。p はかけらごとにずらして書き戻す
vec2 shatter(inout vec2 p, float scale) {
	if (crack < 0.001) return vec2(1.0, 0.0);
	vec2 dir = normalize(p + vec2(1e-5));
	// かけらごとの飛ぶ量は、いちど元の位置を求めてから決める
	vec2 q = p / (1.0 + scatter * crack * crack);
	vec2 g = q * scale;
	vec2 n = floor(g);
	vec2 f = fract(g);
	float f1 = 9.0;
	float f2 = 9.0;
	vec2 id = vec2(0.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 o = vec2(float(i), float(j));
			vec2 r = o + h2(n + o) - f;
			float m = dot(r, r);
			if (m < f1) { f2 = f1; f1 = m; id = n + o; } else if (m < f2) { f2 = m; }
		}
	}
	vec2 rnd = h2(id + 5.0);
	float gap = sqrt(f2) - sqrt(f1);
	float c = clamp(crack * 1.25, 0.0, 1.0);
	float left = 1.0 - smoothstep(rnd.x * 0.65 + 0.12, rnd.x * 0.65 + 0.38, c);
	float open = 0.10 * smoothstep(0.0, 0.5, c);
	float edge = smoothstep(open + 0.05, open, gap) * smoothstep(0.0, 0.10, c);
	p = q + (rnd - 0.5) * 0.10 * c * c + dir * rnd.y * 0.06 * c;
	return vec2(left * (1.0 - smoothstep(open, 0.0, gap) * step(0.05, c)), edge * left * (1.0 - c));
}

vec3 to_linear(vec3 c) { return pow(max(c, vec3(0.0)), vec3(2.2)); }

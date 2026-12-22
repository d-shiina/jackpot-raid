shader_type canvas_item;
// 祝福演出の画面全体の効果: 周辺の暗転と収束、静止の黒と黄金の光、衝撃波のゆがみ、空間のひび割れ、放射する光、閃光。見た目だけ。
render_mode unshaded, blend_disabled;

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform bool linear_canvas = false;
uniform float aspect = 1.7778;
uniform vec2 center = vec2(0.5, 0.5);
uniform vec3 color = vec3(1.0, 0.76, 0.3);
uniform vec3 color2 = vec3(1.0, 0.96, 0.8);
uniform vec3 wave_color = vec3(1.0, 0.9, 0.7);
uniform float dark = 0.0;          // 周辺の暗さ
uniform float hole = 1.2;          // 明るく残る円の半径（画面の高さを 1 とする）
uniform float pinch = 0.0;         // 中心へ押し縮められるゆがみ
uniform float core = 0.0;          // 中央の光
uniform float core_size = 0.02;
uniform float wave = -1.0;         // 衝撃波の半径（負で無し）
uniform float wave_power = 0.0;
uniform float crack = 0.0;         // ひびの明るさ
uniform float crack_reach = 0.0;   // ひびが届いた半径
uniform float crack_shift = 0.0;   // かけらごとのずれ
uniform float rays = 0.0;          // 放射する光
uniform float ray_time = 0.0;
uniform float flash = 0.0;
uniform float rainbow = 0.0;
uniform float chroma = 0.0;

float h1(float n) { return fract(sin(n * 127.1) * 43758.5453); }
vec2 h2(vec2 p) { return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453); }
vec3 hue(float h) { return clamp(abs(mod(h * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0); }

vec3 fetch(vec2 uv) {
	vec3 c = texture(screen, clamp(uv, vec2(0.001), vec2(0.999))).rgb;
	return linear_canvas ? pow(max(c, vec3(0.0)), vec3(1.0 / 2.2)) : c;
}

float ray_noise(float a, float n, float s) {
	float x = a / 6.28318 * n;
	float i = floor(x);
	float f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(h1(mod(i, n) + s), h1(mod(i + 1.0, n) + s), f);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 p = (uv - center) * vec2(aspect, 1.0);
	float d = length(p);
	vec2 dir = p / max(d, 1e-4);
	vec2 off = vec2(0.0);
	off += dir * pinch * 0.10 * smoothstep(0.0, 0.9, d) * d;
	// 衝撃波: 輪の前後で像が押し出される
	float ring = 0.0;
	if (wave >= 0.0) {
		float w = 0.05 + wave * 0.10;
		float x = (d - wave) / w;
		ring = exp(-x * x);
		off -= dir * ring * x * wave_power * 0.06;
	}
	// 空間のひび割れ（中心ほど細かい）
	float edge = 0.0;
	if (crack > 0.001) {
		vec2 q = dir * pow(d, 0.62) * 5.2;
		vec2 n = floor(q);
		vec2 f = fract(q);
		float f1 = 9.0;
		float f2 = 9.0;
		vec2 id = vec2(0.0);
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec2 g = vec2(float(i), float(j));
				vec2 r = g + h2(n + g) - f;
				float m = dot(r, r);
				if (m < f1) { f2 = f1; f1 = m; id = n + g; } else if (m < f2) { f2 = m; }
			}
		}
		float reach = smoothstep(crack_reach, crack_reach - 0.12, d);
		edge = smoothstep(0.055, 0.0, sqrt(f2) - sqrt(f1)) * reach;
		off += (h2(id + 7.0) - 0.5) * crack_shift * 0.09 * reach;
	}
	vec2 suv = uv + off / vec2(aspect, 1.0);
	vec3 col;
	float ca = chroma * d * 0.02;
	if (ca > 0.0002) {
		vec2 o = dir * ca / vec2(aspect, 1.0);
		col = vec3(fetch(suv + o).r, fetch(suv).g, fetch(suv - o).b);
	} else {
		col = fetch(suv);
	}
	// 周辺から中心へ迫る闇
	float shade = dark * smoothstep(hole, hole + 0.10 + hole * 0.55, d);
	col *= 1.0 - shade;
	// 放射する光
	float a = atan(p.y, p.x) + 3.14159;
	if (rays > 0.001) {
		float r1 = ray_noise(a + ray_time * 0.10, 46.0, 3.0) * ray_noise(a - ray_time * 0.16, 27.0, 11.0);
		float beam = smoothstep(0.30, 0.95, r1) * exp(-d * 0.9) * smoothstep(0.05, 0.30, d);
		vec3 rc = mix(color, color2, 0.35);
		rc = mix(rc, 0.35 + 0.65 * hue(a / 6.28318 + ray_time * 0.08), rainbow * 0.75);
		col += rc * beam * rays * 1.25;
	}
	col += wave_color * ring * wave_power * 0.55;
	col += mix(color2, vec3(1.0), 0.4) * edge * crack;
	// 中央の光（静止の間はこれだけが残る）
	float g = d / max(core_size, 1e-4);
	col += (color2 * exp(-g * g) + color * 0.5 * exp(-g * 0.9)) * core;
	// 白金の閃光（中心ほど強い）
	col = mix(col, vec3(1.0, 0.98, 0.90), clamp(flash * (1.12 - 0.30 * d), 0.0, 1.0));
	COLOR = vec4(linear_canvas ? pow(max(col, vec3(0.0)), vec3(2.2)) : col, 1.0);
}

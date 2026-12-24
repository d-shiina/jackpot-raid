shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
// 祭壇に彫られた魔力の回路。UV.x は流れの始まりからの距離（m）、UV.y は幅。
// ふだんは溝の底で静かに灯るだけで動かない。合図（wave）のときだけ、やわらかい光が始まりから終わりへ通る。

uniform vec3 color = vec3(0.30, 0.95, 0.82);
uniform vec3 color2 = vec3(0.90, 1.0, 0.95);
uniform float level = 0.35;       // 常時の明るさ
uniform float wave = -1.0;        // 光の波の先頭（m）。負で無し
uniform float wave_power = 0.0;
uniform float flow = 0.0;         // 常時流れる光の粒の濃さ。0 で動かない（D-090）
uniform float speed = 0.22;       // 粒の流れの速さ
uniform float beads = 9.0;        // 1m あたりの光の粒
uniform float jitter = 0.0;       // 放電（雷）
uniform float beat = 0.0;         // 脈動（血）。0..1

void fragment() {
	float x = UV.x;
	float v = UV.y;
	float w = 0.0;
	if (wave >= 0.0) {
		float d = wave - x;
		w = wave_power * smoothstep(-0.10, 0.06, d) * exp(-max(d, 0.0) * 3.5);
	}
	if (jitter > 0.0) {
		v += min(w, 1.0) * jitter * 0.35 * (fract(sin(floor(x * 60.0) * 12.9 + floor(TIME * 18.0) * 78.2) * 43758.5) - 0.5);
	}
	float across = 1.0 - abs(v * 2.0 - 1.0);
	float line = 0.35 * smoothstep(0.05, 0.45, across) + 0.65 * smoothstep(0.35, 0.90, across);
	float bead = flow * pow(0.5 + 0.5 * sin((x * beads - TIME * speed * beads) * 6.2831), 6.0);
	float g = level * (1.0 + 0.75 * bead) * (1.0 + 0.2 * beat);
	vec3 c = mix(color, color2, clamp(bead * 0.35 + w * 0.6, 0.0, 1.0)) * line * (g + w * 1.5);
	c += vec3(0.035, 0.045, 0.045);
	ALBEDO = pow(clamp(c, 0.0, 1.3), vec3(2.2));
}

// 筐体の液晶の映像。背景いっぱいの面（battle_lcd）と、リールの窓のまわりの面（battle_lcd_window）が同じ絵を出す。
// 映像らしさ（走査線・画素・色ずれ・光の帯・ざらつき・ガラスの映り込み）は video でまとめて消える。
// 戦闘へ入るときに video を 0 へ下げるので、液晶の中の戦場がそのまま本物になる。

uniform sampler2D screen : source_color, filter_linear, repeat_disable;
uniform sampler2D inside : source_color, filter_linear, repeat_disable;   // 映像の中にだけ映る物（空・羽・光輪）。黒い背景に描いた絵
uniform float inside_amount = 0.0;
uniform float inside_cover = 0.0;   // 空が後ろの戦場を隠す割合。羽や光輪は足し合わせるだけなので 0
uniform sampler2D composed : source_color, filter_linear, repeat_disable; // 祝福演出の間だけ: 効果まで重ね終わった 1 枚（battle_lcd_base）
uniform float composed_amount = 0.0;
uniform vec3 tint = vec3(1.0);
uniform float shade = 0.0;          // 操作の画面で、下側（リールと祭壇の後ろ）を落ち着かせる量
uniform float pulse = 0.0;          // 戦闘へ入る合図の光
uniform vec3 pulse_color : source_color = vec3(0.45, 1.0, 0.88);
uniform float video = 1.0;          // 映像の効果の全体の量
uniform float scanline = 0.16;      // 走査線の濃さ
uniform float grid = 0.10;          // 画素の赤・緑・青の並び
uniform float fringe = 0.0022;      // 端の色ずれ（画面の幅に対する割合）
uniform float sweep = 0.07;         // ゆっくり下りる光の帯
uniform float grain = 0.035;        // ざらつき
uniform float glass = 0.055;        // ガラスの映り込み
uniform float backlight = 0.0;      // 後ろから光る面らしさ（明るい所のにじみ・鮮やかさ・黒の浮き・縁から漏れる光）
uniform float bezel = 0.0;          // 画面の外枠の幅（画面の高さに対する割合）
uniform float glitch = 0.0;         // 映像の乱れ（合図の瞬間だけ）
uniform float clock = 0.0;

#include "res://shaders/monitor_role.gdshaderinc"

float lcd_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// 縁のくっきりした帯。a から b まで、soft の幅でぼかす
float glass_band(float d, float a, float b, float soft) {
	return smoothstep(a - soft, a + soft, d) * smoothstep(b + soft, b - soft, d);
}

// 磨いたガラスの映り込み。輪郭のくっきりした斜めの光が、つるつるした面に見せる。
// 敵が立つ中央の上は薄くし、ごくゆっくり動かして、映像とは別の手前の面だと分かるようにする
vec3 glass_light(vec2 uv, float aspect) {
	float d = uv.x + uv.y / aspect * 0.95 + 0.006 * sin(clock * 0.35);
	// 左の広い窓の光: 細い桟で 2 枚に分かれ、上ほど明るい
	float panes = glass_band(d, 0.13, 0.30, 0.0018) + 0.80 * glass_band(d, 0.312, 0.365, 0.0018);
	panes *= mix(1.0, 0.10, smoothstep(0.0, 0.80, uv.y));
	// 右の細い 2 本
	float slits = glass_band(d, 1.02, 1.10, 0.0018) + 0.7 * glass_band(d, 1.115, 1.135, 0.0015);
	slits *= mix(0.75, 0.12, smoothstep(0.0, 0.85, uv.y));
	// 上の縁からの照り返しと、ガラスの厚みで光る縁
	float top = pow(1.0 - uv.y, 7.0) * 0.40;
	vec2 e = min(uv, 1.0 - uv) * vec2(aspect, 1.0);
	float lip = (smoothstep(0.0035, 0.0, abs(e.x - 0.007)) + smoothstep(0.0035, 0.0, abs(uv.y - 0.007))) * (1.0 - uv.y * 0.7);
	return (panes + slits + top) * vec3(0.62, 0.88, 0.92) + lip * vec3(0.9, 1.25, 1.25);
}

// 画素の並び。1 マスに赤・緑・青の縦の粒と、黒いすき間。平均の明るさは変えない。
// マスの幅は画面の高さから決めた整数の画素なので、縞（モアレ）が出ない
vec3 lcd_pixels(vec2 px, float height, float amount) {
	float n = max(3.0, floor(height / 270.0 + 0.5));
	vec2 q = mod(floor(px), n);
	float w = max(1.0, floor(n / 3.0));
	vec3 lit = vec3(q.x < w ? 1.0 : 0.0, q.x >= w && q.x < w * 2.0 ? 1.0 : 0.0, q.x >= w * 2.0 && q.x < w * 3.0 ? 1.0 : 0.0);
	vec3 cell = lit * (q.y < 1.0 ? 0.0 : 1.0) * (n / w) * (n / (n - 1.0));
	return mix(vec3(1.0), cell, amount);
}

// 明るい所から、まわりの画素へ漏れる光
vec3 lcd_bleed(vec2 at, float aspect) {
	vec3 sum = vec3(0.0);
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.7854 + 0.39;
		float d = (i % 2 == 0) ? 0.007 : 0.016;
		sum += max(texture(screen, at + vec2(cos(a) / aspect, sin(a)) * d).rgb - 0.42, 0.0);
	}
	return sum / 8.0;
}

vec3 lcd_color(vec2 uv, vec2 px, vec2 view) {
	vec2 p = uv * 2.0 - 1.0;
	// 乱れ: 横の帯ごとに左右へずれる
	float band = floor(uv.y * 26.0);
	float torn = (lcd_hash(vec2(band, floor(clock * 24.0))) - 0.5) * step(0.62, lcd_hash(vec2(band + 7.0, floor(clock * 18.0))));
	float aspect = view.x / view.y;
	vec2 at = role_bend(uv, aspect) + vec2(torn * 0.045 * glitch * video, 0.0);
	// 色ずれ: 中央は合っていて、端ほど赤と青が離れる
	vec2 off = vec2(p.x * abs(p.x) * fringe + torn * 0.012 * glitch, p.y * fringe * 0.35) * video;
	vec3 c = vec3(texture(screen, at + off).r, texture(screen, at).g, texture(screen, at - off).b) * tint;
	c += lcd_bleed(at, aspect) * tint * backlight * 0.55 * video;
	if (inside_amount > 0.0) {
		c = c * (1.0 - inside_cover) + texture(inside, at).rgb;
	}
	if (composed_amount > 0.5) {
		c = vec3(texture(composed, at + off).r, texture(composed, at).g, texture(composed, at - off).b);
	}
	float low = smoothstep(0.35, 1.0, uv.y) * 0.55;
	float side = smoothstep(0.55, 1.15, length(p * vec2(0.9, 0.75))) * 0.45;
	c *= 1.0 - shade * clamp(low + side, 0.0, 0.8) * (1.0 - composed_amount);   // 演出の光は、下でも暗くしない
	c = role_apply(c, uv, aspect);
	// 走査線と画素。幅は画面の高さに合わせた整数の画素なので、縞（モアレ）が出ない
	float n = max(3.0, floor(view.y / 360.0 + 0.5));
	float row = mod(floor(px.y), n);
	c *= 1.0 - scanline * video * (row < floor(n / 3.0 + 0.01) ? 1.0 : 0.0);
	// 後ろから光る面: 色が鮮やかで、暗い所も少し光っている。縁ほど光が漏れる
	float back = backlight * video;
	float grey = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = max(mix(vec3(grey), c, 1.0 + 0.22 * back), 0.0) * (1.0 + 0.06 * back);
	vec2 near = min(uv, 1.0 - uv) * vec2(aspect, 1.0);
	float leak = exp(-near.x * 16.0) * 0.7 + exp(-uv.y * 16.0);
	c += vec3(0.002, 0.005, 0.007) * back * (1.0 + 5.0 * leak);
	c *= lcd_pixels(px, view.y, grid * video);
	// 液晶の発光で、暗い所がわずかに青緑に浮く。走査線で落ちた明るさもここで戻す
	c = c * (1.0 + scanline * 0.45 * video) + vec3(0.0025, 0.0065, 0.0075) * video;
	float beam = fract(uv.y * 0.8 - clock * 0.11);
	c *= 1.0 + sweep * video * smoothstep(0.80, 1.0, beam) * 2.0;
	c *= 1.0 + grain * video * (lcd_hash(floor(px / 2.0) + floor(clock * 20.0) * 17.0) - 0.5) * 2.0;
	c *= 1.0 - 0.30 * video * smoothstep(0.80, 1.35, length(p));
	c += glass * video * glass_light(uv, aspect);
	// 外枠: 角の丸い黒い縁と、ガラスとの段差に回り込む画面の光
	if (bezel * video > 0.0) {
		vec2 half_size = vec2(aspect, 1.0) * 0.5;
		vec2 q = abs((uv - 0.5) * vec2(aspect, 1.0)) - half_size + bezel + 0.022;
		float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.022;
		float rim = smoothstep(-0.0008, 0.0008, d);
		vec3 frame = vec3(0.004, 0.007, 0.008) + (vec3(0.03, 0.07, 0.075) + c * 0.35) * smoothstep(bezel * 0.55, 0.0, d);
		c *= 1.0 - 0.55 * video * smoothstep(-0.020, 0.0, d);          // 奥まった画面に落ちる枠の影
		c = mix(c, frame, rim * video);
		c += vec3(0.16, 0.30, 0.30) * smoothstep(0.0014, 0.0, abs(d - bezel * 0.62)) * video;   // 枠の角の細い光
	}
	c += pulse * pulse_color * (0.03 + 0.25 * smoothstep(0.6, 1.3, length(p)));
	return c;
}

shader_type spatial;
// RUSH 中の空（黄金の夕焼け）。遠景の絵を夕焼けの色へ置き換えて描き、太陽の光と光条を足す。
// 専用の背景画像が用意されたら tex を差し替え、grade を 0 にすればそのまま表示できる。見た目だけ。
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D tex : filter_linear_mipmap, repeat_disable;
uniform float amount = 0.0;        // 0 で見えない（通常の青空）
uniform float grade = 1.0;         // 色の置き換えの量（専用画像のときは 0）
uniform float tiles = 3.0;         // 板に絵を何枚ぶん並べるか（鏡写しでつなぐ）
uniform vec2 sun = vec2(0.5, 0.40);
uniform float celestial = 0.0;     // 巨大な天体と空の割れ目（STAGE 4）
uniform float platinum = 0.0;      // 白金の光（STAGE 4〜）
uniform float time_scale = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	// 中央の 1 枚ぶんを 0〜1 とする座標（外側は鏡写し）
	vec2 q = UV * tiles - (tiles - 1.0) * 0.5;
	vec2 m = abs(mod(q + 1.0, 2.0) - 1.0);
	vec3 src = texture(tex, m).rgb;
	float lum = dot(src, vec3(0.299, 0.587, 0.114));
	// 青空は上を紫、太陽の高さへ向けて茜から黄金に。雲は影を紫、明るい面を黄金に。遺跡や島は暖色を掛けるだけで形を残す。
	float blue = smoothstep(0.02, 0.16, src.b - src.r);
	float white = smoothstep(0.62, 0.92, min(src.r, min(src.g, src.b)));
	vec3 land = src * vec3(1.02, 0.70, 0.66);
	float h = clamp(q.y / 0.55, 0.0, 1.0);
	vec3 sky_col = mix(vec3(0.33, 0.20, 0.55), vec3(0.78, 0.36, 0.48), smoothstep(0.0, 0.6, h));
	sky_col = mix(sky_col, vec3(1.0, 0.66, 0.34), smoothstep(0.55, 1.0, h));
	vec3 cloud = mix(vec3(0.50, 0.30, 0.56), vec3(1.0, 0.80, 0.56), smoothstep(0.80, 0.99, lum));
	vec3 g = mix(land, sky_col, blue * (1.0 - white));
	g = mix(g, cloud, white);
	vec3 col = mix(src, g, grade);
	// 太陽の光と光条
	vec2 d = q - sun;
	d.x *= 1.78;
	float r = length(d);
	float ang = atan(d.y, d.x);
	float rays = 0.5 + 0.5 * noise(vec2(ang * 9.0, TIME * 0.12 * time_scale));
	rays *= 0.5 + 0.5 * noise(vec2(ang * 23.0 + 4.0, TIME * 0.2 * time_scale));
	vec3 sun_col = mix(vec3(1.0, 0.82, 0.45), vec3(1.0, 0.98, 0.92), platinum);
	col += sun_col * (smoothstep(0.60, 0.0, r) * 0.16 + smoothstep(0.12, 0.0, r) * 0.45);
	col += sun_col * rays * smoothstep(0.9, 0.05, r) * 0.12;
	if (celestial > 0.01) {
		// 空の割れ目（太陽から上へ走る明るい線）と、その向こうの巨大な天体
		vec2 c = q - vec2(0.5, 0.16);
		c.x *= 1.78;
		float cr = length(c);
		float disc = smoothstep(0.50, 0.485, cr);
		float shade = 0.55 + 0.45 * noise(c * 6.0 + 3.0);
		float crescent = smoothstep(0.50, 0.30, length(c - vec2(0.10, 0.08)));
		vec3 body = mix(vec3(0.55, 0.42, 0.62), vec3(1.0, 0.93, 0.80), crescent) * shade;
		col = mix(col, body, disc * 0.82 * celestial);
		col += vec3(1.0, 0.92, 0.75) * smoothstep(0.03, 0.0, abs(cr - 0.52)) * 0.8 * celestial;
		col += vec3(1.0, 0.92, 0.75) * smoothstep(0.012, 0.0, abs(cr - 0.60)) * 0.5 * celestial;
		float crack_x = (q.x - 0.5) * 1.78 + 0.05 * sin(q.y * 31.0) + 0.03 * sin(q.y * 77.0 + 2.0);
		float crack = smoothstep(0.012, 0.0, abs(crack_x)) * step(q.y, sun.y) * step(-0.4, q.y);
		float crack_glow = smoothstep(0.10, 0.0, abs(crack_x)) * step(q.y, sun.y) * 0.25;
		col += vec3(1.0, 0.97, 0.9) * (crack + crack_glow) * celestial;
	}
	ALBEDO = pow(max(col, vec3(0.0)), vec3(2.2));
	ALPHA = amount;
}

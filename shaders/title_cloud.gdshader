shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_draw_never;
// タイトルの雲海の 1 枚。遠景の絵の下側（手描きの雲）を切り出し、上の縁を雲の形で溶かして、ゆっくり横へ流す。見た目だけ。

uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 region = vec4(0.0, 0.70, 1.0, 0.30);   // 使う範囲（x, y, 幅, 高さ）
uniform float tiles = 1.0;
uniform float drift = 0.004;
uniform float offset = 0.0;
uniform vec3 dark = vec3(0.020, 0.105, 0.145);
uniform vec3 light = vec3(0.330, 0.560, 0.560);
uniform vec3 warm = vec3(0.0);                      // 塔の灯りの照り返し
uniform float warm_x = 0.66;
uniform float opacity = 1.0;

void fragment() {
	// 鏡写しでつなぐ（継ぎ目が出ない）
	float x = UV.x * tiles + offset + TIME * drift;
	x = abs(fract(x * 0.5) * 2.0 - 1.0);
	vec2 uv = region.xy + vec2(x, UV.y) * region.zw;
	vec3 src = pow(texture(picture, uv).rgb, vec3(1.0 / 2.2));
	float l = dot(src, vec3(0.45, 0.40, 0.15));
	float puff = smoothstep(0.56, 0.98, l);
	vec3 col = mix(dark, light, pow(puff, 1.5));
	col += vec3(0.16, 0.18, 0.13) * smoothstep(0.86, 1.0, l);
	float near = exp(-pow((UV.x - warm_x) * 5.0, 2.0));
	col += warm * near * puff * smoothstep(0.9, 0.1, UV.y);
	// 上へ行くほど、明るい雲だけが残る
	float a = smoothstep(0.0, 0.42, UV.y + (puff - 0.62) * 0.42);
	a *= smoothstep(0.0, 0.10, UV.y);
	ALBEDO = pow(max(col, vec3(0.0)), vec3(2.2));
	ALPHA = clamp(a, 0.0, 1.0) * opacity;
}

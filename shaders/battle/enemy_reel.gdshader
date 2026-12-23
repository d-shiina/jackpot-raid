shader_type spatial;
// 敵の体に付いたリール 1 本。UV.x は幅、UV.y は絵柄の数（中央の絵柄が -0.5〜0.5）。
// 止まっているときは中央に face、上下に帯の絵柄。回っている間は 4 つの絵柄が流れる。
render_mode cull_back;

uniform sampler2D sym0 : source_color, filter_linear_mipmap;
uniform sampler2D sym1 : source_color, filter_linear_mipmap;
uniform sampler2D sym2 : source_color, filter_linear_mipmap;
uniform sampler2D sym3 : source_color, filter_linear_mipmap;
uniform sampler2D face : source_color, filter_linear_mipmap;
uniform float scroll = 0.0;
uniform float rolling = 0.0;
uniform float glow = 0.3;

void fragment() {
	float v = UV.y - scroll + 0.5;
	float cell = floor(v);
	vec2 uv = vec2((UV.x - 0.5) / 0.92 + 0.5, (fract(v) - 0.5) / 0.86 + 0.5);
	vec2 dx = dFdx(vec2(UV.x, UV.y));
	vec2 dy = dFdy(vec2(UV.x, UV.y));
	int k = int(mod(cell, 4.0));
	vec4 a;
	if (k == 0) {
		a = rolling > 0.5 ? textureGrad(sym0, uv, dx, dy) : textureGrad(face, uv, dx, dy);
	} else if (k == 1) {
		a = textureGrad(sym1, uv, dx, dy);
	} else if (k == 2) {
		a = textureGrad(sym2, uv, dx, dy);
	} else {
		a = textureGrad(sym3, uv, dx, dy);
	}
	a.a *= step(abs(uv.x - 0.5), 0.5) * step(abs(uv.y - 0.5), 0.5);
	vec3 paper = vec3(0.78, 0.68, 0.50);
	paper *= 1.0 - 0.45 * smoothstep(0.44, 0.5, abs(fract(v) - 0.5));   // 絵柄の境目
	vec3 c = mix(paper, a.rgb, a.a);
	c *= 1.0 - 0.45 * pow(abs(UV.x - 0.5) * 2.0, 6.0);
	ALBEDO = c;
	ROUGHNESS = 0.6;
	EMISSION = c * glow;
}

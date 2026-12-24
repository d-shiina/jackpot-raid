shader_type canvas_item;
// 「ALL PERFECT」の文字: 磨いた黄金の面、水平の映り込み、青緑の縁、走る光。見た目だけ。
render_mode unshaded;

uniform bool linear_canvas = false;
uniform float height = 150.0;    // 文字の行の高さ（画素）
uniform float glint = -1.0;      // 走る光の位置（行の先頭からの画素）
uniform float heat = 0.0;        // 着地の直後の白さ
uniform float offset_x = 0.0;    // 行の先頭からこの文字までの距離

varying vec2 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	float a = texture(TEXTURE, UV).a * COLOR.a;
	vec3 col = COLOR.rgb;
	// 縁（暗い色で渡される）と面を色で見分ける
	if (COLOR.r > 0.9) {
		float y = clamp((at.y / height - 0.22) / 0.58, 0.0, 1.0);
		vec3 top = mix(vec3(1.0, 0.98, 0.84), vec3(1.0, 0.80, 0.34), smoothstep(0.0, 0.46, y));
		vec3 low = mix(vec3(0.62, 0.34, 0.08), vec3(1.0, 0.86, 0.46), smoothstep(0.50, 1.0, y));
		col = mix(top, low, smoothstep(0.47, 0.51, y));
		float g = exp(-pow((at.x + offset_x + at.y * 0.45 - glint) / 26.0, 2.0));
		col += vec3(0.75, 1.0, 0.95) * g * 0.9;
		col += vec3(1.0, 0.95, 0.8) * heat;
	} else {
		col += vec3(0.10, 0.55, 0.50) * heat;
	}
	COLOR = vec4(linear_canvas ? pow(max(col, vec3(0.0)), vec3(2.2)) : col, a);
}

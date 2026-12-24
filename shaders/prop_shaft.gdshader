shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
// 差し込む日差しの筋。上が明るく、下へ消える。ゆっくり明滅する。

uniform sampler2D band : filter_linear;
uniform vec4 color : source_color = vec4(1.0, 0.9, 0.6, 0.3);
uniform float fade = 0.7;   // 下の端から、どこまでで明るくなりきるか（小さいほど床の近くまで光る）

void fragment() {
	float v = 1.0 - UV.y;
	ALBEDO = color.rgb;
	ALPHA = color.a * texture(band, vec2(UV.x, 0.5)).a * smoothstep(0.0, fade, v) * smoothstep(1.0, 0.85, v) * (0.85 + 0.15 * sin(TIME * 0.5 + NODE_POSITION_WORLD.x));
}

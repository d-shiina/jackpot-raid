shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// 筐体の画面の背景いっぱいに映す、3D の戦場。画面の座標でそのまま貼るので、祭壇やリールの隙間にも続きが見える。
// 不透明の描画として、いちばん先に置く（半透明の演出はすべてこの上に重なる）。
// tint と dim は演出（予告・溜め・RUSH）が世界を暗くするときに使う。

#include "res://shaders/battle_lcd.gdshaderinc"

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.000001, 1.0);   // いちばん奥
}

void fragment() {
	ALBEDO = lcd_color(SCREEN_UV, FRAGCOORD.xy, VIEWPORT_SIZE);
}

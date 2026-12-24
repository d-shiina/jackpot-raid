shader_type canvas_item;
// Control の描画（帯・粒・フラッシュ）を、リールと枠の上だけ抜く。

#include "res://shaders/reel_cutout.gdshaderinc"

void fragment() {
	COLOR.a *= outside_reels(SCREEN_UV);
}

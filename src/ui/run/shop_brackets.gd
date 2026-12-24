class_name ShopBrackets
extends Control
## 選択中の商品を囲む黄金の四隅の枠。

var rect := Rect2()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _draw() -> void:
	if rect.size.x <= 0.0:
		return
	var len := minf(rect.size.x, rect.size.y) * 0.24
	var gold := Color(1.0, 0.82, 0.32)
	for corner: Array in [[rect.position, Vector2(1, 1)], [Vector2(rect.end.x, rect.position.y), Vector2(-1, 1)],
			[rect.end, Vector2(-1, -1)], [Vector2(rect.position.x, rect.end.y), Vector2(1, -1)]]:
		var p: Vector2 = corner[0]
		var d: Vector2 = corner[1]
		for pass_def: Array in [[Color(0.10, 0.07, 0.02, 0.9), 9.0], [gold, 5.0]]:
			draw_line(p, p + Vector2(len * d.x, 0), pass_def[0], pass_def[1])
			draw_line(p, p + Vector2(0, len * d.y), pass_def[0], pass_def[1])
		draw_circle(p, 5.0, Color(1.0, 0.95, 0.7))

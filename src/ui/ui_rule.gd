class_name UiRule
extends Control
## 見出しの下の罫線。真鍮の二重線と、中央・両端のターコイズの菱形。


func _draw() -> void:
	var y := size.y * 0.5
	draw_line(Vector2(0, y - 2), Vector2(size.x, y - 2), Color(UiSkin.GOLD, 0.9), 2.0)
	draw_line(Vector2(0, y + 3), Vector2(size.x, y + 3), Color(UiSkin.GOLD, 0.35), 1.0)
	for x: float in [0.0, size.x * 0.5, size.x]:
		_diamond(Vector2(x, y), 7.0, Color(0.09, 0.07, 0.04))
		_diamond(Vector2(x, y), 5.0, UiSkin.TURQUOISE)


func _diamond(c: Vector2, r: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), col)

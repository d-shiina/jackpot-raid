class_name UiRule
extends Control
## 見出しの下の罫線。両端へ消える細い金の線と、中央の小さな菱形。


func _draw() -> void:
	var y := size.y * 0.5
	var steps := 32
	for i in steps:
		var t := absf(float(i) + 0.5 - steps * 0.5) / (steps * 0.5)
		draw_line(Vector2(size.x * float(i) / steps, y), Vector2(size.x * float(i + 1) / steps, y), Color(GameTheme.GOLD, (1.0 - t * t) * 0.85), 1.5, true)
	_diamond(Vector2(size.x * 0.5, y), 5.0, GameTheme.HILITE)


func _diamond(c: Vector2, r: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), col)

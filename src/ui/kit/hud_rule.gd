class_name HudRule
extends Control
## タイトルの下の細い金の線（左から右へ消えていく）と小さな菱形。


func _draw() -> void:
	var y := size.y * 0.5
	var steps := 24
	for i in steps:
		var a := 1.0 - float(i) / float(steps)
		draw_line(Vector2(size.x * float(i) / steps, y), Vector2(size.x * float(i + 1) / steps, y), Color(GameTheme.GOLD, a * 0.9), 1.5, true)
	var c := Vector2(5, y)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -5), c + Vector2(5, 0), c + Vector2(0, 5), c + Vector2(-5, 0)]), GameTheme.HILITE)

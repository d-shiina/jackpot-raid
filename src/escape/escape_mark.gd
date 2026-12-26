class_name EscapeMark
extends Control
## 印を 1 つだけ描いた札（水晶の台に貼る）。

var kind := 0


func _draw() -> void:
	draw_circle(size * 0.5, size.x * 0.48, Color("e6d3a8"))
	draw_arc(size * 0.5, size.x * 0.46, 0, TAU, 48, EscapeMural.INK, size.x * 0.03, true)
	EscapeMural.mark(self, kind, size * 0.5, size.x * 0.3)

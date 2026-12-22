class_name UiCoin
extends Control
## 金貨 1 枚（購入の演出で飛ぶ）。


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	draw_circle(Vector2.ZERO, 13.0, Color(0.30, 0.18, 0.04))
	draw_circle(Vector2.ZERO, 11.0, Color(1.0, 0.80, 0.25))
	draw_circle(Vector2(-2, -2), 6.0, Color(1.0, 0.93, 0.6))

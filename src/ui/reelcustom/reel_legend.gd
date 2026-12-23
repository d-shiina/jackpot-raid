class_name ReelLegend
extends Control
## 挿入スロットの印の凡例。

const ITEMS := [[&"new", "新しい共鳴・シナジー"], [&"boost", "効果が強まる"], [&"plain", "通常"], [&"lost", "共鳴・シナジー消失"], [&"blocked", "選べない"]]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var font := GameTheme.sans(true)
	var total := 0.0
	for it: Array in ITEMS:
		total += 60.0 + font.get_string_size(it[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	var x := (size.x - total) * 0.5 + 14.0
	for it: Array in ITEMS:
		ReelStripView.badge(self, Vector2(x, size.y * 0.5), 9.0, it[0])
		draw_string(font, Vector2(x + 20.0, size.y * 0.5 + 6.5), it[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, ReelStripView.STATUS_COLOR[it[0]])
		x += 60.0 + font.get_string_size(it[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x

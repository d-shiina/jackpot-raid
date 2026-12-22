class_name IconMedal
extends Control
## アイコンを載せる円い台座（細い金の二重の輪、内側は暗いグラデーション、刻みの目盛り）。

var icon_name := ""
var dim := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon_name == "":
		return
	var t := TextureRect.new()
	t.texture = GameTheme.icon(icon_name)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.modulate = Color(GameTheme.SUB, 0.6) if dim else GameTheme.HILITE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.anchor_left = 0.24
	t.anchor_top = 0.24
	t.anchor_right = 0.76
	t.anchor_bottom = 0.76
	add_child(t)


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 2.0
	var gold := Color(GameTheme.SUB, 0.5) if dim else GameTheme.GOLD
	draw_circle(c, r, Color(GameTheme.BG, 0.92))
	draw_circle(c, r * 0.84, Color(GameTheme.PANEL.lightened(0.06), 0.95))
	draw_arc(c, r, 0.0, TAU, 64, gold, 1.6, true)
	draw_arc(c, r * 0.84, 0.0, TAU, 64, Color(gold, 0.45), 1.0, true)
	# 精密機械の目盛り
	for i in 24:
		var a := TAU * float(i) / 24.0
		var d := Vector2.from_angle(a)
		draw_line(c + d * r * 0.88, c + d * r * (0.97 if i % 6 == 0 else 0.93), Color(gold, 0.8 if i % 6 == 0 else 0.4), 1.2, true)

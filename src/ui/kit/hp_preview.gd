class_name HpPreview
extends Control
## HP バーのプレビュー: いまの量と、回復で増える分（脈打つ緑）を重ねて見せる。

var hp := 0
var max_hp := 1
var gain := 0
var _t := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(420, 22)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_values(p_hp: int, p_max: int, p_gain: int) -> void:
	hp = p_hp
	max_hp = maxi(p_max, 1)
	gain = p_gain
	queue_redraw()


func _process(delta: float) -> void:
	if gain > 0 and is_visible_in_tree():
		_t += delta
		queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(GameTheme.BG, 0.9)
	back.border_color = Color(GameTheme.GOLD, 0.7)
	back.set_border_width_all(1)
	back.set_corner_radius_all(int(size.y * 0.5))
	draw_style_box(back, r)
	var inner := r.grow(-3.0)
	var a := float(hp) / float(max_hp)
	var b := float(mini(hp + gain, max_hp)) / float(max_hp)
	var fill := StyleBoxFlat.new()
	fill.set_corner_radius_all(int(inner.size.y * 0.5))
	if b > a:
		fill.bg_color = Color(GameTheme.GOOD, 0.55 + 0.35 * (0.5 + 0.5 * sin(_t * 4.0)))
		draw_style_box(fill, Rect2(inner.position, Vector2(inner.size.x * b, inner.size.y)))
	fill.bg_color = Color("E0605A")
	draw_style_box(fill, Rect2(inner.position, Vector2(maxf(inner.size.x * a, inner.size.y), inner.size.y)))

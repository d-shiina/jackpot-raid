class_name MarkChip
extends Control
## 試し打ちのマーキングの札。

signal pressed

var texture: Texture2D
var is_on: Callable = func() -> bool: return false


static func make(symbol: StringName, tex: Texture2D) -> MarkChip:
	var c := MarkChip.new()
	c.name = String(symbol)
	c.texture = tex
	c.custom_minimum_size = Vector2(60, 60)
	c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return c


func _draw() -> void:
	var on: bool = is_on.call()
	draw_rect(Rect2(Vector2.ZERO, size), Color("E9E2CF"))
	draw_texture_rect(texture, Rect2(4, 4, size.x - 8, size.y - 8), false)
	draw_rect(Rect2(Vector2.ZERO, size), ReelStripView.STATUS_COLOR[&"new"] if on else Color(GameTheme.GOLD, 0.5), false, 5.0 if on else 1.5)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		pressed.emit()

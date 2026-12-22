class_name SymbolTile
extends Control
## 絵柄の札。リールへドラッグして置ける。押すと pressed（自由編集の絵柄選び）。

signal pressed

var symbol: StringName
var texture: Texture2D
var _over := false


static func make(p_symbol: StringName, p_texture: Texture2D, side: float) -> SymbolTile:
	var t := SymbolTile.new()
	t.symbol = p_symbol
	t.texture = p_texture
	t.custom_minimum_size = Vector2(side, side)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.mouse_default_cursor_shape = Control.CURSOR_DRAG
	return t


func _ready() -> void:
	mouse_entered.connect(func() -> void:
		_over = true
		queue_redraw())
	mouse_exited.connect(func() -> void:
		_over = false
		queue_redraw())


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color("E9E2CF"))
	draw_rect(r, GameTheme.HILITE if _over else GameTheme.GOLD, false, 2.0)
	draw_texture_rect(texture, r.grow(-size.x * 0.06), false)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		pressed.emit()


func _get_drag_data(_at: Vector2) -> Variant:
	pressed.emit()
	var box := Control.new()
	var img := SymbolThumb.rect(texture, 96.0)
	img.texture = texture
	img.modulate.a = 0.85
	img.position = Vector2(-48, -48)
	img.size = Vector2(96, 96)
	box.add_child(img)
	set_drag_preview(box)
	return {"reel_symbol": symbol}

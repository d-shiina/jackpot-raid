class_name CodexCard
extends Control
## 図鑑の札 1 枚。

signal pressed

const SIZE := Vector2(500, 206)

var row: Dictionary
var icons: Array[Texture2D] = []
var missing: Array[Texture2D] = []
var is_goal := false
var usable := false
var _over := false
var _cursor := false


static func make(p_row: Dictionary, catalog: ReelCatalog, goal: bool, p_usable: bool) -> CodexCard:
	var c := CodexCard.new()
	c.row = p_row
	c.is_goal = goal
	c.usable = p_usable
	for s in (p_row.data as SynergyData).pattern:
		c.icons.append(SymbolThumb.of(catalog.get_symbol(s).texture))
	for s: StringName in p_row.missing:
		c.missing.append(SymbolThumb.of(catalog.get_symbol(s).texture))
	c.custom_minimum_size = SIZE
	c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return c


func _ready() -> void:
	mouse_entered.connect(func() -> void:
		_over = true
		queue_redraw())
	mouse_exited.connect(func() -> void:
		_over = false
		queue_redraw())


func set_cursor(on: bool) -> void:
	_cursor = on
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		pressed.emit()


func _draw() -> void:
	var s: SynergyData = row.data
	var r := Rect2(Vector2.ZERO, size)
	var near: bool = missing.size() == 1
	var active: bool = row.stacks > 0
	draw_rect(r, Color(GameTheme.PANEL.lightened(0.08 if _over else (0.03 if active or near else 0.0)), 0.98))
	var edge := GameTheme.MANA if is_goal else (ReelStripView.STATUS_COLOR[&"new"] if near else (GameTheme.GOOD if active else Color(GameTheme.GOLD, 0.4)))
	draw_rect(r.grow(-1), edge, false, 3.0 if is_goal or _cursor else 1.5)
	draw_rect(Rect2(0, 0, 6, size.y), s.color)
	var bold := GameTheme.sans(true)
	draw_string(GameTheme.serif(), Vector2(24, 40), s.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, GameTheme.HILITE)
	var tag := "あと1枚" if near else ("" if missing.is_empty() else "あと%d枚" % missing.size())
	if usable:
		tag = "いまの絵柄で成立"
	if is_goal:
		tag = "目標　" + tag
	draw_string(bold, Vector2(0, 38), tag, HORIZONTAL_ALIGNMENT_RIGHT, size.x - 20, 20, GameTheme.MANA if is_goal else (ReelStripView.STATUS_COLOR[&"new"] if near else GameTheme.SUB))
	var x := 24.0
	for i in icons.size():
		draw_rect(Rect2(x, 56, 58, 58), Color("E9E2CF"))
		draw_texture_rect(icons[i], Rect2(x + 2, 58, 54, 54), false)
		x += 58.0
		if i < icons.size() - 1:
			draw_line(Vector2(x, 85), Vector2(x + 14, 85), s.color, 3.0, true)
			x += 14.0
	# 足りない絵柄
	if not missing.is_empty():
		draw_string(bold, Vector2(x + 24, 78), "足りない絵柄", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, GameTheme.SUB)
		var mx := x + 24.0
		for t in missing:
			draw_rect(Rect2(mx, 84, 32, 32), Color("E9E2CF"))
			draw_texture_rect(t, Rect2(mx + 1, 85, 30, 30), false)
			mx += 36.0
		draw_string(bold, Vector2(mx + 6, 107), PlacementAdvisor.REEL_NAMES[row.reel], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, GameTheme.MANA if usable else GameTheme.TEXT)
	draw_multiline_string(GameTheme.sans(), Vector2(24, 144), s.effect_text(maxi(row.stacks, 1)), HORIZONTAL_ALIGNMENT_LEFT, size.x - 40, 18, 2, GameTheme.TEXT)
	draw_string(bold, Vector2(24, 192), "発動数　%d / 最大 %d" % [row.stacks, s.max_stacks], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, GameTheme.GOOD if active else GameTheme.SUB)

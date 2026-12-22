class_name SynergyRow
extends Control
## シナジー 1 つの行（左の「関連シナジー」）。必要な並び・名前・いまの状態。押すと目標にする。

signal pressed

const H := 46.0

var row: Dictionary
var icons: Array[Texture2D] = []
var is_goal := false
var _over := false


static func make(p_row: Dictionary, catalog: ReelCatalog, p_goal: bool, on_press: Callable) -> SynergyRow:
	var r := SynergyRow.new()
	r.row = p_row
	r.is_goal = p_goal
	for s in (p_row.data as SynergyData).pattern:
		r.icons.append(SymbolThumb.of(catalog.get_symbol(s).texture))
	r.custom_minimum_size = Vector2(0, H)
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	r.pressed.connect(on_press)
	return r


## 状態の文と色。図鑑でも使う。
static func status_of(row: Dictionary) -> Array:
	var n: int = (row.missing as Array).size()
	var s: SynergyData = row.data
	if row.stacks >= s.max_stacks:
		return ["最大 ×%d" % row.stacks, GameTheme.GOOD]
	if row.stacks > 0:
		return ["発動中 ×%d" % row.stacks, GameTheme.GOOD] if n != 1 else ["×%d・あと1枚" % row.stacks, ReelStripView.STATUS_COLOR[&"new"]]
	return ["あと%d枚" % n, ReelStripView.STATUS_COLOR[&"new"] if n == 1 else GameTheme.SUB]


func _ready() -> void:
	mouse_entered.connect(func() -> void:
		_over = true
		queue_redraw())
	mouse_exited.connect(func() -> void:
		_over = false
		queue_redraw())


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		pressed.emit()


func _draw() -> void:
	var s: SynergyData = row.data
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(GameTheme.PANEL.lightened(0.08 if _over else 0.0), 0.92))
	draw_rect(Rect2(0, 0, 4, size.y), s.color)
	if is_goal:
		draw_rect(r.grow(-1), GameTheme.MANA, false, 2.0)
	var x := 12.0
	for t in icons:
		draw_rect(Rect2(x, 6, 34, 34), Color("E9E2CF"))
		draw_texture_rect(t, Rect2(x + 1, 7, 32, 32), false)
		x += 37.0
	draw_string(GameTheme.sans(true), Vector2(x + 8, 30), s.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, GameTheme.TEXT)
	var st := status_of(row)
	draw_string(GameTheme.sans(true), Vector2(0, 30), st[0], HORIZONTAL_ALIGNMENT_RIGHT, size.x - 12, 18, st[1])

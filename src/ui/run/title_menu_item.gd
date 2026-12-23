class_name TitleMenuItem
extends Button
## タイトルのメニューの 1 行。枠も板も持たず、選んでいる行だけ金の菱形と、右へ消える光の帯が付く。
## value があれば右に「◀ 値 ▶」を出し、矢印を押すと stepped で知らせる。

signal stepped(by: int)

const FONT_SIZE := 32
const INDENT := 34.0
const VALUE_X := 170.0
const VALUE_WIDTH := 200.0

var note := ""
var value := "":
	set(v):
		value = v
		queue_redraw()
var selected := false:
	set(v):
		if v == selected:
			return
		selected = v
		if _tween:
			_tween.kill()
		_tween = create_tween()
		_tween.tween_method(_set_mix, _mix, 1.0 if v else 0.0, GameTheme.HOVER_TIME)

var _mix := 0.0
var _tween: Tween


func _ready() -> void:
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state: String in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	# 文字は _draw で描く（選んだときに横へ滑らせるため）。text は読み上げとテスト用に持つ
	for key: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		add_theme_color_override(key, Color.TRANSPARENT)
	add_theme_font_size_override("font_size", FONT_SIZE)


func _set_mix(v: float) -> void:
	_mix = v
	queue_redraw()


func _draw() -> void:
	var cy := size.y * 0.5
	if _mix > 0.0:
		var glow := Color(GameTheme.GOLD, 0.30 * _mix)
		var clear := Color(GameTheme.GOLD, 0.0)
		for part: Array in [[-30.0, 14.0, clear, glow], [14.0, size.x, glow, clear]]:
			draw_polygon(PackedVector2Array([Vector2(part[0], 3), Vector2(part[1], 3), Vector2(part[1], size.y - 3), Vector2(part[0], size.y - 3)]),
					PackedColorArray([part[2], part[3], part[3], part[2]]))
		for y: float in [3.0, size.y - 3.0]:
			draw_polyline_colors(PackedVector2Array([Vector2(-30, y), Vector2(14, y), Vector2(size.x * 0.85, y)]),
					PackedColorArray([Color(GameTheme.HILITE, 0.0), Color(GameTheme.HILITE, 0.75 * _mix), Color(GameTheme.HILITE, 0.0)]), 1.5, true)
		_diamond(Vector2(14, cy), 8.0 * _mix, GameTheme.HILITE)
		_diamond(Vector2(14, cy), 3.5 * _mix, GameTheme.MANA)
	var ink := GameTheme.TEXT.lerp(GameTheme.HILITE, _mix)
	_write(text, INDENT + 6.0 * _mix, ink)
	if value != "":
		var font := GameTheme.serif()
		var w := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE - 4).x
		_write(value, VALUE_X + (VALUE_WIDTH - w) * 0.5, ink, FONT_SIZE - 4)
		var arrow := Color(GameTheme.GOLD, 0.55 + 0.45 * _mix)
		for s: float in [-1.0, 1.0]:
			var x := VALUE_X + VALUE_WIDTH * (0.5 + 0.5 * s)
			draw_colored_polygon(PackedVector2Array([Vector2(x + 8 * s, cy), Vector2(x - 5 * s, cy - 9), Vector2(x - 5 * s, cy + 9)]), arrow)


func _write(s: String, x: float, color: Color, font_size: int = FONT_SIZE) -> void:
	var font := GameTheme.serif()
	var y := (size.y + font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	draw_string_outline(font, Vector2(x, y + 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 8, Color(0.01, 0.05, 0.07, 0.70))
	draw_string(font, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _diamond(at: Vector2, r: float, color: Color) -> void:
	if r > 0.5:
		draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)]), color)


## 値の矢印の上なら、その向きへ変える。ほかの場所は普通に押したことになる。
func _gui_input(event: InputEvent) -> void:
	if value == "" or not (event is InputEventMouseButton) or not event.pressed or (event as InputEventMouseButton).button_index != MOUSE_BUTTON_LEFT:
		return
	if absf((event as InputEventMouseButton).position.x - VALUE_X) < 26.0:
		accept_event()
		stepped.emit(-1)

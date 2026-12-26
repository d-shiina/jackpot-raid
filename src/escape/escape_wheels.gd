class_name EscapeWheels
extends Control
## 横に並んだ文字盤（スロット機の絵柄・宝箱の数字・扉の名前で共通）。
## 左右で選び、上下で回す。マウスは上下の矢印か、面の上でホイール。答えは知らない。

signal changed

const CELL := Vector2(168, 268)

## 面 1 枚。絵柄（symbol）か文字（text）を描く。3D のスロット機の窓にも使う。
class Face:
	extends Control
	static var _set: SymbolSet
	static var _atlas: SymbolAtlas
	var symbol: StringName = &""
	var text := ""

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		if _set == null:
			_set = load("res://data/symbol_set.tres")
			_atlas = SymbolAtlas.build(_set)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("e9dcb6"))
		for i in 6:   # 丸みの陰
			var h := size.y * 0.05 * (6 - i)
			draw_rect(Rect2(0, 0, size.x, h), Color(0.2, 0.12, 0.04, 0.07))
			draw_rect(Rect2(0, size.y - h, size.x, h), Color(0.2, 0.12, 0.04, 0.07))
		if symbol != &"":
			var s := minf(size.x, size.y) * 0.92
			StockPanel.draw_cell(self, _atlas, _set, symbol, Rect2((size - Vector2(s, s)) * 0.5, Vector2(s, s)))
		elif text != "":
			var f := GameTheme.serif()
			var px := int(minf(size.x, size.y) * 0.66)
			var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, px)
			draw_string(f, Vector2((size.x - w.x) * 0.5, size.y * 0.5 + f.get_ascent(px) * 0.5 - f.get_descent(px) * 0.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, GameTheme.INK)

var values: Array[int] = []
var selected := 0
var labels: Array[String] = []
var symbols: Array[StringName] = []
var texts: Array[String] = []

var _faces: Array[Face] = []
var _hover := Vector2i(-1, 0)   # 何本目の、上（-1）か下（1）か


static func make(start: Array[int], p_labels: Array[String], p_symbols: Array[StringName], p_texts: Array[String]) -> EscapeWheels:
	var w := EscapeWheels.new()
	w.values = start.duplicate()
	w.labels = p_labels
	w.symbols = p_symbols
	w.texts = p_texts
	w.custom_minimum_size = Vector2(CELL.x * start.size(), CELL.y)
	w.mouse_filter = Control.MOUSE_FILTER_STOP
	return w


func _ready() -> void:
	for i in values.size():
		var f := Face.new()
		f.position = Vector2(CELL.x * i + 24, 88)
		f.size = Vector2(120, 120)
		_faces.append(f)
		add_child(f)
	mouse_exited.connect(func() -> void:
		_hover = Vector2i(-1, 0)
		queue_redraw())
	_show()


func select(i: int) -> void:
	selected = posmod(i, values.size())
	AudioManager.play(&"mark_select")
	queue_redraw()


func turn(i: int, by: int) -> void:
	selected = i
	var n := symbols.size() if not symbols.is_empty() else texts.size()
	values[i] = posmod(values[i] + by, n)
	AudioManager.play(&"reel_set")
	_show()
	changed.emit()


## 答えが違ったとき、小さく横に揺らす。
func shake() -> void:
	var x := position.x
	var tw := create_tween()
	for k: float in [14.0, -12.0, 8.0, -5.0, 0.0]:
		tw.tween_property(self, "position:x", x + k, 0.05)


func _show() -> void:
	for i in _faces.size():
		if symbols.is_empty():
			_faces[i].text = texts[values[i]]
		else:
			_faces[i].symbol = symbols[values[i]]
		_faces[i].queue_redraw()
	queue_redraw()


func arrow_rect(i: int, dir: int) -> Rect2:
	return Rect2(CELL.x * i + 24, 40 if dir < 0 else 212, 120, 44)


func _draw() -> void:
	for i in values.size():
		if i < labels.size():
			var f := GameTheme.serif()
			var w := f.get_string_size(labels[i], HORIZONTAL_ALIGNMENT_CENTER, -1, 28).x
			draw_string(f, Vector2(CELL.x * (i + 0.5) - w * 0.5, 28), labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 28, GameTheme.HILITE)
		var on := i == selected
		draw_rect(Rect2(CELL.x * i + 24, 88, 120, 120).grow(5), GameTheme.HILITE if on else GameTheme.GOLD.darkened(0.35), false, 5.0 if on else 3.0)
		for dir: int in [-1, 1]:
			var c := arrow_rect(i, dir).get_center()
			var hot := _hover == Vector2i(i, dir)
			var col := GameTheme.HILITE if hot else (GameTheme.GOLD if on else GameTheme.GOLD.darkened(0.3))
			var k := 17.0 if hot else 14.0
			draw_colored_polygon(PackedVector2Array([c + Vector2(-k * 1.3, -dir * k * 0.6), c + Vector2(k * 1.3, -dir * k * 0.6), c + Vector2(0, dir * k * 0.8)]), col)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var was := _hover
		_hover = _at(event.position)
		if was != _hover:
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		var i := clampi(int(event.position.x / CELL.x), 0, values.size() - 1)
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				var hit := _at(event.position)
				if hit.y != 0:
					turn(hit.x, hit.y)
				else:
					select(i)
			MOUSE_BUTTON_WHEEL_UP: turn(i, -1)
			MOUSE_BUTTON_WHEEL_DOWN: turn(i, 1)
			_: return
		accept_event()


func _at(p: Vector2) -> Vector2i:
	for i in values.size():
		for dir: int in [-1, 1]:
			if arrow_rect(i, dir).has_point(p):
				return Vector2i(i, dir)
	return Vector2i(-1, 0)

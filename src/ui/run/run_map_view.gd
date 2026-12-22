class_name RunMapView
extends Control
## ランのマップ。RunState.map_nodes() をそのまま描く（左から右へ進む。row = 進み具合、col = 同じ段の中の並び）。
## 選べるマス（reachable）は光って脈打ち、クリックで picked を出す。選んだ結果はここでは決めない。

signal picked(id: int)

const TYPES := {
	&"battle": ["戦", "戦闘", Color(0.62, 0.30, 0.20)],
	&"elite": ["強", "強敵", Color(0.48, 0.26, 0.56)],
	&"boss": ["主", "ボス", Color(0.74, 0.16, 0.16)],
	&"shop": ["店", "ショップ", Color(0.72, 0.54, 0.18)],
	&"rest": ["憩", "休憩所", Color(0.22, 0.52, 0.36)],
	&"event": ["？", "出来事", Color(0.16, 0.50, 0.56)],
	&"treasure": ["宝", "宝箱", Color(0.82, 0.66, 0.26)],
}
const INK := Color(0.97, 0.94, 0.84)

var nodes: Array = []
## 選べるマスの番号（数字キーの順）。
var order_ids: Array[int] = []
var _hover := -1
var _time := 0.0


static func type_name(type: StringName) -> String:
	return TYPES[type][1] if TYPES.has(type) else String(type)


static func type_color(type: StringName) -> Color:
	return TYPES[type][2] if TYPES.has(type) else Color(0.6, 0.6, 0.6)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(0, 420)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _radius(n: Dictionary) -> float:
	return 38.0 if n.type == &"boss" else 27.0


## マスの中心（この Control の中の座標）。
func node_position(n: Dictionary) -> Vector2:
	# col は全段で共通の「道の番号」として扱う（段ごとに詰めると道がねじれて見える）。ボスだけは中央。
	var max_row := 1
	var lanes := 1
	for m: Dictionary in nodes:
		max_row = maxi(max_row, int(m.row))
		if m.type != &"boss":
			lanes = maxi(lanes, int(m.col) + 1)
	var pad := Vector2(70, 50)
	var w := size.x - pad.x * 2.0
	var h := size.y - pad.y * 2.0
	var x := pad.x + w * float(n.row) / float(max_row)
	var y := pad.y + h * (float(n.col) + 0.5) / float(lanes)
	if n.type == &"boss":
		y = pad.y + h * 0.5
	return Vector2(x, y)


func _by_id(id: int) -> Dictionary:
	for m: Dictionary in nodes:
		if int(m.id) == id:
			return m
	return {}


func _draw() -> void:
	var font := get_theme_default_font()
	# つながり
	for n: Dictionary in nodes:
		var a := node_position(n)
		for id in n.get("links", []):
			var m := _by_id(int(id))
			if m.is_empty():
				continue
			var walked: bool = n.get("visited", false) and (m.get("visited", false) or m.get("current", false))
			var open: bool = n.get("current", false) and m.get("reachable", false)
			var c := Color(0.99, 0.88, 0.56, 0.9) if (walked or open) else Color(0.86, 0.70, 0.36, 0.28)
			draw_line(a, node_position(m), c, 4.0 if (walked or open) else 2.0, true)
	# マス
	for n: Dictionary in nodes:
		var p := node_position(n)
		var r := _radius(n)
		var col := type_color(n.type)
		var reach: bool = n.get("reachable", false)
		var seen: bool = n.get("visited", false)
		var here: bool = n.get("current", false)
		if reach:
			var pulse := 0.5 + 0.5 * sin(_time * 4.0)
			draw_circle(p, r + 7.0 + pulse * 5.0, Color(0.99, 0.88, 0.56, 0.20 + 0.25 * pulse))
			if int(n.id) == _hover:
				r += 4.0
		var fill := col if (reach or here) else (col.darkened(0.55) if seen else col.darkened(0.35))
		# 真鍮の縁の八角の石札
		_plate(p, r + 2.0, Color(0.07, 0.05, 0.03))
		_plate(p, r, Color(0.99, 0.86, 0.50) if (reach or here) else Color(0.58, 0.46, 0.24))
		_plate(p, r - 4.0, Color(0.07, 0.05, 0.03))
		_plate(p, r - 5.5, fill)
		var glyph: String = TYPES[n.type][0] if TYPES.has(n.type) else "・"
		var fs := int(r * 1.05)
		var ts := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(font, p + Vector2(-ts.x * 0.5, ts.y * 0.32), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, INK if (reach or here or not seen) else Color(INK, 0.5))
		if here:
			# いまいる場所
			draw_arc(p, r + 8.0, 0.0, TAU, 40, Color(0.50, 0.92, 0.72), 3.0, true)
			var label := "現在地"
			var ls := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
			draw_string(font, p + Vector2(-ls.x * 0.5, r + 30.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.50, 0.92, 0.72))
		elif reach:
			# 数字キーの番号を左上の小さな札に出す（行き先の名前は下のボタンにある）
			var order := order_ids.find(int(n.id)) + 1
			var bp := p + Vector2(-r - 4.0, -r - 2.0)
			draw_circle(bp, 15.0, Color(0.07, 0.05, 0.03))
			draw_circle(bp, 13.0, UiSkin.TURQUOISE)
			var label := str(order)
			var ls := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
			draw_string(font, bp + Vector2(-ls.x * 0.5, ls.y * 0.30), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.05, 0.12, 0.10))


func _plate(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		pts.append(c + Vector2.from_angle(TAU * (float(i) + 0.5) / 8.0) * r * 1.06)
	draw_colored_polygon(pts, col)


func _node_at(pos: Vector2) -> int:
	for n: Dictionary in nodes:
		if n.get("reachable", false) and pos.distance_to(node_position(n)) <= _radius(n) + 8.0:
			return int(n.id)
	return -1


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover = _node_at((event as InputEventMouseMotion).position)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _hover >= 0 else Control.CURSOR_ARROW
	elif event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var id := _node_at((event as InputEventMouseButton).position)
		if id >= 0:
			accept_event()
			picked.emit(id)

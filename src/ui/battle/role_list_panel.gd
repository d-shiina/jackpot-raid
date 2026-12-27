class_name RoleListPanel
extends Control
## 左の列に出しておく役の一覧。「この絵柄を 3 つそろえると、いくつか」だけを小さく並べる。押すとくわしい表（RoleSheet）。
## 描くだけで、数字は RoleTable のもの。

signal pressed

const WIDTH := 300.0
const HEAD := 40.0
const ROW := 38.0
const PAD := 10.0
const ICON := 32.0

var atlas: SymbolAtlas
var symbol_set: SymbolSet
var rows: Array[Dictionary] = []

var _folded := false
var _hover := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	size = Vector2(WIDTH, HEAD)
	mouse_entered.connect(_set_hover.bind(true))
	mouse_exited.connect(_set_hover.bind(false))


func is_empty() -> bool:
	return rows.is_empty()


func show_rows(p_rows: Array[Dictionary]) -> void:
	if rows != p_rows:
		rows = p_rows
		queue_redraw()


## 使える高さに合わせる。全部入らなければ見出しだけ、見出しも入らなければ隠す（Y ではいつでも開ける）。
func fit(space: float) -> void:
	var full := HEAD + ceili(rows.size() / 2.0) * ROW + 8.0
	_folded = space < full
	if space < HEAD:
		visible = false
	var now := Vector2(WIDTH, HEAD if _folded else full)
	if size != now:
		size = now
		queue_redraw()


func _set_hover(on: bool) -> void:
	_hover = on
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		pressed.emit()


func _draw() -> void:
	var sans := GameTheme.sans(true)
	var r := Rect2(Vector2.ZERO, size)
	OrnateDraw.frame(self, r)
	OrnateDraw.text(self, GameTheme.serif(), Vector2(18, 28), "役の一覧", 22, GameTheme.GOLD.lightened(0.15))
	OrnateDraw.text_right(self, sans, Vector2(WIDTH - 16, 27), "Y：くわしく", 18, GameTheme.HILITE if _hover else GameTheme.SUB)
	if _folded:
		return
	draw_line(Vector2(14, HEAD - 3), Vector2(WIDTH - 14, HEAD - 3), Color(GameTheme.GOLD, 0.45), 1.2, true)
	var per := ceili(rows.size() / 2.0)
	var w := (WIDTH - PAD * 2.0) * 0.5
	for i in rows.size():
		_cell(sans, rows[i], Rect2(PAD + (i / per) * w, HEAD + (i % per) * ROW, w, ROW))


func _cell(sans: Font, row: Dictionary, r: Rect2) -> void:
	StockPanel.draw_symbol(self, atlas, symbol_set, row.symbol, Rect2(r.position + Vector2(2, (ROW - ICON) * 0.5), Vector2(ICON, ICON)))
	var y := r.get_center().y + 8.0
	var x := r.position.x + ICON + 8.0
	var color: Color = StockPanel.CATEGORY_COLOR[row.kind]
	if row.sealed:
		OrnateDraw.text(self, sans, Vector2(x, y), "封印中", 18, GameTheme.BAD)
		return
	var label: String = RoleTable.LABEL[row.kind]
	if int(row.get("bite", 0)) > 0:   # 血族: 回復より、敵へ向かう牙を先に見せる
		label = "牙"
		row = row.merged({"value": row.bite, "base": 0}, true)
		color = StockPanel.CATEGORY_COLOR[&"attack"]
	OrnateDraw.text(self, sans, Vector2(x, y - 1.0), label, 18, color)
	x += sans.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 5.0
	var s := str(row.value)
	if row.kind == &"boost":
		s = "+%d%%" % row.value if row.value > 0 else "最大"
	elif row.symbol == &"bolt":
		s += "〜"
	OrnateDraw.text(self, sans, Vector2(x, y), s, OrnateDraw.fit(sans, s, 23, r.end.x - x - 3.0), value_color(row))


## ふだんより強ければ金、弱ければ赤。
static func value_color(row: Dictionary) -> Color:
	if row.value > row.base:
		return GameTheme.HILITE
	return GameTheme.BAD if row.value < row.base else GameTheme.TEXT

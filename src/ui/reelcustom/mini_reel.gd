class_name MiniReel
extends Control
## 1 本のリールの全コマを縦に並べた小さな図。新しく入るコマと、同じ絵柄のコマだけを明るく描く。上へ行くほど番号が大きい（実際のリールと同じ向き）。

var _cells: Array[Dictionary] = []   # { texture, role }
var _role: StringName = &""
var _fresh := -1


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## fresh: 新しく入ったコマの番号（-1 なら無し）。role: 注目する役。
func show_reel(build: ReelBuild, reel: int, role: StringName, fresh: int) -> void:
	_cells.clear()
	for i in build.length(reel):
		var id := build.cell_at(reel, i).symbol_id
		_cells.append({"texture": SymbolThumb.of(build.catalog.get_symbol(id).texture), "role": build.catalog.role_of(id)})
	_role = role
	_fresh = fresh
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0A151B"))
	var n := _cells.size()
	if n == 0:
		return
	var h := size.y / n
	var side := minf(h * 0.98, size.x * 0.62)
	for i in n:
		var y := size.y - (i + 1) * h
		var box := Rect2(3.0, y + 0.5, size.x - 6.0, h - 1.0)
		var same: bool = _cells[i].role == _role
		draw_rect(box, Color("E9E2CF") if same else Color("8F9490"))
		draw_texture_rect(_cells[i].texture, Rect2(size.x * 0.5 - side * 0.5, y + (h - side) * 0.5, side, side), false, Color.WHITE if same else Color(1, 1, 1, 0.75))
		if not same:
			draw_rect(box, Color(GameTheme.BG, 0.34))
	if _fresh >= 0:
		var y := size.y - (_fresh + 1) * h
		draw_rect(Rect2(1.5, y - 1.0, size.x - 3.0, h + 2.0), GameTheme.HILITE, false, 3.0)
		for x: Array in [[-2.0, 1.0], [size.x + 2.0, -1.0]]:   # 左右の三角で場所を指す
			var c := Vector2(x[0], y + h * 0.5)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-9.0 * x[1], -7), c + Vector2(-9.0 * x[1], 7), c + Vector2(1.0 * x[1], 0)]), GameTheme.HILITE)
	draw_rect(Rect2(Vector2.ZERO, size), Color(GameTheme.GOLD, 0.55), false, 1.5)

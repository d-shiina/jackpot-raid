class_name MarkingIcon
extends Control
## マーキングの一覧の絵柄 1 つ。小さな石板に、リールと同じ絵柄（SymbolAtlas）を載せる。
## 状態（選択・ホバー・カーソル）を見せて、クリックを知らせるだけ。指定の中身は持たない。

signal mark_pressed
signal clear_pressed
signal hover_changed(on: bool)

const SLAB := Color(0.87, 0.85, 0.79)

var symbol: StringName
var atlas: SymbolAtlas
var atlas_index := 0
var config: SymbolMarkingConfig
var selected := false
## ほかの絵柄が選ばれている（少し沈ませる）。
var others_selected := false
## キーボード・ゲームパッドのカーソルがここにある。
var cursor := false
var hovered := false
## 3 スピンの組み合わせを進める絵柄の印の色（透明なら無し）。
var hint := Color.TRANSPARENT

var _tween: Tween
var _slab := StyleBoxFlat.new()
var _side := StyleBoxFlat.new()
var _ring := StyleBoxFlat.new()
var _cursor_box := StyleBoxFlat.new()


func _ready() -> void:
	focus_mode = Control.FOCUS_NONE   # フォーカスを取ると SPACE（レバー）を吸ってしまう
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pivot_offset = size * 0.5
	_slab.set_corner_radius_all(6)
	_slab.set_border_width_all(1)
	_side.set_corner_radius_all(6)
	_ring.draw_center = false
	_ring.border_color = Color(config.outline_color, 1.0)
	_ring.set_border_width_all(3)
	_ring.set_corner_radius_all(8)
	_ring.shadow_color = Color(config.outline_color, 0.35)
	_ring.shadow_size = 7
	_cursor_box.draw_center = false
	_cursor_box.border_color = GameTheme.MANA
	_cursor_box.set_border_width_all(2)
	_cursor_box.set_corner_radius_all(9)
	mouse_entered.connect(_set_hover.bind(true))
	mouse_exited.connect(_set_hover.bind(false))


## 状態をまとめて反映する。
func set_state(p_selected: bool, p_others: bool, p_cursor: bool) -> void:
	if p_selected == selected and p_others == others_selected and p_cursor == cursor:
		return
	selected = p_selected
	others_selected = p_others
	cursor = p_cursor
	_animate()
	queue_redraw()


## 操作を受け付けるか。受け付けない間のクリックは、一覧の土台（MarkingBar）が受け止めて捨てる。
func set_interactive(on: bool) -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE
	if not on and hovered:
		_set_hover(false)


func _set_hover(on: bool) -> void:
	if on == hovered:
		return
	hovered = on
	_animate()
	queue_redraw()
	hover_changed.emit(on)


func _animate() -> void:
	var to := config.icon_selected_scale if selected else (config.icon_hover_scale if hovered or cursor else 1.0)
	z_index = 1 if to > 1.0 else 0
	if _tween:
		_tween.kill()
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_property(self, "scale", Vector2.ONE * to, GameTheme.HOVER_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			mark_pressed.emit()
			accept_event()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			clear_pressed.emit()
			accept_event()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	var lit := 1.0 if selected or hovered or cursor else (0.66 if others_selected else 0.84)
	_slab.bg_color = Color(SLAB.r * lit, SLAB.g * lit, SLAB.b * lit)
	_slab.border_color = Color(GameTheme.GOLD, 0.55)
	# 盤から少し浮いた石の厚み（手前の側面と、盤に落ちる影）
	draw_rect(Rect2(rect.position + Vector2(1.0, 4.0), rect.size + Vector2(1.0, 2.0)), Color(0.0, 0.0, 0.0, 0.45))
	_side.bg_color = Color(SLAB.r * lit * 0.46, SLAB.g * lit * 0.44, SLAB.b * lit * 0.40)
	draw_style_box(_side, Rect2(rect.position + Vector2(0.0, 3.5), rect.size))
	draw_style_box(_slab, rect)
	if atlas != null:
		var cell := Vector2(SymbolAtlas.CELL, SymbolAtlas.CELL)
		var at := Vector2(atlas_index % atlas.grid.x, atlas_index / atlas.grid.x) * cell
		draw_texture_rect_region(atlas.texture, rect.grow(-1.0), Rect2(at, cell).grow(-14.0), Color(lit, lit, lit))
	if hint.a > 0.0:   # 下向きの三角（選択の菱形とは形を変える）
		var tip := Vector2(size.x * 0.5, 7.0)
		var tri := PackedVector2Array([tip + Vector2(-9.0, -13.0), tip + Vector2(9.0, -13.0), tip])
		draw_colored_polygon(tri, hint)
		draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color(0.05, 0.08, 0.08, 0.9), 1.5, true)
	if selected:
		draw_style_box(_ring, rect.grow(2.0))
		# 色に頼らない目印: 四隅の菱形
		for c: Vector2 in [Vector2.ZERO, Vector2(size.x, 0.0), Vector2(0.0, size.y), size]:
			_diamond(c, 6.5, config.ink_color)
			_diamond(c, 4.5, GameTheme.HILITE)
	if cursor:
		draw_style_box(_cursor_box, rect.grow(6.0 if selected else 4.0))


func _diamond(c: Vector2, r: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), color)

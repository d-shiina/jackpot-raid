class_name MarkingBar
extends Control
## 祭壇の右の刻印盤（操作台の黒いくぼみ）に置く、マーキングする絵柄の一覧（docs/SYMBOL_MARKING.md）。
##
## 操作: 左クリックで指定（もう一度で解除）、右クリックで解除。← → でカーソル、↑ で指定／解除、↓ で解除（ゲームパッドは十字キー）。
## 右手を J・K・L に置いたままなら、Z・X でカーソル、S で指定／解除。リールの回転中も同じ操作で変えられる。
## 指定の中身は SymbolMarking が持つ。ここは見せることと、操作を伝えることだけ。

enum Mode { HIDDEN, LOCKED, EDITABLE }

const ICON := 42.0
const GAP := Vector2(12.0, 5.0)
const HEAD := 40.0
## 見出しと絵柄 2 段の大きさ。刻印盤のくぼみに収まる。
const BOARD := Vector2(352.0, 96.0)
## キー操作のあと、カーソルと説明を出しておく時間（秒）。
const CURSOR_TIME := 4.0

var marking: SymbolMarking
var config: SymbolMarkingConfig
var atlas: SymbolAtlas
var symbol_set: SymbolSet
## func() -> Mode。いま見せるか・変更できるか。
var mode_source: Callable
## func(symbol) -> Dictionary（SymbolMarkInfo.describe）
var info_source: Callable

var icons: Array[MarkingIcon] = []
var tooltip: MarkingTooltip
var mode := Mode.HIDDEN

var _cursor := -1
var _cursor_left := 0.0
var _was_spinning := false
var _sparks: CPUParticles2D
var _title: Label
## 盤の面を写した土台。中の部品は盤の上の座標（BOARD）のまま置けばよい。
var _plate: Node2D
var _plate_hit: Control
## 絵柄 1 つごとの置き場。位置ごとに傾きと縮みを変えて、遠近を合わせる。
var _seats: Array[Node2D] = []
var _corners := PackedVector2Array()


func setup(p_marking: SymbolMarking, p_config: SymbolMarkingConfig, p_atlas: SymbolAtlas, p_set: SymbolSet) -> void:
	marking = p_marking
	config = p_config
	atlas = p_atlas
	symbol_set = p_set
	marking.changed.connect(_refresh)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0
	_plate = Node2D.new()
	add_child(_plate)
	# 見えている間は、盤の上のクリックを後ろ（停止ボタンの当たり判定）へ通さない
	_plate_hit = Control.new()
	_plate_hit.size = BOARD
	_plate_hit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate_hit.draw.connect(_draw_plate)
	_plate.add_child(_plate_hit)
	_title = GameTheme.label("刻\n印", &"note", GameTheme.HILITE)
	_title.add_theme_font_override("font", GameTheme.serif())
	_title.add_theme_constant_override("line_spacing", -2)
	_title.position = Vector2(8, 20)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate_hit.add_child(_title)
	_sparks = CPUParticles2D.new()
	_sparks.emitting = false
	_sparks.one_shot = true
	_sparks.explosiveness = 1.0
	_sparks.amount = maxi(config.spark_count, 1)
	_sparks.lifetime = 0.45
	_sparks.direction = Vector2.UP
	_sparks.spread = 180.0
	_sparks.gravity = Vector2(0, 60)
	_sparks.initial_velocity_min = 60.0
	_sparks.initial_velocity_max = 130.0
	_sparks.angle_min = 45.0
	_sparks.angle_max = 45.0
	_sparks.scale_amount_min = 2.0
	_sparks.scale_amount_max = 4.0
	_sparks.color = GameTheme.HILITE
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color(1, 1, 1, 0))
	_sparks.color_ramp = fade
	_sparks.z_index = 2
	add_child(_sparks)
	tooltip = MarkingTooltip.new()
	tooltip.z_index = 3
	add_child(tooltip)


## 並べる絵柄を入れ替える（リール構成が変わったとき）。同じ並びなら何もしない。
func set_symbols(symbols: Array[StringName]) -> void:
	if symbols.size() == icons.size() and range(icons.size()).all(func(i: int) -> bool: return icons[i].symbol == symbols[i]):
		return
	for seat in _seats:
		remove_child(seat)
		seat.queue_free()
	_seats.clear()
	icons.clear()
	_cursor = -1
	tooltip.visible = false
	for i in symbols.size():
		var icon := MarkingIcon.new()
		icon.symbol = symbols[i]
		icon.atlas = atlas
		icon.atlas_index = maxi(symbol_set.index_of(symbols[i]), 0)
		icon.config = config
		icon.size = Vector2(ICON, ICON)
		var cols := maxi(ceili(symbols.size() / 2.0), 5)
		var at := Vector2(HEAD + (i % cols) * (ICON + GAP.x), (BOARD.y - ICON * 2.0 - GAP.y) * 0.5 + (i / cols) * (ICON + GAP.y))
		icon.position = -icon.size * 0.5
		var seat := Node2D.new()
		seat.set_meta(&"at", at + icon.size * 0.5)
		_seats.append(seat)
		add_child(seat)
		icon.mark_pressed.connect(_on_mark.bind(icon))
		icon.clear_pressed.connect(_on_clear)
		icon.hover_changed.connect(func(on: bool) -> void:
			if on:
				_set_cursor(-1)   # マウスで指したら、キーのカーソルは片付ける
			_update_tooltip())
		seat.add_child(icon)
		icon.set_interactive(mode == Mode.EDITABLE)
		icons.append(icon)
	# 火花と説明は、いつも絵柄より手前
	move_child(_sparks, -1)
	move_child(tooltip, -1)
	_corners.clear()
	_fit()
	_refresh()


func _process(delta: float) -> void:
	var now: Mode = mode_source.call() if mode_source.is_valid() else Mode.HIDDEN
	_fit()
	if now != mode:
		mode = now
		_plate_hit.mouse_filter = Control.MOUSE_FILTER_IGNORE if mode == Mode.HIDDEN else Control.MOUSE_FILTER_STOP
		for i in icons:
			i.set_interactive(mode == Mode.EDITABLE)
		if mode != Mode.EDITABLE:
			_set_cursor(-1)
	var alpha: float = [0.0, 0.62, 1.0][mode]
	if modulate.a != alpha:
		modulate.a = move_toward(modulate.a, alpha, delta / 0.18)
	if marking.spinning != _was_spinning:
		_was_spinning = marking.spinning
		_update_tooltip()
	if _cursor >= 0 and not marking.spinning:   # 回転中は、カーソルを出したままにして押す回数を減らす
		_cursor_left -= delta
		if _cursor_left <= 0.0:
			_set_cursor(-1)


func _unhandled_input(event: InputEvent) -> void:
	if mode != Mode.EDITABLE or icons.is_empty() or not is_visible_in_tree():
		return
	if event.is_action_pressed(&"mark_prev", true):
		_move_cursor(-1)
	elif event.is_action_pressed(&"mark_next", true):
		_move_cursor(1)
	elif event.is_action_pressed(&"mark_toggle"):
		if _cursor < 0:
			_move_cursor(0)   # まだカーソルが無ければ、まず出すだけ
		else:
			_cursor_left = CURSOR_TIME
			_on_mark(icons[_cursor])
	elif event.is_action_pressed(&"mark_clear"):
		_on_clear()
	else:
		return
	get_viewport().set_input_as_handled()


## 3 スピンの組み合わせを進める絵柄に、小さな印を付ける（狙いの指定は変えない）。roles: { 役: 色 }
func set_hints(roles: Dictionary) -> void:
	for icon in icons:
		var c: Color = roles.get(icon.symbol, Color.TRANSPARENT)
		if icon.hint != c:
			icon.hint = c
			icon.queue_redraw()


func _move_cursor(step: int) -> void:
	var from := _cursor
	if from < 0:
		# 出すときは、指定中の絵柄（なければ左端）から
		from = 0
		for i in icons.size():
			if icons[i].selected:
				from = i
		step = 0
	_set_cursor(posmod(from + step, icons.size()))


func _set_cursor(i: int) -> void:
	_cursor_left = CURSOR_TIME
	if i == _cursor:
		return
	_cursor = i
	_refresh()
	_update_tooltip()


func _on_mark(icon: MarkingIcon) -> void:
	if not marking.toggle(icon.symbol):
		return
	if icon.selected:
		AudioManager.play(&"mark_select")
		if config.spark_count > 0:
			_sparks.position = (icon.get_parent() as Node2D).position
			_sparks.restart()
	else:
		AudioManager.play(&"mark_clear")


func _on_clear() -> void:
	if marking.clear():
		AudioManager.play(&"mark_clear")


func _refresh() -> void:
	var any := not marking.is_empty()
	for i in icons.size():
		icons[i].set_state(marking.has_mark(icons[i].symbol), any, i == _cursor)


func _update_tooltip() -> void:
	var target: MarkingIcon = icons[_cursor] if _cursor >= 0 else null
	for i in icons:
		if i.hovered:
			target = i
	if target == null or marking.spinning or not info_source.is_valid():   # 回転中は、説明でリールや停止結晶をふさがない
		tooltip.visible = false
		return
	tooltip.show_info(info_source.call(target.symbol), (target.get_parent() as Node2D).transform * Vector2(0.0, -ICON * 0.5))


## func(uv: Vector2) -> Vector2。刻印盤の面の上の点（左上 0,0、右下 1,1）が画面のどこに見えるか。
## 表示側（main_3d）が祭壇とカメラから渡す。渡さなければ平らに置く。
var board_point: Callable


## 盤の上の点（BOARD の座標）を画面の座標へ。
func _project(at: Vector2) -> Vector2:
	return board_point.call(at / BOARD) if board_point.is_valid() else at


## その点のまわりの傾き・縮み。絵柄は小さいので、1 つずつこれを当てれば盤の遠近と合って見える。
func _local(at: Vector2) -> Transform2D:
	var r := ICON * 0.5
	var x := (_project(at + Vector2(r, 0.0)) - _project(at - Vector2(r, 0.0))) / ICON
	var y := (_project(at + Vector2(0.0, r)) - _project(at - Vector2(0.0, r))) / ICON
	return Transform2D(x, y, _project(at) - position)


## 刻印盤の面に貼る。画面の大きさや構図が変わっても、祭壇に彫り込んだように見える。
func _fit() -> void:
	var now := PackedVector2Array([_project(Vector2.ZERO), _project(Vector2(BOARD.x, 0.0)), _project(BOARD), _project(Vector2(0.0, BOARD.y))])
	if now == _corners:
		return
	_corners = now
	var r := Rect2(now[0], Vector2.ZERO)
	for p in now:
		r = r.expand(p)
	position = r.position
	size = r.size
	# 見出しは左端にあるので、土台は見出しの場所の傾きに合わせる。クリックを受ける範囲もこの四角でほぼ重なる
	var head := Vector2(HEAD * 0.5, BOARD.y * 0.5)
	var t := _local(head)
	_plate.transform = t * Transform2D(0.0, -head)
	for seat in _seats:
		seat.transform = _local(seat.get_meta(&"at"))


func _draw_plate() -> void:
	_plate_hit.draw_line(Vector2(HEAD - 9.0, 12), Vector2(HEAD - 9.0, BOARD.y - 12), Color(GameTheme.GOLD, 0.6), 1.0)
	OrnateDraw.diamond(_plate_hit, Vector2(HEAD - 9.0, BOARD.y * 0.5), 3.5, GameTheme.GOLD)

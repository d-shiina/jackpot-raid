class_name MarkingBar
extends Control
## 筐体の下に置く、マーキングする絵柄の一覧（docs/SYMBOL_MARKING.md）。
##
## 操作: 左クリックで指定（もう一度で解除）、右クリックで解除。← → でカーソル、↑ で指定／解除、↓ で解除（ゲームパッドは十字キー）。
## 指定の中身は SymbolMarking が持つ。ここは見せることと、操作を伝えることだけ。

enum Mode { HIDDEN, LOCKED, EDITABLE }

const ICON := 54.0
const GAP := 11.0
const PAD := 26.0
const HEAD := 62.0
const HEIGHT := 74.0
## 画面の下端から、一覧の下端まで（下の操作説明の行を空ける）。
const BOTTOM := 42.0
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
var _sparks: CPUParticles2D
var _back := StyleBoxFlat.new()
var _title: Label


func setup(p_marking: SymbolMarking, p_config: SymbolMarkingConfig, p_atlas: SymbolAtlas, p_set: SymbolSet) -> void:
	marking = p_marking
	config = p_config
	atlas = p_atlas
	symbol_set = p_set
	marking.changed.connect(_refresh)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0
	_back.bg_color = Color(0.03, 0.17, 0.18, 0.80)
	_back.border_color = GameTheme.GOLD
	_back.set_border_width_all(1)
	_back.set_corner_radius_all(10)
	_back.shadow_color = Color(0, 0, 0, 0.35)
	_back.shadow_size = 8
	_title = GameTheme.label("刻印", &"body", GameTheme.HILITE)
	_title.add_theme_font_override("font", GameTheme.serif())
	_title.position = Vector2(PAD, 20)
	add_child(_title)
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
	for i in icons:
		remove_child(i)
		i.queue_free()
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
		icon.position = Vector2(PAD + HEAD + i * (ICON + GAP), (HEIGHT - ICON) * 0.5)
		icon.mark_pressed.connect(_on_mark.bind(icon))
		icon.clear_pressed.connect(_on_clear)
		icon.hover_changed.connect(func(on: bool) -> void:
			if on:
				_set_cursor(-1)   # マウスで指したら、キーのカーソルは片付ける
			_update_tooltip())
		add_child(icon)
		icon.set_interactive(mode == Mode.EDITABLE)
		icons.append(icon)
	var width := PAD * 2.0 + HEAD + symbols.size() * (ICON + GAP) - GAP
	set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	offset_left = -width * 0.5
	offset_right = width * 0.5
	offset_top = -BOTTOM - HEIGHT
	offset_bottom = -BOTTOM
	_refresh()
	queue_redraw()


func _process(delta: float) -> void:
	var now: Mode = mode_source.call() if mode_source.is_valid() else Mode.HIDDEN
	if now != mode:
		mode = now
		# 見えている間は、一覧の上のクリックを後ろへ通さない（すぐ上の停止ボタンの当たり判定が一覧の裏まで広がっているため）
		mouse_filter = Control.MOUSE_FILTER_IGNORE if mode == Mode.HIDDEN else Control.MOUSE_FILTER_STOP
		for i in icons:
			i.set_interactive(mode == Mode.EDITABLE)
		if mode != Mode.EDITABLE:
			_set_cursor(-1)
	var alpha: float = [0.0, 0.62, 1.0][mode]
	if modulate.a != alpha:
		modulate.a = move_toward(modulate.a, alpha, delta / 0.18)
	if _cursor >= 0:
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
			_sparks.position = icon.position + icon.size * 0.5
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
	if target == null or not info_source.is_valid():
		tooltip.visible = false
		return
	tooltip.show_info(info_source.call(target.symbol), target.position + Vector2(ICON * 0.5, 0.0))


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_style_box(_back, r)
	# 内側の細い線と、両端・見出しの区切りの飾り
	draw_rect(r.grow(-5.0), Color(GameTheme.GOLD, 0.35), false, 1.0)
	var y := size.y * 0.5
	for x: float in [0.0, size.x]:
		_diamond(Vector2(x, y), 9.0, GameTheme.INK)
		_diamond(Vector2(x, y), 7.0, GameTheme.GOLD)
		_diamond(Vector2(x, y), 3.0, GameTheme.MANA)
	var sx := PAD + HEAD - 12.0
	draw_line(Vector2(sx, 16), Vector2(sx, size.y - 16), Color(GameTheme.GOLD, 0.6), 1.0)
	_diamond(Vector2(sx, y), 3.5, GameTheme.GOLD)


func _diamond(c: Vector2, r: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), color)

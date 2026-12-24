class_name SlotCabinet
extends Node2D
## スロット筐体。ロジック（SlotMachine）と表示部品（ReelView・ボタン・レバー）をつなぐ。
##
## ・ロジック時刻を実時間から進め、操作には「押した瞬間の時刻」を添えてロジックへ渡す。
## ・毎フレーム、ロジックの位置を読んでリールを描く（描画フレームレートは結果に無関係）。
## ・演出（音・画面振動・始動演出）は持たない。FxDirector がシグナルを聞いて再生する。
##
## 原点はリール窓の中心。

## レバー操作のフィードバック（accepted=false は空打ち）。
signal lever_feedback(accepted: bool)
## 停止ボタン操作のフィードバック。
signal stop_feedback(reel: int, accepted: bool)
## 始動演出の要求。duration 秒のあいだリールはロジック上ロックされている。
signal start_fx_requested(fx_name: StringName, duration: float)

const REEL_W := 250.0
const REEL_GAP := 18.0
const WINDOW_H := 510.0
const WINDOW_W := REEL_W * 3.0 + REEL_GAP * 2.0
const BODY_RECT := Rect2(-540.0, -392.0, 1080.0, 880.0)
const DECK_Y := 372.0

@export var config: SlotConfig = preload("res://data/slot_config.tres")
@export var fx_config: ReelFxConfig = preload("res://data/reel_fx_config.tres")
@export var symbol_set: SymbolSet = preload("res://data/symbol_set.tres")
## キーボード・マウス操作を受け付けるか。
@export var input_enabled: bool = true

var machine: SlotMachine
var reel_views: Array[ReelView] = []
var stop_buttons: Array[StopButton] = []
var lever: Lever
var line_overlay: LineOverlay
## デバッグ用: 0 以上なら滑りコマ数を強制する。
var forced_slip: int = -1
## 直近の停止情報（デバッグ表示用）。[リール] → Dictionary
var last_stop_info: Array[Dictionary] = [{}, {}, {}]

var _logic_time: int = 0
var _last_real: int = 0
var _atlas: SymbolAtlas
var _window: Control


func _ready() -> void:
	machine = SlotMachine.new(config)
	machine.slip_provider = _provide_slip
	machine.reel_started.connect(_on_reel_started)
	machine.reel_stop_accepted.connect(_on_stop_accepted)
	machine.reel_stopped.connect(_on_reel_stopped)
	_atlas = SymbolAtlas.build(symbol_set)
	_build()
	_last_real = Time.get_ticks_usec()


## いまのロジック時刻（マイクロ秒）。
func now_usec() -> int:
	return _logic_time + (Time.get_ticks_usec() - _last_real)


## レバーオン。start_fx を指定すると、fx_duration 秒の始動演出のあとに回り出す。
func pull_lever(start_fx: StringName = &"", fx_duration: float = 0.0) -> bool:
	var lock := int(fx_duration * 1000000.0) if start_fx != &"" else 0
	var ok := machine.lever_on(now_usec(), lock)
	lever.play_pull(ok)
	lever_feedback.emit(ok)
	if ok:
		line_overlay.clear()
		for v in reel_views:
			v.clear_highlights()
		if start_fx != &"":
			start_fx_requested.emit(start_fx, fx_duration)
	return ok


func press_stop(reel: int) -> bool:
	var ok := machine.stop_reel(reel, now_usec())
	stop_buttons[reel].play_press(ok)
	stop_feedback.emit(reel, ok)
	return ok


## リール窓の中心から見た、リール reel・段 row の絵柄中心（筐体ローカル座標）。
func cell_position(reel: int, row: int) -> Vector2:
	var v := reel_views[reel]
	return _window.position + v.position + Vector2(v.size.x * 0.5, v.row_center_y(row))


## 停止中のリール reel の段 row に見えている絵柄の配列上の index。
func strip_index_at(reel: int, row: int) -> int:
	return posmod(machine.reels[reel].stopped_index() - row, machine.reels[reel].strip_len)


func apply_fx_config() -> void:
	for v in reel_views:
		v.apply_fx_config()


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled or event.is_echo():
		return
	if event.is_action_pressed(&"lever_on"):
		pull_lever()
	elif event.is_action_pressed(&"stop_left"):
		press_stop(0)
	elif event.is_action_pressed(&"stop_center"):
		press_stop(1)
	elif event.is_action_pressed(&"stop_right"):
		press_stop(2)
	else:
		return
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	var real := Time.get_ticks_usec()
	_logic_time += real - _last_real
	_last_real = real
	machine.advance(_logic_time)
	for i in reel_views.size():
		var m := machine.reels[i]
		reel_views[i].display(m.pos_mk_at(_logic_time) / 1000.0, m.velocity_at(_logic_time) / 1000.0)
		var b := stop_buttons[i]
		var mode := StopButton.Mode.OFF
		if machine.state != SlotMachine.State.IDLE:
			if machine.can_stop(i, _logic_time):
				mode = StopButton.Mode.READY
			elif m.state != ReelModel.State.RUNNING:
				mode = StopButton.Mode.DONE
		if b.mode != mode:
			b.mode = mode
	var lever_ready := machine.can_lever(_logic_time)
	if lever.enabled != lever_ready:
		lever.enabled = lever_ready


func _provide_slip(_reel: int, _press_pos_mk: int, _base_index: int) -> int:
	# Phase 1B でここが内部抽選に基づくリール制御に置き換わる。
	return forced_slip if forced_slip >= 0 else 0


func _on_reel_started(reel: int) -> void:
	reel_views[reel].play_start_kick()


func _on_stop_accepted(reel: int, info: Dictionary) -> void:
	last_stop_info[reel] = info


func _on_reel_stopped(reel: int, _index: int) -> void:
	reel_views[reel].play_stop_bounce()


func _build() -> void:
	# リール窓
	_window = Control.new()
	_window.position = Vector2(-WINDOW_W * 0.5, -WINDOW_H * 0.5)
	_window.size = Vector2(WINDOW_W, WINDOW_H)
	_window.clip_contents = true
	_window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_window)
	var centers := PackedFloat32Array()
	for i in SlotMachine.REEL_COUNT:
		var view := ReelView.new()
		view.position = Vector2(i * (REEL_W + REEL_GAP), 0.0)
		view.size = Vector2(REEL_W, WINDOW_H)
		view.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_window.add_child(view)
		view.setup(config.strips[i], symbol_set, _atlas, fx_config)
		reel_views.append(view)
		centers.append(view.position.x + REEL_W * 0.5)
	var glass := _Glass.new()
	glass.size = _window.size
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.add_child(glass)
	# 有効ライン
	line_overlay = LineOverlay.new()
	line_overlay.position = _window.position
	line_overlay.size = _window.size
	line_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line_overlay.reel_centers_x = centers
	line_overlay.row_y = func(row: int) -> float: return reel_views[0].row_center_y(row)
	add_child(line_overlay)
	# 操作部
	lever = Lever.new()
	lever.position = Vector2(-WINDOW_W * 0.5 - 118.0, DECK_Y - 150.0)
	add_child(lever)
	lever.pulled.connect(func() -> void:
		if input_enabled:
			pull_lever())
	var keys := ["J", "K", "L"]
	for i in SlotMachine.REEL_COUNT:
		var b := StopButton.new()
		b.key_hint = keys[i]
		add_child(b)
		b.position = Vector2(_window.position.x + centers[i] - 75.0, DECK_Y - 75.0)
		b.pressed.connect(func() -> void:
			if input_enabled:
				press_stop(i))
		stop_buttons.append(b)


func _draw() -> void:
	# 筐体
	var body := StyleBoxFlat.new()
	body.bg_color = Color(0.085, 0.035, 0.045)
	body.set_corner_radius_all(34)
	body.set_border_width_all(7)
	body.border_color = Palette.GOLD
	body.shadow_color = Color(0, 0, 0, 0.7)
	body.shadow_size = 40
	body.shadow_offset = Vector2(0, 18)
	draw_style_box(body, BODY_RECT)
	var inner := StyleBoxFlat.new()
	inner.bg_color = Color(0, 0, 0, 0)
	inner.set_corner_radius_all(24)
	inner.set_border_width_all(2)
	inner.border_color = Palette.GOLD_DARK
	draw_style_box(inner, BODY_RECT.grow(-16.0))
	# 上部の銘板
	var plate := StyleBoxFlat.new()
	plate.bg_color = Palette.CRIMSON_DARK
	plate.set_corner_radius_all(14)
	plate.set_border_width_all(3)
	plate.border_color = Palette.GOLD
	draw_style_box(plate, Rect2(-330.0, -372.0, 660.0, 78.0))
	var font := ThemeDB.fallback_font
	if get_window() and get_window().theme and get_window().theme.default_font:
		font = get_window().theme.default_font
	var title := "Slot the Spire Ⅱ"
	var fs := 50
	var tw := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string_outline(font, Vector2(-tw * 0.5, -316.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color(0.05, 0.02, 0.02))
	draw_string(font, Vector2(-tw * 0.5, -316.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.12, 0.88, 0.44))
	# リール窓のベゼル
	var win := Rect2(-WINDOW_W * 0.5, -WINDOW_H * 0.5, WINDOW_W, WINDOW_H)
	var bezel := StyleBoxFlat.new()
	bezel.bg_color = Color(0.01, 0.008, 0.008)
	bezel.set_corner_radius_all(16)
	bezel.set_border_width_all(10)
	bezel.border_color = Palette.GOLD
	bezel.shadow_color = Color(0, 0, 0, 0.6)
	bezel.shadow_size = 14
	draw_style_box(bezel, win.grow(22.0))
	var bezel_in := StyleBoxFlat.new()
	bezel_in.bg_color = Color(0.01, 0.008, 0.008)
	bezel_in.set_border_width_all(4)
	bezel_in.border_color = Palette.GOLD_DARK
	draw_style_box(bezel_in, win.grow(8.0))
	# 操作デッキ
	var deck := StyleBoxFlat.new()
	deck.bg_color = Color(0.13, 0.05, 0.06)
	deck.set_corner_radius_all(22)
	deck.set_border_width_all(4)
	deck.border_color = Palette.GOLD_DARK
	draw_style_box(deck, Rect2(-WINDOW_W * 0.5 - 22.0, DECK_Y - 92.0, WINDOW_W + 44.0, 184.0))
	# レバーの台座
	var lv := StyleBoxFlat.new()
	lv.bg_color = Color(0.13, 0.05, 0.06)
	lv.set_corner_radius_all(22)
	lv.set_border_width_all(4)
	lv.border_color = Palette.GOLD_DARK
	draw_style_box(lv, Rect2(-WINDOW_W * 0.5 - 128.0, DECK_Y - 164.0, 96.0, 256.0))


## リール窓のガラス。上の影と斜めの映り込みを重ねる。
class _Glass extends Control:
	func _draw() -> void:
		var w := size.x
		var h := size.y
		# リール間の仕切り
		for i in 2:
			var x := SlotCabinet.REEL_W * (i + 1) + SlotCabinet.REEL_GAP * i
			draw_rect(Rect2(x, 0.0, SlotCabinet.REEL_GAP, h), Color(0.02, 0.015, 0.015))
			draw_rect(Rect2(x + SlotCabinet.REEL_GAP * 0.5 - 1.5, 0.0, 3.0, h), Palette.GOLD_DARK)
		# 上下の落ち影
		var top := PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h * 0.16), Vector2(0, h * 0.16)])
		draw_polygon(top, PackedColorArray([Color(0, 0, 0, 0.75), Color(0, 0, 0, 0.75), Color(0, 0, 0, 0), Color(0, 0, 0, 0)]))
		var bot := PackedVector2Array([Vector2(0, h * 0.86), Vector2(w, h * 0.86), Vector2(w, h), Vector2(0, h)])
		draw_polygon(bot, PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.7), Color(0, 0, 0, 0.7)]))
		# 斜めの映り込み
		var sheen := PackedVector2Array([Vector2(w * 0.05, 0), Vector2(w * 0.30, 0), Vector2(w * 0.12, h), Vector2(-w * 0.13, h)])
		draw_polygon(sheen, PackedColorArray([Color(1, 1, 1, 0.028), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.012)]))

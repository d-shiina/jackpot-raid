class_name StopButton
extends Control
## 停止ボタン。押し込み（キャップが沈む）と発光を自前で描く。
## 押されたことを通知するだけで、停止の可否はロジック側が決める。

signal pressed

enum Mode { OFF, READY, DONE }

var mode: Mode = Mode.OFF:
	set(v):
		mode = v
		queue_redraw()
var key_hint: String = ""

var _press := 0.0      # 0 = 出ている, 1 = 押し込まれている
var _flash := 0.0
var _hover := false
var _time := 0.0
var _tween: Tween


func _ready() -> void:
	custom_minimum_size = Vector2(150, 150)
	size = custom_minimum_size
	pivot_offset = size * 0.5
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_entered.connect(func() -> void: _hover = true; queue_redraw())
	mouse_exited.connect(func() -> void: _hover = false; queue_redraw())


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		pressed.emit()


## 押し込みの見た目を再生する。accepted が false なら空押し（光らない）。
func play_press(accepted: bool = true) -> void:
	if _tween:
		_tween.kill()
	_press = 1.0
	_flash = 1.0 if accepted else 0.0
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "_press", 0.0, 0.16).set_delay(0.07).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "_flash", 0.0, 0.35)
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	if mode == Mode.READY or _press > 0.0 or _flash > 0.0:
		queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 8.0
	var sink := _press * 7.0
	# 台座
	draw_circle(c + Vector2(0, 6), r + 4.0, Color(0, 0, 0, 0.55))
	draw_circle(c, r + 2.0, Palette.GOLD_DARK)
	draw_circle(c, r, Palette.GOLD)
	draw_arc(c, r - 3.0, PI * 1.05, PI * 1.95, 32, Palette.GOLD_LIGHT, 3.0, true)
	draw_circle(c, r * 0.80, Color(0.03, 0.02, 0.02))
	# キャップ
	var lit := 0.0
	match mode:
		Mode.READY:
			lit = 0.78 + 0.22 * sin(_time * 5.0)
		Mode.DONE:
			lit = 0.04
		_:
			lit = 0.10
	lit = clampf(lit + _flash * 0.8, 0.0, 1.6)
	var cap_c := c + Vector2(0, sink - 5.0)
	var cap_r := r * 0.72
	var dark := Palette.CRIMSON_DARK
	var bright := Color(1.0, 0.16, 0.14)
	var base := dark.lerp(bright, clampf(lit, 0.0, 1.0))
	# 側面（押し込むと短くなる）
	draw_circle(cap_c + Vector2(0, 9.0 - sink), cap_r, base.darkened(0.55))
	draw_circle(cap_c, cap_r, base)
	draw_circle(cap_c + Vector2(0, -cap_r * 0.10), cap_r * 0.80, base.lightened(0.10 + 0.12 * clampf(lit, 0.0, 1.0)))
	# 発光（HDR では 1.0 を超えてグローにかかる）
	if lit > 0.4:
		var g := (lit - 0.4)
		draw_circle(cap_c, cap_r * 0.55, Color(1.6, 0.5, 0.35, 0.30 * g))
		draw_arc(c, r + 5.0, 0.0, TAU, 48, Color(1.0, 0.3, 0.2, 0.20 * g), 5.0, true)
	# ハイライト
	draw_arc(cap_c, cap_r * 0.74, PI * 1.15, PI * 1.75, 20, Color(1, 1, 1, 0.28 + 0.2 * clampf(lit, 0.0, 1.0)), 5.0, true)
	if _hover and mode == Mode.READY:
		draw_arc(c, r + 1.0, 0.0, TAU, 48, Color(1, 0.95, 0.8, 0.5), 2.0, true)
	if key_hint != "":
		var font := get_theme_default_font()
		var fs := 34
		var tw := font.get_string_size(key_hint, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
		var col := Color(1.0, 0.93, 0.8, 0.35 + 0.6 * clampf(lit, 0.0, 1.0))
		draw_string(font, cap_c + Vector2(-tw * 0.5, fs * 0.36), key_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

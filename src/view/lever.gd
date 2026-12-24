class_name Lever
extends Control
## レバー。引き下げて戻る動きを自前で描く。

signal pulled

var enabled: bool = true:
	set(v):
		enabled = v
		queue_redraw()

var _travel := 0.0   # 0 = 上, 1 = 引き切り
var _tween: Tween
var _time := 0.0

const TRAVEL_PX := 74.0


func _ready() -> void:
	custom_minimum_size = Vector2(120, 230)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		pulled.emit()


## 引き下げ→反動つきで戻る。accepted が false なら浅く揺れるだけ。
func play_pull(accepted: bool = true) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	var depth := 1.0 if accepted else 0.22
	_tween.tween_property(self, "_travel", depth, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.tween_interval(0.05 if accepted else 0.0)
	_tween.tween_property(self, "_travel", 0.0, 0.42).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var cx := size.x * 0.5
	var top := 46.0
	# 溝
	var slot_rect := Rect2(cx - 13.0, top - 12.0, 26.0, TRAVEL_PX + 70.0)
	draw_rect(slot_rect.grow(5.0), Palette.GOLD_DARK)
	draw_rect(slot_rect.grow(2.0), Palette.GOLD)
	draw_rect(slot_rect, Color(0.02, 0.015, 0.015))
	var y := top + _travel * TRAVEL_PX
	# 軸
	draw_line(Vector2(cx, y), Vector2(cx, top + TRAVEL_PX + 46.0), Color(0.55, 0.56, 0.6), 9.0, true)
	draw_line(Vector2(cx - 2.0, y), Vector2(cx - 2.0, top + TRAVEL_PX + 46.0), Color(0.85, 0.86, 0.9, 0.7), 2.0, true)
	# 玉
	var lit := 0.55 + 0.25 * sin(_time * 4.0) if enabled else 0.15
	var ball := Palette.CRIMSON_DARK.lerp(Color(1.0, 0.18, 0.16), lit)
	draw_circle(Vector2(cx, y + 7.0), 37.0, Color(0, 0, 0, 0.5))
	draw_circle(Vector2(cx, y), 37.0, Palette.GOLD_DARK)
	draw_circle(Vector2(cx, y), 34.0, ball)
	draw_circle(Vector2(cx - 4.0, y - 5.0), 26.0, ball.lightened(0.14))
	draw_circle(Vector2(cx - 11.0, y - 13.0), 8.0, Color(1, 1, 1, 0.45))
	if enabled:
		draw_circle(Vector2(cx, y), 18.0, Color(1.5, 0.5, 0.35, 0.18 * lit))

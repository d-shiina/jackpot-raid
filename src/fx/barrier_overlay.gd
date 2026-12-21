class_name BarrierOverlay
extends Control
## 敵の攻撃を受け止める魔法障壁（画面手前の 2D 演出）。見せ方だけ。
## kind: perfect（完全防御。強く光る）/ partial（一部防御。亀裂が入る）/ guard（防御成功）

var _alpha := 0.0
var _cracks := 0.0
var _color := Color(0.5, 0.8, 1.0)
var _radius := 1.0
var _tween: Tween
var _lines: PackedVector2Array = PackedVector2Array()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func play(kind: StringName) -> void:
	if _tween:
		_tween.kill()
	_cracks = 1.0 if kind == &"partial" else 0.0
	_color = Color(0.75, 0.95, 1.0) if kind == &"perfect" else Color(0.45, 0.75, 1.0)
	var peak := 0.95 if kind == &"perfect" else 0.6
	_lines.clear()
	if kind == &"partial":
		# 中心から外へ走る折れ線の亀裂
		for i in 7:
			var a := FxSettings.rng.randf() * TAU
			var p := Vector2.ZERO
			for j in 4:
				var q := p + Vector2.from_angle(a + FxSettings.rng.randf_range(-0.5, 0.5)) * FxSettings.rng.randf_range(0.10, 0.22)
				_lines.append(p)
				_lines.append(q)
				p = q
	_alpha = 0.0
	_radius = 0.85
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.set_parallel(true)
	_tween.tween_property(self, "_alpha", peak, 0.05)
	_tween.tween_property(self, "_radius", 1.0, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.set_parallel(false)
	_tween.tween_interval(0.25 if kind != &"perfect" else 0.45)
	_tween.tween_property(self, "_alpha", 0.0, 0.35)


func _process(_delta: float) -> void:
	if _alpha > 0.001 or visible:
		queue_redraw()


func _draw() -> void:
	if _alpha <= 0.001:
		return
	var view := get_viewport_rect().size
	var c := view * Vector2(0.5, 0.55)
	var r := view.y * 0.46 * _radius
	var col := Color(_color.r, _color.g, _color.b, _alpha)
	# 六角形を重ねた障壁
	for k in 3:
		var rr := r * (1.0 - 0.17 * k)
		var pts := PackedVector2Array()
		for i in 7:
			pts.append(c + Vector2.from_angle(TAU * i / 6.0 + PI / 6.0) * rr)
		draw_polyline(pts, Color(col.r, col.g, col.b, col.a * (1.0 - 0.25 * k)), 10.0 - 3.0 * k, true)
	var fill := PackedVector2Array()
	for i in 6:
		fill.append(c + Vector2.from_angle(TAU * i / 6.0 + PI / 6.0) * r)
	draw_colored_polygon(fill, Color(col.r, col.g, col.b, col.a * 0.16))
	if _cracks > 0.0:
		for i in range(0, _lines.size(), 2):
			draw_line(c + _lines[i] * r * 2.0, c + _lines[i + 1] * r * 2.0, Color(1, 1, 1, _alpha), 5.0, true)

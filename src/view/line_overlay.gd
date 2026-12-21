class_name LineOverlay
extends Control
## 有効ラインの表示。リール窓の上に重ねる。
## ライン番号: 0=中段, 1=上段, 2=下段, 3=右下がり, 4=右上がり

## 各ラインの段（左・中・右）。-1 上段, 0 中段, 1 下段。
const LINES := [[0, 0, 0], [-1, -1, -1], [1, 1, 1], [-1, 0, 1], [1, 0, -1]]

var active_lines: PackedInt32Array = PackedInt32Array([0]):
	set(v):
		active_lines = v
		queue_redraw()
## リールの中心 x（このコントロール内）と、段の中心 y を返す関数。
var reel_centers_x: PackedFloat32Array
var row_y: Callable

var _strength: Dictionary = {}   # ライン番号 → 強調量
var _time := 0.0


## ラインを強調する。duration 秒かけて消える。
func highlight(line: int, intensity: float = 1.0, duration: float = 1.2) -> void:
	_strength[line] = intensity
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: _strength[line] = v, intensity, 0.0, duration).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(func() -> void: _strength.erase(line))


func clear() -> void:
	_strength.clear()
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	if reel_centers_x.size() < 3 or not row_y.is_valid():
		return
	for line in active_lines:
		var rows: Array = LINES[line]
		var s: float = _strength.get(line, 0.0)
		var pts := PackedVector2Array()
		pts.append(Vector2(0.0, row_y.call(rows[0])))
		for i in 3:
			pts.append(Vector2(reel_centers_x[i], row_y.call(rows[i])))
		pts.append(Vector2(size.x, row_y.call(rows[2])))
		# 常時: ごく薄いガイド。目押しの邪魔にならない程度。
		draw_polyline(pts, Color(1.0, 0.85, 0.45, 0.07), 2.0, true)
		if s > 0.01:
			var pulse := 0.8 + 0.2 * sin(_time * 22.0)
			if FxSettings.reduce_flashing:
				pulse = 1.0
			draw_polyline(pts, Color(1.0, 0.55, 0.15, 0.16 * s * pulse), 26.0, true)
			draw_polyline(pts, Color(1.0, 0.78, 0.3, 0.35 * s * pulse), 10.0, true)
			draw_polyline(pts, Color(1.6, 1.4, 1.0, 0.9 * s * pulse), 3.0, true)
		# 両端のランプ
		for end in [0, 2]:
			var x := -22.0 if end == 0 else size.x + 22.0
			var p := Vector2(x, row_y.call(rows[end]))
			var lamp := 0.35 + 0.65 * clampf(s, 0.0, 1.0)
			draw_circle(p, 11.0, Palette.GOLD_DARK)
			draw_circle(p, 8.0, Color(1.0, 0.45, 0.12).darkened(0.6).lerp(Color(1.5, 0.9, 0.35), lamp))

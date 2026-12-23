class_name ReactionFace
extends RefCounted
## 吹き出しの中の顔マーク。気持ちが色と形でひと目で分かるよう、少ない線で描く（画像は使わない）。

const INK := Color(0.13, 0.09, 0.10)
const GOLD := Color(1.0, 0.80, 0.30)
const COLORS: Dictionary[StringName, Color] = {
	&"smile": Color(0.62, 0.86, 0.48), &"joy": GOLD, &"star": Color(1.0, 0.70, 0.24), &"flat": Color(0.80, 0.79, 0.74),
	&"sad": Color(0.52, 0.72, 0.95), &"worry": Color(0.66, 0.80, 0.90), &"pain": Color(0.95, 0.48, 0.38), &"fight": Color(1.0, 0.60, 0.30),
}


## at を中心に、半径 r の顔を描く。
static func draw(on: CanvasItem, kind: StringName, at: Vector2, r: float) -> void:
	var w := r * 0.13
	on.draw_circle(at, r, INK, true, -1.0, true)
	on.draw_circle(at, r - w * 0.9, COLORS.get(kind, GOLD), true, -1.0, true)
	var p := func(x: float, y: float) -> Vector2: return at + Vector2(x, y) * r
	match kind:
		&"smile":   # にっこり
			for s: float in [-1.0, 1.0]:
				_dot(on, p.call(0.34 * s, -0.16), r * 0.12)
			_arc(on, p.call(0.0, 0.08), r * 0.42, 0.15 * PI, 0.85 * PI, w)
		&"joy":   # 目を細めて大笑い
			for s: float in [-1.0, 1.0]:
				_line(on, [p.call(0.54 * s, -0.08), p.call(0.35 * s, -0.32), p.call(0.16 * s, -0.08)], w)
			_mouth(on, p.call(0.0, 0.14), r * 0.44)
		&"star":   # 目が星になる
			for s: float in [-1.0, 1.0]:
				_star(on, p.call(0.38 * s, -0.20), r * 0.36)
			_mouth(on, p.call(0.0, 0.20), r * 0.42)
		&"flat":   # じと目
			for s: float in [-1.0, 1.0]:
				_line(on, [p.call(0.58 * s, -0.20), p.call(0.16 * s, -0.20)], w)
				_dot(on, p.call(0.34 * s, -0.09), r * 0.13)
			_line(on, [p.call(-0.24, 0.38), p.call(0.24, 0.38)], w)
		&"sad":   # しょんぼり、涙
			for s: float in [-1.0, 1.0]:
				_line(on, [p.call(0.58 * s, -0.24), p.call(0.20 * s, -0.42)], w * 0.8)
				_dot(on, p.call(0.34 * s, -0.08), r * 0.12)
			_arc(on, p.call(0.0, 0.66), r * 0.32, 1.18 * PI, 1.82 * PI, w)
			_drop(on, p.call(0.50, 0.26), r * 0.17)
		&"worry":   # 冷や汗
			for s: float in [-1.0, 1.0]:
				_line(on, [p.call(0.56 * s, -0.30), p.call(0.20 * s, -0.44)], w * 0.8)
				_dot(on, p.call(0.32 * s, -0.10), r * 0.12)
			_line(on, [p.call(-0.36, 0.42), p.call(-0.18, 0.30), p.call(0.0, 0.42), p.call(0.18, 0.30), p.call(0.36, 0.42)], w)
			_drop(on, p.call(0.80, -0.44), r * 0.24)
		&"pain":   # ぎゅっと目をつぶる
			for s: float in [-1.0, 1.0]:
				_line(on, [p.call(0.56 * s, -0.36), p.call(0.20 * s, -0.16), p.call(0.56 * s, 0.02)], w)
			_line(on, [p.call(-0.34, 0.46), p.call(-0.17, 0.32), p.call(0.0, 0.46), p.call(0.17, 0.32), p.call(0.34, 0.46)], w)
		&"fight":   # きりっ
			for s: float in [-1.0, 1.0]:
				_line(on, [p.call(0.60 * s, -0.44), p.call(0.16 * s, -0.24)], w)
				_dot(on, p.call(0.34 * s, -0.06), r * 0.13)
			_arc(on, p.call(0.0, 0.14), r * 0.34, 0.12 * PI, 0.88 * PI, w)


static func _dot(on: CanvasItem, at: Vector2, r: float) -> void:
	on.draw_circle(at, r, INK, true, -1.0, true)


## 端の丸い折れ線。
static func _line(on: CanvasItem, pts: Array, w: float) -> void:
	on.draw_polyline(PackedVector2Array(pts), INK, w, true)
	for v: Vector2 in pts:
		_dot(on, v, w * 0.5)


static func _arc(on: CanvasItem, at: Vector2, r: float, from: float, to: float, w: float) -> void:
	var pts := []
	for i in 13:
		pts.append(at + Vector2.from_angle(lerpf(from, to, i / 12.0)) * r)
	_line(on, pts, w)


## 大きく開いた口（下半分の円）。
static func _mouth(on: CanvasItem, at: Vector2, r: float) -> void:
	var pts := PackedVector2Array()
	for i in 17:
		pts.append(at + Vector2.from_angle(PI * i / 16.0) * r)
	on.draw_colored_polygon(pts, INK)
	on.draw_circle(at + Vector2(0, r * 0.62), r * 0.30, Color(0.93, 0.42, 0.38), true, -1.0, true)


static func _star(on: CanvasItem, at: Vector2, r: float) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		pts.append(at + Vector2.from_angle(-PI * 0.5 + TAU * i / 10.0) * r * (1.0 if i % 2 == 0 else 0.45))
	on.draw_colored_polygon(pts, Color(1.0, 0.98, 0.86))
	pts.append(pts[0])
	on.draw_polyline(pts, INK, r * 0.22, true)


static func _drop(on: CanvasItem, at: Vector2, r: float) -> void:
	for k: float in [1.0, 0.68]:
		var c := INK if k == 1.0 else Color(0.78, 0.93, 1.0)
		on.draw_circle(at, r * k, c, true, -1.0, true)
		on.draw_colored_polygon(PackedVector2Array([at + Vector2(-0.86, -0.45) * r * k, at + Vector2(0, -1.9) * r * k, at + Vector2(0.86, -0.45) * r * k]), c)

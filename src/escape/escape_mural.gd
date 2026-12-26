class_name EscapeMural
extends Control
## 壁画の絵。男が雲・月・星・日の順に坂をのぼっていく。部屋の壁（小さく映す）と、近くで見る画面の両方で使う。

const INK := Color("3a2a1c")
const BASE := Color("b9976a")
const TINTS: Array[Color] = [Color("8fb7ff"), Color("ffe27a"), Color("ff9a5a"), Color("e8eef2")]   # 月・星・日・雲


func _draw() -> void:
	var s := size
	draw_rect(Rect2(Vector2.ZERO, s), BASE)
	# 漆喰のむら（位置から決まる。乱数は使わない）
	for i in 46:
		var p := Vector2(fposmod(sin(i * 12.99) * 437.5, 1.0), fposmod(sin(i * 78.23) * 245.3, 1.0)) * s
		draw_circle(p, s.y * (0.03 + 0.05 * fposmod(i * 0.37, 1.0)), Color(0.45, 0.33, 0.2, 0.10))
	draw_rect(Rect2(s * 0.02, s * 0.96), INK, false, s.y * 0.012)
	var steps: Array[Vector2] = []
	for i in 5:
		steps.append(Vector2(0.12 + 0.19 * i, 0.80 - 0.125 * i) * s)
	for i in 4:
		draw_line(steps[i], steps[i + 1], INK, s.y * 0.014, true)
	_man(steps[0] - Vector2(0, s.y * 0.02), s.y * 0.17)
	for i in 4:
		var c := steps[i + 1] - Vector2(0, s.y * 0.17)
		mark(self, EscapeLogic.CRYSTAL_ANSWER[i], c, s.y * 0.105)
		draw_circle(steps[i + 1], s.y * 0.02, INK)
	# 山の輪郭
	draw_polyline([Vector2(0.03, 0.93) * s, Vector2(0.3, 0.88) * s, Vector2(0.62, 0.92) * s, Vector2(0.97, 0.86) * s], Color(INK, 0.6), s.y * 0.01, true)


func _man(foot: Vector2, h: float) -> void:
	draw_circle(foot - Vector2(0, h * 0.82), h * 0.17, INK)
	for i in 5:
		draw_circle(foot - Vector2(h * (0.16 - 0.08 * i), h * (0.96 - 0.02 * absf(i - 2))), h * 0.07, INK)
	draw_circle(foot - Vector2(0, h * 0.42), h * 0.24, INK)
	draw_line(foot - Vector2(h * 0.1, h * 0.25), foot - Vector2(h * 0.14, 0), INK, h * 0.12)
	draw_line(foot - Vector2(-h * 0.1, h * 0.25), foot - Vector2(-h * 0.14, 0), INK, h * 0.12)
	draw_line(foot - Vector2(0, h * 0.5), foot + Vector2(h * 0.42, -h * 0.72), INK, h * 0.09)


## 印 1 つ（0 月、1 星、2 日、3 雲）。水晶の札にも同じ絵を使う。
static func mark(ci: CanvasItem, kind: int, c: Vector2, r: float) -> void:
	var col := TINTS[kind]
	match kind:
		0:
			var pts := PackedVector2Array()
			for i in 25:
				pts.append(c + Vector2.from_angle(lerpf(0.9273, TAU - 0.9273, i / 24.0)) * r)
			for i in range(1, 24):   # 欠けた側（右へ 0.42 ずらした半径 0.82 の円）
				pts.append(c + Vector2(r * 0.42, 0) + Vector2.from_angle(lerpf(TAU - 1.3495, 1.3495, i / 24.0)) * r * 0.82)
			_shape(ci, pts, col)
		1:
			var pts := PackedVector2Array()
			for i in 10:
				pts.append(c + Vector2.from_angle(-PI / 2 + TAU * i / 10.0) * r * (1.0 if i % 2 == 0 else 0.44))
			_shape(ci, pts, col)
		2:
			for i in 8:
				var d := Vector2.from_angle(TAU * i / 8.0)
				ci.draw_line(c + d * r * 0.72, c + d * r * 1.08, INK, r * 0.2, true)
			ci.draw_circle(c, r * 0.62, INK)
			ci.draw_circle(c, r * 0.52, col)
		3:
			for grow: float in [0.09, 0.0]:
				var k := INK if grow > 0.0 else col
				for b: Vector3 in [Vector3(-0.5, 0.15, 0.36), Vector3(0.0, -0.12, 0.5), Vector3(0.52, 0.16, 0.36)]:
					ci.draw_circle(c + Vector2(b.x, b.y) * r, (b.z + grow) * r, k)
				ci.draw_rect(Rect2(c + Vector2(-0.5, 0.15) * r, Vector2(1.02, 0.36 + grow) * r), k)


static func _shape(ci: CanvasItem, pts: PackedVector2Array, col: Color) -> void:
	ci.draw_colored_polygon(pts, col)
	pts.append(pts[0])
	ci.draw_polyline(pts, INK, 3.0, true)

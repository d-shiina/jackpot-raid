class_name FateGaugeFace
extends Control
## 魔力の計器の文字盤。魔力 1 つごとの結晶が輪に灯り、中央に数を出す。
## ManaDial3D が SubViewport に描いて、祭壇の右の円盤に貼る。値は FateGaugeHud が入れる。

const SIDE := 512.0
## 絵の座標（円盤の縁までの半径を 90 とする）から画素への倍率。
const SCALE := SIDE * 0.5 / 96.0
const R_GEM := 68.0

var snap: Dictionary = {"mana": 0, "max": 10, "cost": 6, "streak": 0, "ready": false, "active": false, "release_left": 0, "release_spins": 3}
var shown_mana := 0.0
## 魔力が飛んでいて、まだ表示を増やしていない。
var holding := false
var pulse := 0.0
var text := ""
var _time := 0.0


func _ready() -> void:
	size = Vector2(SIDE, SIDE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_time += delta
	pulse = move_toward(pulse, 0.0, delta * 2.2)
	queue_redraw()


func _draw() -> void:
	draw_set_transform(size * 0.5, 0.0, Vector2.ONE * SCALE)
	var c := Vector2.ZERO
	var n := int(snap.max)
	var active: bool = snap.active
	var full: bool = snap.ready and not holding
	var breathe := 0.5 + 0.5 * sin(_time * (1.2 if FxSettings.reduce_flashing else 2.4))
	var gold := GameTheme.GOLD
	var mana := GameTheme.MANA
	# 台座
	draw_circle(c, 88.0, Color(0.02, 0.07, 0.085, 0.93), true, -1.0, true)
	var glow := (0.35 + 0.35 * breathe) if full else (0.55 if active else 0.0)
	glow = maxf(glow, pulse * 0.8)
	if glow > 0.0:
		for i in 4:
			draw_arc(c, 90.0 + i * 3.0, 0.0, TAU, 72, Color(mana, glow * (0.34 - 0.07 * i)), 5.0, true)
	draw_arc(c, 88.0, 0.0, TAU, 72, gold.darkened(0.15), 3.0, true)
	draw_arc(c, 82.0, 0.0, TAU, 72, Color(gold, 0.45), 1.2, true)
	draw_arc(c, 50.0, 0.0, TAU, 60, Color(gold, 0.65), 1.6, true)
	# 外周の目盛り（ゆっくり回る。解放中は速く）
	var spin := _time * (0.9 if active else 0.12)
	for i in 40:
		var a := spin + TAU * i / 40.0
		var d := Vector2.from_angle(a)
		draw_line(c + d * 82.0, c + d * (86.0 if i % 4 else 78.0), Color(gold, 0.55), 1.2, true)
	# 結晶
	for i in n:
		var a := -PI * 0.5 + TAU * i / float(n)
		var lit := clampf(shown_mana - i, 0.0, 1.0)
		if active:
			lit = 1.0 if i < ceili(float(n) * int(snap.release_left) / maxf(int(snap.release_spins), 1.0)) else 0.0
		_crystal(c + Vector2.from_angle(a) * R_GEM * 0.98, a, lit, breathe if full or active else 0.0)
	# 運命解放に要る量の目印（その数めの結晶のすぐ先）
	if not active and int(snap.cost) < n:
		var m := Vector2.from_angle(-PI * 0.5 + TAU * (int(snap.cost) - 0.5) / float(n))
		draw_line(c + m * 53.0, c + m * 81.0, GameTheme.HILITE if full else gold, 3.0, true)
	# 中央: 二つの三角（六芒星）。魔力が溜まるほど明るい。上に数を重ねるので薄めに描く
	var fill := 1.0 if active else clampf(shown_mana / maxf(n, 1.0), 0.0, 1.0)
	var star := Color(gold.lerp(GameTheme.HILITE, fill), 0.22 + 0.3 * fill)
	for k in 2:
		var pts := PackedVector2Array()
		for i in 4:
			pts.append(c + Vector2.from_angle(-spin * 0.7 + PI * k / 3.0 + TAU * i / 3.0 - PI * 0.5) * 42.0)
		draw_polyline(pts, star, 1.8, true)
	draw_circle(c, 40.0, Color(mana, 0.05 + 0.22 * fill + 0.3 * pulse), true, -1.0, true)
	draw_set_transform(size * 0.5)
	var serif := GameTheme.serif()
	OrnateDraw.text(self, GameTheme.sans(true), Vector2(-0.5 * GameTheme.sans(true).get_string_size("魔力", HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x, -44.0), "魔力", 40, GameTheme.MANA)
	OrnateDraw.text(self, serif, Vector2(-0.5 * serif.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 88).x, 40.0), text, 88, GameTheme.HILITE if active or full else GameTheme.TEXT)


func _crystal(at: Vector2, angle: float, lit: float, breathe: float) -> void:
	var u := Vector2.from_angle(angle)
	var v := u.orthogonal()
	var body := PackedVector2Array([at + u * 12.0, at + v * 7.0, at - u * 12.0, at - v * 7.0])
	draw_colored_polygon(body, Color(0.07, 0.17, 0.19, 0.95).lerp(Color(GameTheme.MANA).lerp(Color.WHITE, 0.18 * breathe), lit))
	if lit > 0.02:
		draw_colored_polygon(PackedVector2Array([at + u * 12.0, at + v * 7.0, at]), Color(1, 1, 1, 0.38 * lit))
	body.append(body[0])
	draw_polyline(body, GameTheme.GOLD.darkened(0.25).lerp(GameTheme.HILITE, lit), 1.6, true)

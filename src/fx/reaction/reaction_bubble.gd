class_name ReactionBubble
extends Control
## 漫画の吹き出し 1 つ。形と仮面を描くだけで、だれのどこに出すかは ReactionBubbles が決める。
## 原点が吹き出しの中心。目押しの邪魔をしないよう、出たあとは動かさない。

const PAPER := Color(0.93, 0.88, 0.77)
const LINE := Color(0.17, 0.12, 0.09)
const BRASS := Color(0.66, 0.48, 0.22)
## リールの帯と同じ紙。
const PAPER_TEX: Texture2D = preload("res://assets/art/textures/reel_paper.png")
const POINTS := 72
## 仮面の半径（font_size に対する割合）。
const FACE := 0.88
## 途中で顔が変わるまでの秒。
const THEN_AT := 0.8

var cue: ReactionCue
## しゃべっている人（0 = 主人公、1〜 = 仲間、−1〜 = 敵）。
var member := 0
var age := 0.0:
	set(v):
		if cue != null and cue.then != &"" and age < THEN_AT and v >= THEN_AT:
			queue_redraw()
		age = v
## 消え始める時刻（age）。
var until := 1.0
## 吹き出しを頭のどちら側へ出すか（頭からの向き）。出した瞬間に決めて、途中で変えない。
var side := Vector2.ZERO
## 顔を横に付ける（頭が画面の外にあるとき）。
var face: Texture2D
var font_size := 40:
	set(v):
		if v != font_size:
			font_size = v
			_measure()
## しっぽの先（この部品の座標）。
var tip := Vector2.ZERO:
	set(v):
		if not v.is_equal_approx(tip):
			tip = v
			queue_redraw()
## 本体の半分の大きさ。
var half := Vector2(60, 40)



func setup(p_cue: ReactionCue, p_member: int) -> void:
	cue = p_cue
	member = p_member
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_measure()


func _measure() -> void:
	var pad: Vector2 = Vector2(0.32, 0.17) if cue.shape == ReactionCue.Shape.TALK else Vector2(0.36, 0.29)
	half = (Vector2(FACE, FACE * 0.95) + pad) * font_size
	queue_redraw()


## 飛び出した部分（とげ・顔）まで含めた、中心からの広がり。
func extent() -> Vector2:
	return half * (1.16 if cue.shape == ReactionCue.Shape.SHOUT else 1.05)


## 顔の丸の半径。
func face_radius() -> float:
	return font_size * 0.64


func _outline() -> PackedVector2Array:
	var out := PackedVector2Array()
	var toward := (tip / half).angle()   # 楕円の上での、しっぽの向き
	var tail_at := posmod(roundi(toward / TAU * POINTS), POINTS)
	var reach := (tip / half).length()
	var spikes := 12
	for i in POINTS:
		var a := TAU * i / POINTS
		var r := 1.0
		match cue.shape:
			ReactionCue.Shape.SHOUT:
				var t := absf(fposmod(a / TAU * spikes, 1.0) * 2.0 - 1.0)   # 1 = とげの先
				r = lerpf(0.86, 1.10 + 0.06 * sin(i * 2.4), t * t)
			ReactionCue.Shape.MUTTER:
				r = 0.94 + 0.08 * absf(sin(a * 4.5))
			_:
				var c := pow(pow(absf(cos(a)), 2.6) + pow(absf(sin(a)), 2.6), -1.0 / 2.6)   # 角の丸い四角に近い楕円
				r = c * 0.97
		var gap := posmod(i - tail_at + POINTS / 2, POINTS) - POINTS / 2
		if cue.shape != ReactionCue.Shape.MUTTER and reach > 1.15 and absi(gap) <= 2:
			if gap == 0:
				out.append(tip)
				continue
			if absi(gap) == 1:
				continue
		out.append(Vector2(cos(a), sin(a)) * half * r)
	return out


func _draw() -> void:
	var edge := maxf(font_size * 0.06, 2.0)
	if face != null:
		_draw_face(edge)
	if cue.shape == ReactionCue.Shape.MUTTER:   # 小声のしっぽは、小さな丸の並び
		for k: float in [0.42, 0.80]:
			var from := tip.normalized() * half * 1.05
			var at := from.lerp(tip, k)
			var r := font_size * lerpf(0.26, 0.10, k)
			draw_circle(at, r + edge * 1.5, LINE, true, -1.0, true)
			draw_circle(at, r + edge, BRASS, true, -1.0, true)
			draw_circle(at, r, PAPER, true, -1.0, true)
	var pts := _outline()
	var shadow := PackedVector2Array()
	for v in pts:
		shadow.append(v + Vector2(edge, edge * 1.6))
	draw_colored_polygon(shadow, Color(0.0, 0.02, 0.03, 0.35))
	var uvs := PackedVector2Array()
	for v in pts:
		uvs.append(Vector2(0.5, 0.5) + v / (font_size * 6.0))
	draw_colored_polygon(pts, Color.WHITE, uvs, PAPER_TEX)
	pts.append(pts[0])
	pts.append(pts[1])
	draw_polyline(pts, LINE, edge * 1.9, true)   # こげ茶の縁に、真鍮の細い線を重ねる
	draw_polyline(pts, BRASS, edge * 0.8, true)
	ReactionFace.draw(self, cue.then if cue.then != &"" and age >= THEN_AT else cue.face, Vector2.ZERO, FACE * font_size)


func _draw_face(edge: float) -> void:
	var r := face_radius()
	var at := tip
	draw_circle(at, r + edge, GameTheme.GOLD, true, -1.0, true)
	draw_circle(at, r, GameTheme.PANEL, true, -1.0, true)
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 40:
		var d := Vector2.from_angle(TAU * i / 40.0)
		pts.append(at + d * r)
		uvs.append(Vector2(0.5, 0.5) + d * 0.5)
	draw_colored_polygon(pts, Color.WHITE, uvs, face)

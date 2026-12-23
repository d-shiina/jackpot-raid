class_name ReactionBubble
extends Control
## 漫画の吹き出し 1 つ。形と記号を描くだけで、だれのどこに出すかは ReactionBubbles が決める。
## 原点が吹き出しの中心。目押しの邪魔をしないよう、出たあとは動かさない。

const PAPER := Color(0.97, 0.95, 0.89)
const LINE := Color(0.10, 0.09, 0.11)
const HOT := Color(0.74, 0.11, 0.09)
const POINTS := 72
## 顔マークの半径と、記号との間（文字の大きさに対する割合）。
const FACE := 0.56
const GAP := 0.14

var cue: ReactionCue
## しゃべっている人（0 = 主人公、1〜 = 仲間、−1〜 = 敵）。
var member := 0
var age := 0.0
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

var _text_size := Vector2.ZERO


func setup(p_cue: ReactionCue, p_member: int) -> void:
	cue = p_cue
	member = p_member
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_measure()


func _measure() -> void:
	_text_size = GameTheme.sans(true).get_string_size(cue.mark, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var pad: Vector2 = Vector2(0.45, 0.24) if cue.shape == ReactionCue.Shape.TALK else Vector2(0.50, 0.40)
	var wide := _text_size.x
	if cue.face != &"":
		wide += FACE * 2.0 * font_size + (GAP * font_size if cue.mark != "" else 0.0)
	half = Vector2(maxf(wide * 0.5, font_size * 0.35), font_size * (FACE if cue.face != &"" else 0.40)) + pad * font_size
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
	var spikes := 12 if cue.mark.length() <= 3 else 16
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
			draw_circle(at, r + edge, LINE, true, -1.0, true)
			draw_circle(at, r, PAPER, true, -1.0, true)
	var pts := _outline()
	var shadow := PackedVector2Array()
	for v in pts:
		shadow.append(v + Vector2(edge, edge * 1.6))
	draw_colored_polygon(shadow, Color(0.0, 0.02, 0.03, 0.35))
	draw_colored_polygon(pts, PAPER)
	pts.append(pts[0])
	pts.append(pts[1])
	draw_polyline(pts, LINE, edge, true)
	var font := GameTheme.sans(true)
	var left := -_text_size.x * 0.5
	if cue.face != &"":
		var r := FACE * font_size
		left += r + GAP * font_size * 0.5
		ReactionFace.draw(self, cue.face, Vector2(left - r - GAP * font_size if cue.mark != "" else 0.0, 0.0), r)
	var base := Vector2(left, (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5)
	if cue.mark == "...":   # 点だけだと下に寄って見えるので、真ん中へ上げる
		base.y -= font_size * 0.28
	draw_string(font, base, cue.mark, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, HOT if cue.hot else LINE)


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

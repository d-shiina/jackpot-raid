class_name OrnateDraw
extends RefCounted
## 戦闘の画面に重ねる小さな表示の共通の枠と文字。後ろの戦闘が透けて見えるように、薄い地に細い金の線だけを引く。

const BACK := Color(0.015, 0.045, 0.055, 0.60)


## 薄い地 + 金の細い枠 + 四隅の飾り。
static func frame(ci: CanvasItem, r: Rect2, alpha: float = 1.0) -> void:
	var gold := Color(GameTheme.GOLD, 0.85 * alpha)
	ci.draw_rect(r, Color(BACK, BACK.a * alpha))
	ci.draw_rect(r, Color(gold, 0.55 * alpha), false, 1.5)
	var c := 16.0
	for sx: float in [0.0, 1.0]:
		for sy: float in [0.0, 1.0]:
			var p := r.position + r.size * Vector2(sx, sy)
			var d := Vector2(1.0 - 2.0 * sx, 1.0 - 2.0 * sy)
			# 角を斜めに落とした金具と、小さな宝石
			ci.draw_polyline(PackedVector2Array([p + d * Vector2(0, c * 1.7), p + d * Vector2(0, c * 0.4), p + d * Vector2(c * 0.4, 0), p + d * Vector2(c * 1.7, 0)]), gold, 3.0, true)
			ci.draw_line(p + d * Vector2(5, c * 0.9), p + d * Vector2(c * 0.9, 5), Color(gold, 0.6 * alpha), 1.5, true)
	diamond(ci, r.position + Vector2(r.size.x * 0.5, 0), 6.0, gold)
	diamond(ci, r.position + Vector2(r.size.x * 0.5, 0), 3.0, Color(GameTheme.MANA, alpha))


static func diamond(ci: CanvasItem, c: Vector2, r: float, color: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), color)


## 見出しと、その下の細い線。
static func heading(ci: CanvasItem, r: Rect2, title: String) -> void:
	var f := GameTheme.serif()
	var w := f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	text(ci, f, Vector2(r.get_center().x - w * 0.5, r.position.y + 31), title, 24, GameTheme.GOLD.lightened(0.15))
	var y := r.position.y + 42.0
	for s: float in [-1.0, 1.0]:
		ci.draw_line(Vector2(r.get_center().x + 8 * s, y), Vector2(r.get_center().x + (r.size.x * 0.5 - 16) * s, y), Color(GameTheme.GOLD, 0.45), 1.2, true)
	diamond(ci, Vector2(r.get_center().x, y), 3.5, GameTheme.GOLD)


static func text(ci: CanvasItem, font: Font, at: Vector2, s: String, font_size: int, color: Color) -> void:
	ci.draw_string_outline(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, Color(0.02, 0.05, 0.06, 0.9 * color.a))
	ci.draw_string(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## 右端をそろえて書く。
static func text_right(ci: CanvasItem, font: Font, at: Vector2, s: String, font_size: int, color: Color) -> void:
	text(ci, font, at - Vector2(font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x, 0), s, font_size, color)


## 幅に収まる文字の大きさ。
static func fit(font: Font, s: String, font_size: int, width: float) -> int:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	return font_size if w <= width else maxi(int(font_size * width / w), 15)

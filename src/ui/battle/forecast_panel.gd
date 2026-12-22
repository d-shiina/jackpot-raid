class_name ForecastPanel
extends Control
## 筐体の右の石板に出す「まとめ」。貯めた役の合計（組み合わせ込み）と、成立中の組み合わせ、敵の行動で受ける見込み。
## 数字は SlotGame.stock_preview()（本番と同じ計算を写しで行ったもの）。

signal redraw_needed

var _p := {}
var _hp := 0
var _pop := 0.0
var _combo_count := 0
var _icons := {&"sword": preload("res://assets/art/symbols/sword.png"), &"shield": preload("res://assets/art/symbols/shield.png"), &"heart": preload("res://assets/art/symbols/heart.png")}


func sync(preview: Dictionary, battle: Battle) -> void:
	_p = preview
	_hp = battle.player_hp
	var n: int = (preview.combos as Array).size()
	if n > _combo_count:
		var tw := create_tween().set_ignore_time_scale(true)
		tw.tween_method(func(v: float) -> void:
			_pop = v
			_refresh(), 1.0, 0.0, 0.5)
	_combo_count = n
	_refresh()


func _refresh() -> void:
	queue_redraw()
	redraw_needed.emit()


func _draw() -> void:
	var serif := GameTheme.serif()
	var sans := GameTheme.sans(true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.035, 0.085, 0.095))
	_center(serif, "まとめ", 62, 42, GameTheme.GOLD)
	if _p.is_empty():
		return
	var y := 140.0
	for row: Array in [[&"sword", "攻撃", _p.damage, Color(1.0, 0.62, 0.52)], [&"shield", "ブロック", _p.block, Color(0.62, 0.82, 1.0)], [&"heart", "回復", _p.heal, Color(1.0, 0.70, 0.76)]]:
		var on: bool = int(row[2]) > 0
		draw_circle(Vector2(43, y - 13), 29, Color(0.90, 0.84, 0.68, 1.0 if on else 0.30))
		draw_texture_rect(_icons[row[0]], Rect2(16, y - 40, 54, 54), false, Color(1, 1, 1, 1.0 if on else 0.45))
		_text(sans, Vector2(82, y), row[1], 30, Color(GameTheme.SUB, 1.0 if on else 0.5))
		var v := str(row[2])
		_text(sans, Vector2(size.x - 18 - sans.get_string_size(v, HORIZONTAL_ALIGNMENT_LEFT, -1, 46).x, y + 4), v, 46, row[3] if on else Color(GameTheme.SUB, 0.45))
		y += 68.0
	if _p.kills:
		_center(serif, "撃破できる", y + 2, 40, GameTheme.HILITE)
	else:
		var inc: Dictionary = _p.incoming
		var d := int(inc.damage)
		_center(sans, "敵の攻撃で受ける", y - 8, 28, GameTheme.SUB)
		_center(sans, "%d" % d if d > 0 else "なし", y + 40, 44, (GameTheme.BAD if d * 3 >= _hp else GameTheme.TEXT) if d > 0 else GameTheme.GOOD)
	y += 74.0
	draw_line(Vector2(24, y), Vector2(size.x - 24, y), Color(GameTheme.GOLD, 0.5), 3.0)
	y += 46.0
	_center(serif, "組み合わせ", y, 32, GameTheme.GOLD)
	y += 14.0
	var combos: Array = _p.combos
	if combos.is_empty():
		_center(sans, "まだなし", y + 44, 30, Color(GameTheme.SUB, 0.55))
		return
	for i in mini(combos.size(), 4):
		var c: Dictionary = combos[i]
		var r := Rect2(14, y + i * 70.0, size.x - 28, 60)
		draw_rect(r, Color(0.36, 0.27, 0.09).lerp(Color(1.0, 0.86, 0.45), 0.6 * _pop))
		draw_rect(r, GameTheme.GOLD, false, 3.0)
		var t: String = c.label
		if c.role != &"":
			t += "・" + str(SpinAction.NAMES.get(c.role, ""))
		_center(sans, t, r.position.y + 42, 32 if t.length() < 9 else 27, GameTheme.HILITE)


func _center(font: Font, text: String, y: float, font_size: int, color: Color) -> void:
	_text(font, Vector2((size.x - font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x) * 0.5, y), text, font_size, color)


func _text(font: Font, at: Vector2, text: String, font_size: int, color: Color) -> void:
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 8, Color(0.02, 0.05, 0.06))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

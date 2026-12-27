class_name ForecastPanel
extends Control
## 画面の右上に出す「まとめ」。貯めた役の合計（組み合わせ込み）と、成立中の組み合わせ、敵の行動で受ける見込み。
## 数字は SlotGame.stock_preview()（本番と同じ計算を写しで行ったもの）。

const WIDTH := 300.0
const ROW := 44.0

var _p := {}
var _hp := 0
var _pop := 0.0
var _combo_count := 0
var _icons := {&"sword": preload("res://assets/symbols/sword.png"), &"shield": preload("res://assets/art/symbols/shield.png"), &"heart": preload("res://assets/art/symbols/heart.png")}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_refresh()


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
	var n := (_p.get("combos", []) as Array).size()
	var right := position.x + size.x
	size = Vector2(WIDTH, 52.0 + ROW * 4.0 + 12.0 + mini(n, 4) * 34.0)
	if is_inside_tree():
		position.x = right - size.x
	queue_redraw()


func _draw() -> void:
	var serif := GameTheme.serif()
	var sans := GameTheme.sans(true)
	var full := Rect2(Vector2.ZERO, size)
	OrnateDraw.frame(self, full)
	OrnateDraw.heading(self, full, "まとめ")
	if _p.is_empty():
		return
	var y := 52.0
	for row: Array in [[&"sword", "攻撃", _p.damage, Color(1.0, 0.62, 0.52)], [&"shield", "防御", _p.block, Color(0.62, 0.82, 1.0)], [&"heart", "回復", _p.heal, Color(1.0, 0.70, 0.76)]]:
		var on: bool = int(row[2]) > 0
		var c := Vector2(34, y + ROW * 0.5)
		draw_circle(c, 17, Color(0.90, 0.84, 0.68, 1.0 if on else 0.40), true, -1.0, true)
		draw_arc(c, 17, 0, TAU, 32, Color(GameTheme.GOLD, 1.0 if on else 0.5), 1.8, true)
		draw_texture_rect(_icons[row[0]], Rect2(c - Vector2(16, 16), Vector2(32, 32)), false, Color(1, 1, 1, 1.0 if on else 0.5))
		OrnateDraw.text(self, sans, Vector2(62, c.y + 8), row[1], 21, Color(GameTheme.TEXT, 1.0 if on else 0.6))
		OrnateDraw.text_right(self, sans, Vector2(size.x - 18, c.y + 10), str(row[2]), 28, row[3] if on else Color(GameTheme.SUB, 0.6))
		if row[0] == &"sword" and int(_p.get("bite", 0)) > 0:   # 血族: 攻撃のうち、ハートの牙のぶん
			OrnateDraw.text_right(self, sans, Vector2(size.x - 74, c.y + 8), "牙 %d" % _p.bite, 18, Color(1.0, 0.36, 0.40))
		y += ROW
	draw_line(Vector2(16, y + 1), Vector2(size.x - 16, y + 1), Color(GameTheme.GOLD, 0.45), 1.2)
	var base := y + ROW * 0.5 + 9.0
	if _p.kills:
		var w := serif.get_string_size("撃破できる", HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
		OrnateDraw.text(self, serif, Vector2((size.x - w) * 0.5, base + 1), "撃破できる", 26, GameTheme.HILITE)
	else:
		var d := int((_p.incoming as Dictionary).damage)
		OrnateDraw.text(self, sans, Vector2(18, base), "予想被ダメージ", 20, GameTheme.SUB)
		OrnateDraw.text_right(self, sans, Vector2(size.x - 18, base + 1), "%d" % d if d > 0 else "なし", 26, (GameTheme.BAD if d * 3 >= _hp else GameTheme.TEXT) if d > 0 else GameTheme.GOOD)
	y += ROW + 6.0
	var combos: Array = _p.combos
	for i in mini(combos.size(), 4):
		var c: Dictionary = combos[i]
		var r := Rect2(12, y + i * 34.0, size.x - 24, 29)
		draw_rect(r, Color(0.36, 0.27, 0.09, 0.8).lerp(Color(1.0, 0.86, 0.45), 0.6 * _pop))
		draw_rect(r, Color(GameTheme.GOLD, 0.8), false, 1.2)
		var t: String = c.label
		if c.role != &"":
			t += "・" + str(SpinAction.NAMES.get(c.role, ""))
		var fs := OrnateDraw.fit(sans, t, 19, r.size.x - 16)
		var w := sans.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		OrnateDraw.text(self, sans, Vector2((size.x - w) * 0.5, r.position.y + 21), t, fs, GameTheme.HILITE)

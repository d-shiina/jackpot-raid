class_name StockPanel
extends Control
## 筐体の左の石板に出す「このターンの成立役」。3 スピンぶんの札を縦に並べる。描くだけで、中身は SlotGame.stock のもの。

signal redraw_needed

const CATEGORY_COLOR := {&"attack": Color(1.0, 0.52, 0.42), &"bonus": Color(1.0, 0.80, 0.34), &"guard": Color(0.52, 0.76, 1.0),
	&"heal": Color(1.0, 0.62, 0.70), &"boost": Color(0.42, 0.95, 0.86)}

var atlas: SymbolAtlas
var symbol_set: SymbolSet
## 回転の数（通常 3。レリックや妨害で変わる）。
var total := 3
## { action: SpinAction, text: 効果の短い文, color }
var entries: Array[Dictionary] = []
## いま回せる・回っている札の番号（0 始まり）。無ければ -1。
var current := 0

var _pop := {}
var _glow := 0.0
var _flash := 0.0


func clear(p_total: int) -> void:
	total = maxi(p_total, 1)
	entries.clear()
	current = 0
	_refresh()


## 1 スピンの成立結果を札にする。events はその役だけで見込める効果（TurnActionBuffer.preview_action）。
func push(action: SpinAction, events: Array) -> void:
	var s := TurnActionBuffer.summarize(events)
	var parts := PackedStringArray()
	if s.damage > 0: parts.append("攻撃 %d" % s.damage)
	if s.block > 0: parts.append("ブロック +%d" % s.block)
	if s.heal > 0: parts.append("回復 +%d" % s.heal)
	if s.gem > 0: parts.append("攻撃力アップ")
	var color := GameTheme.SUB
	if not action.wins.is_empty():
		color = CATEGORY_COLOR.get(SpinAction.category(action.wins[0].symbol), GameTheme.HILITE)
	entries.append({"action": action, "text": "　".join(parts), "color": color})
	total = maxi(total, entries.size())
	current = entries.size() if entries.size() < total else -1
	var i := entries.size() - 1
	_pop[i] = 1.0
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_method(func(v: float) -> void:
		_pop[i] = v
		_refresh(), 1.0, 0.0, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## 全部の札を光らせる（ターンの終わり、エネルギーになって飛び出す直前）。
func flash(duration: float) -> void:
	current = -1
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_method(func(v: float) -> void:
		_flash = v
		_refresh(), 0.0, 1.0, duration * 0.45)
	tw.tween_method(func(v: float) -> void:
		_flash = v
		_refresh(), 1.0, 0.25, duration * 0.55)


func end_flash() -> void:
	_flash = 0.0
	_refresh()


## 札の中心（このパネルの中の割合 0..1）。
func slot_uv(i: int) -> Vector2:
	var r := _slot_rect(i)
	return r.get_center() / size


func _refresh() -> void:
	queue_redraw()
	redraw_needed.emit()


func _slot_rect(i: int) -> Rect2:
	var top := 96.0
	var gap := 18.0
	var n := maxi(total, 3)
	var h := (size.y - top - 20.0 - gap * (n - 1)) / n
	return Rect2(22, top + i * (h + gap), size.x - 44, h)


func _draw() -> void:
	var serif := GameTheme.serif()
	var sans := GameTheme.sans(true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.035, 0.085, 0.095))
	_center(serif, "このターンの役", 62, 42, GameTheme.GOLD)
	for i in total:
		var r := _slot_rect(i)
		var filled := i < entries.size()
		var e: Dictionary = entries[i] if filled else {}
		var pop: float = _pop.get(i, 0.0)
		var color: Color = e.color if filled else GameTheme.MANA
		var hit: bool = filled and not (e.action as SpinAction).is_miss()
		draw_rect(r, Color(0.07, 0.17, 0.19) if filled else Color(0.045, 0.11, 0.12))
		if hit:
			draw_rect(r, Color(color, 0.13 + 0.45 * pop + 0.45 * _flash))
		var edge := Color(0.42, 0.40, 0.30)
		if i == current:
			edge = GameTheme.MANA
		elif hit:
			edge = color
		draw_rect(r, edge, false, 6.0 if (i == current or hit) else 3.0)
		var num := "%d" % (i + 1)
		_text(serif, r.position + Vector2(18, 50), num, 46, edge.lightened(0.25))
		if not filled:
			_center(sans, "この回転" if i == current else "―", r.get_center().y + 16, 38, Color(GameTheme.MANA, 0.9) if i == current else Color(GameTheme.SUB, 0.45))
			continue
		var a: SpinAction = e.action
		if not hit:
			_center(sans, "防御の構え" if a.guard_spin else "ハズレ", r.get_center().y + (0.0 if e.text != "" else 16.0), 40, Color(0.52, 0.76, 1.0) if a.guard_spin else Color(GameTheme.SUB, 0.75))
		else:
			var roles := a.roles()
			var n := mini(roles.size(), 3)
			var s := minf(r.size.y - 78.0, 128.0) * (1.0 + 0.18 * pop)
			var lines := {}
			for w in a.wins:
				lines[w.symbol] = int(lines.get(w.symbol, 0)) + 1
			for k in n:
				var c := Vector2(size.x * 0.5 + (k - (n - 1) * 0.5) * 128.0 + 14.0, r.position.y + 14.0 + (r.size.y - 78.0) * 0.5)
				_symbol(roles[k], Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)))
				if lines[roles[k]] > 1:
					_text(sans, c + Vector2(26, 50), "×%d" % lines[roles[k]], 38, GameTheme.HILITE)
			if a.grade_name == "PERFECT" or a.grade_name == "GREAT":
				var gw := sans.get_string_size(a.grade_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
				_text(sans, Vector2(r.end.x - gw - 14, r.position.y + 32), a.grade_name, 24, GameTheme.HILITE if a.grade_name == "PERFECT" else GameTheme.MANA)
		if e.text != "":
			_center(sans, e.text, r.end.y - 20, 40 if str(e.text).length() < 13 else 32, Color.WHITE.lerp(color, 0.25))


func _symbol(role: StringName, r: Rect2) -> void:
	var idx := maxi(symbol_set.index_of(role), 0)
	var cell := Vector2(SymbolAtlas.CELL, SymbolAtlas.CELL)
	# リールの紙の色を敷いて、濃い色の絵柄でも読めるようにする
	draw_circle(r.get_center(), r.size.x * 0.54, Color(0.90, 0.84, 0.68))
	draw_arc(r.get_center(), r.size.x * 0.54, 0, TAU, 40, GameTheme.GOLD, 4.0)
	draw_texture_rect_region(atlas.texture, r.grow(-6), Rect2(Vector2(idx % atlas.grid.x, idx / atlas.grid.x) * cell, cell))


func _center(font: Font, text: String, y: float, font_size: int, color: Color) -> void:
	_text(font, Vector2((size.x - font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x) * 0.5, y), text, font_size, color)


func _text(font: Font, at: Vector2, text: String, font_size: int, color: Color) -> void:
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 8, Color(0.02, 0.05, 0.06))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

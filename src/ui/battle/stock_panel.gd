class_name StockPanel
extends Control
## 画面の左上に出す「このターンの役」。回転ごとの札を縦に並べる。描くだけで、中身は SlotGame.stock のもの。

const WIDTH := 300.0
const TOP := 52.0
const ROW := 54.0
const GAP := 6.0
## 一度に見せる札の数。RUSH の回転も貯めるとき（協力）は、新しいほうだけを残して送る。
const SHOWN := 6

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

## 札の並びの下に出す短い文（ターン数・残り回転）。
var footer := "":
	set(v):
		if footer != v:
			footer = v
			_refresh()

## 空いた札に出す「次の狙い」。[{ step: タグ, label, more: 続きのタグ, color }]
var _guide: Array[Dictionary] = []
## タグを代表する絵柄（種類で指定された狙い）。
const TAG_ROLE := {&"attack": &"sword", &"guard": &"shield", &"heal": &"heart", &"boost": &"gem"}
const TAG_ROLES := {&"attack": [&"sword", &"bolt", &"skull"], &"guard": [&"shield"], &"heal": [&"heart"], &"boost": [&"gem"]}

var _pop := {}
var _glow := 0.0
var _flash := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_refresh()


func clear(p_total: int) -> void:
	total = maxi(p_total, 1)
	entries.clear()
	current = 0
	_refresh()


## 完成させられる組み合わせ（TurnRules.guide）から、次の狙いを最大 3 つ選ぶ。次に狙う役が同じものは 1 つにまとめる。
func set_guide(list: Array[Dictionary]) -> void:
	var out: Array[Dictionary] = []
	var seen := {}
	for g in list:
		var step: StringName = g.steps[0]
		if step == &"miss" or seen.has(step) or (not g.finisher and g.steps.size() > 1):
			continue
		seen[step] = true
		var role: StringName = TAG_ROLE.get(step, step)
		out.append({"step": step, "role": role, "label": g.label, "more": g.steps.slice(1), "color": CATEGORY_COLOR.get(SpinAction.category(role), GameTheme.HILITE), "finisher": g.finisher})
		if out.size() == 3:
			break
	if out != _guide:
		_guide = out
		_refresh()


## 刻印の一覧で印を付ける絵柄 { 役: 色 }（締めの一撃に進むものだけ）。
func hinted_roles() -> Dictionary:
	var out := {}
	for g in _guide:
		if g.finisher:
			for r: StringName in TAG_ROLES.get(g.step, [g.step]):
				out[r] = g.color
	return out


## 次の狙いの札: 絵柄と、完成する組み合わせの名前。
func _draw_guide(r: Rect2) -> void:
	var sans := GameTheme.sans(true)
	var w := (r.size.x - 46.0) / 3.0
	for k in _guide.size():
		var g := _guide[k]
		var x := r.position.x + 46.0 + w * k
		var s := 28.0
		var c := Vector2(x + w * 0.5, r.position.y + 17.0)
		_symbol(g.role, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)))
		if (g.more as Array).size() > 0:   # まだ続きがある
			OrnateDraw.text(self, sans, c + Vector2(s * 0.5 + 2.0, 6.0), "＋", 15, GameTheme.SUB)
		var fs := OrnateDraw.fit(sans, g.label, 16, w - 4.0)
		var tw := sans.get_string_size(g.label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		OrnateDraw.text(self, sans, Vector2(x + (w - tw) * 0.5, r.end.y - 6.0), g.label, fs, GameTheme.HILITE if g.finisher else GameTheme.TEXT)


## 1 スピンの成立結果を札にする。events はその役だけで見込める効果（TurnActionBuffer.preview_action）。
func push(action: SpinAction, events: Array) -> void:
	var s := TurnActionBuffer.summarize(events)
	var parts := PackedStringArray()
	if s.damage > 0: parts.append("攻撃 %d" % s.damage)
	if s.block > 0: parts.append("ブロック +%d" % s.block)
	if s.heal > 0: parts.append("回復 +%d" % s.heal)
	if s.gem > 0: parts.append("攻撃力アップ")
	var color := GameTheme.SUB
	if not action.is_miss():
		color = CATEGORY_COLOR.get(SpinAction.category(action.lead_role()), GameTheme.HILITE)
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


## いま見せているいちばん上の札。
func _first() -> int:
	return maxi(mini(entries.size() + (1 if current >= 0 else 0), total) - SHOWN, 0)


## 札の中心（このパネルの中の割合 0..1）。
func slot_uv(i: int) -> Vector2:
	var r := _slot_rect(i)
	return r.get_center() / size


func _refresh() -> void:
	size = Vector2(WIDTH, TOP + clampi(total, 3, SHOWN) * (ROW + GAP) + (34.0 if footer != "" else 6.0))
	queue_redraw()


func _slot_rect(i: int) -> Rect2:
	return Rect2(12, TOP + clampi(i - _first(), 0, SHOWN - 1) * (ROW + GAP), WIDTH - 24, ROW)


func _draw() -> void:
	var serif := GameTheme.serif()
	var sans := GameTheme.sans(true)
	var full := Rect2(Vector2.ZERO, size)
	OrnateDraw.frame(self, full)
	OrnateDraw.heading(self, full, "このターンの役")
	if footer != "":
		var w := sans.get_string_size(footer, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
		OrnateDraw.text(self, sans, Vector2((size.x - w) * 0.5, size.y - 12), footer, 19, GameTheme.SUB)
	for i in range(_first(), mini(total, _first() + SHOWN)):
		var r := _slot_rect(i)
		var filled := i < entries.size()
		var e: Dictionary = entries[i] if filled else {}
		var pop: float = _pop.get(i, 0.0)
		var color: Color = e.color if filled else GameTheme.MANA
		var hit: bool = filled and not (e.action as SpinAction).is_miss()
		var edge := Color(0.52, 0.48, 0.34)
		if i == current:
			edge = GameTheme.MANA
		elif hit:
			edge = color
		draw_rect(r, Color(0.05, 0.13, 0.15, 0.55 if filled or i == current else 0.30))
		if hit:
			draw_rect(r, Color(color, 0.10 + 0.45 * pop + 0.45 * _flash))
		if i == current:
			draw_rect(r, Color(GameTheme.MANA, 0.75), false, 1.5)
		else:
			draw_line(Vector2(r.position.x, r.end.y), r.end, Color(edge, 0.55), 1.2)
		_number(r.position + Vector2(24, ROW * 0.5), i + 1, edge)
		var y := r.get_center().y + 8.0
		if not filled and i == current and not _guide.is_empty():
			_draw_guide(r)
			continue
		if not filled:
			OrnateDraw.text(self, sans, Vector2(r.position.x + 58, y), "この回転" if i == current else "―", 21, Color(GameTheme.MANA, 0.95) if i == current else Color(GameTheme.SUB, 0.5))
			continue
		var a: SpinAction = e.action
		var x := r.position.x + 52.0
		if not hit:
			var s := "防御の構え" if a.guard_spin else "ハズレ"
			if e.text != "":
				s += "　" + str(e.text)
			OrnateDraw.text(self, sans, Vector2(x + 6, y), s, OrnateDraw.fit(sans, s, 21, r.end.x - x - 12), Color(0.52, 0.76, 1.0) if a.guard_spin else Color(GameTheme.SUB, 0.8))
			continue
		var roles := a.roles()
		var lines := {}
		for w in a.wins:
			lines[w.symbol] = int(lines.get(w.symbol, 0)) + 1
		for v: Dictionary in a.resonances:
			if not roles.has(v.symbol):
				roles.append(v.symbol)
			lines[v.symbol] = int(lines.get(v.symbol, 0)) + 1
		for k in mini(roles.size(), 3):
			var s := 42.0 * (1.0 + 0.18 * pop)
			var c := Vector2(x + 21.0, r.get_center().y)
			_symbol(roles[k], Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)))
			if lines[roles[k]] > 1:
				OrnateDraw.text(self, sans, c + Vector2(6, 22), "×%d" % lines[roles[k]], 17, GameTheme.HILITE)
			x += 46.0
		x += 6.0
		var graded: bool = a.grade_name == "PERFECT" or a.grade_name == "GREAT"
		if graded:
			OrnateDraw.text_right(self, sans, Vector2(r.end.x - 6, r.position.y + 17), a.grade_name, 15, GameTheme.HILITE if a.grade_name == "PERFECT" else GameTheme.MANA)
		if e.text != "":
			OrnateDraw.text(self, sans, Vector2(x, y + (6.0 if graded else 0.0)), e.text, OrnateDraw.fit(sans, e.text, 24, r.end.x - x - 6), Color.WHITE.lerp(color, 0.25))


## 六角の札に入った番号。
func _number(c: Vector2, n: int, color: Color) -> void:
	var pts := PackedVector2Array()
	for k in 7:
		pts.append(c + Vector2.from_angle(TAU * k / 6.0 - PI * 0.5) * 17.0)
	draw_colored_polygon(pts.slice(0, 6), Color(0.03, 0.09, 0.10, 0.9))
	draw_polyline(pts, Color(color, 0.9), 1.8, true)
	var f := GameTheme.serif()
	var s := str(n)
	OrnateDraw.text(self, f, c + Vector2(-f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x * 0.5, 7), s, 20, color.lightened(0.35))


func _symbol(role: StringName, r: Rect2) -> void:
	draw_symbol(self, atlas, symbol_set, role, r)


## 丸い札に入った図柄。
static func draw_symbol(ci: CanvasItem, p_atlas: SymbolAtlas, p_set: SymbolSet, role: StringName, r: Rect2) -> void:
	# リールの紙の色を敷いて、濃い色の絵柄でも読めるようにする
	ci.draw_circle(r.get_center(), r.size.x * 0.5, Color(0.90, 0.84, 0.68), true, -1.0, true)
	ci.draw_arc(r.get_center(), r.size.x * 0.5, 0, TAU, 40, GameTheme.GOLD, 2.0, true)
	draw_cell(ci, p_atlas, p_set, role, r.grow(-3))


## 図柄だけ（地なし）。
static func draw_cell(ci: CanvasItem, p_atlas: SymbolAtlas, p_set: SymbolSet, role: StringName, r: Rect2) -> void:
	var idx := maxi(p_set.index_of(role), 0)
	var cell := Vector2(SymbolAtlas.CELL, SymbolAtlas.CELL)
	ci.draw_texture_rect_region(p_atlas.texture, r, Rect2(Vector2(idx % p_atlas.grid.x, idx / p_atlas.grid.x) * cell, cell))

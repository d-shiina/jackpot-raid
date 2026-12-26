class_name TrialReels
extends Control
## 試し打ちの 3 本のリール（窓は本番と同じ、中央の 3 段と上下 0.5 コマ）。刻印した絵柄の見え方も本番に合わせる（回転中はほかの絵柄を暗くする）。
## 位置は本番と同じ ReelModel の式から取り、ここでは描くだけ。

signal stop_pressed(reel: int)

const GAP := 18.0
const ROWS := 4.0
## 回転中、刻印していない絵柄に掛ける色。
const DIM := Color(0.62, 0.62, 0.62)

var _trial: TrialPlay
var _marking: SymbolMarking
var _tex: Array = []          # リールごとのコマの画像
var _roles: Array = []
var _wins: Array = []
var _grades := ["", "", ""]
var _notes := ["", "", ""]    # 早い・遅い
var _t := 0.0
## 最後に描いた時刻。見えている位置で止めるために使う（本番の Cabinet3D.seen_usec と同じ考え方）。
var seen_usec := 0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


func setup(trial: TrialPlay, marking: SymbolMarking) -> void:
	_trial = trial
	_marking = marking
	_tex.clear()
	_roles.clear()
	var b := trial.game.build
	for r in b.reel_count():
		_tex.append(b.display_symbols(r).map(func(s: StringName) -> Texture2D: return SymbolThumb.of(b.catalog.get_symbol(s).texture)))
		_roles.append(trial.machine.config.strips[r].symbols)
	on_lever()


func on_lever() -> void:
	_wins = []
	_grades = ["", "", ""]
	_notes = ["", "", ""]


## aim: SlotGame.reel_aimed の情報。
func on_aimed(aim: Dictionary) -> void:
	_grades[aim.reel] = "%s　滑り %d" % [aim.grade_name, aim.slip]
	_notes[aim.reel] = AimFeedback.texts(AimFeedback.describe(aim), FxSettings.aim_detail)[0]


func on_result(r: Dictionary) -> void:
	_wins = r.wins
	_t = 0.0


func _process(delta: float) -> void:
	_t += delta
	if is_visible_in_tree():
		queue_redraw()


func _frame(r: int) -> Rect2:
	var w := (size.x - GAP * 2.0) / 3.0
	var h := minf(size.y - 90.0, w * 2.35)
	return Rect2(r * (w + GAP), (size.y - 80.0 - h) * 0.5, w, h)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		for r in 3:
			if _frame(r).has_point(event.position):
				accept_event()
				stop_pressed.emit(r)


func _draw() -> void:
	if _trial == null:
		return
	var now := Time.get_ticks_usec()
	seen_usec = now
	var font := GameTheme.sans(true)
	for r in 3:
		var f := _frame(r)
		var cell := f.size.y / ROWS
		draw_rect(f, Color("E9E2CF"))
		var pos := _trial.machine.reels[r].pos_mk_at(now) / float(ReelModel.MK)
		var n: int = _tex[r].size()
		var marks := _marking.glow_for(r, _trial.game.rules)
		var dim := _trial.is_spinning() and not marks.is_empty()
		var s := minf(cell * 0.86, f.size.x * 0.62)
		for k in range(floori(pos) - 2, floori(pos) + 4):
			var y := f.get_center().y - (k - pos) * cell
			var i := posmod(k, n)
			# 窓の外へはみ出す分は描かない
			var top := maxf(y - s * 0.5, f.position.y)
			var bottom := minf(y + s * 0.5, f.end.y)
			if bottom <= top:
				continue
			var src_h := float(SymbolThumb.SIZE)
			var x := f.get_center().x - s * 0.5
			var marked: bool = marks.has(_roles[r][i])
			var a := maxf(y - cell * 0.47, f.position.y)
			var b := minf(y + cell * 0.47, f.end.y)
			if marked and b - a > 6.0:
				draw_rect(Rect2(f.position.x + 10.0, a, f.size.x - 20.0, b - a), Color(GameTheme.GOLD, 0.6))
			draw_texture_rect_region(_tex[r][i], Rect2(x, top, s, bottom - top),
				Rect2(0, (top - (y - s * 0.5)) / s * src_h, src_h, (bottom - top) / s * src_h), DIM if dim and not marked else Color.WHITE)
			if marked and b - a > 6.0:
				draw_rect(Rect2(f.position.x + 10.0, a, f.size.x - 20.0, b - a), ReelStripView.STATUS_COLOR[&"new"].darkened(0.1), false, 5.0)
		for e: bool in [true, false]:
			var y0 := f.position.y if e else f.end.y
			var y1 := y0 + (cell * 0.35 if e else -cell * 0.35)
			var dark := Color(GameTheme.BG, 0.55)
			var none := Color(GameTheme.BG, 0.0)
			draw_polygon(PackedVector2Array([Vector2(f.position.x, y0), Vector2(f.end.x, y0), Vector2(f.end.x, y1), Vector2(f.position.x, y1)]), PackedColorArray([dark, dark, none, none]))
		draw_rect(f, GameTheme.GOLD, false, 3.0)
		var g: String = _grades[r]
		if g != "":
			draw_string(font, Vector2(f.position.x, f.end.y + 36.0), g, HORIZONTAL_ALIGNMENT_CENTER, f.size.x, 22, ReelStripView.STATUS_COLOR[&"new"] if g.begins_with("PERFECT") else GameTheme.TEXT)
			draw_string(font, Vector2(f.position.x, f.end.y + 62.0), _notes[r], HORIZONTAL_ALIGNMENT_CENTER, f.size.x, 20, GameTheme.TEXT)
		elif _trial.is_spinning():
			draw_string(font, Vector2(f.position.x, f.end.y + 36.0), "JKL"[r] + " で停止", HORIZONTAL_ALIGNMENT_CENTER, f.size.x, 22, GameTheme.SUB)
	# 揃ったライン
	for w: Dictionary in _wins:
		var line: Payline = _trial.machine.config.paylines[w.line]
		var pts := PackedVector2Array()
		for r in 3:
			var f := _frame(r)
			pts.append(f.get_center() + Vector2(0, line.rows[r] * f.size.y / ROWS))
		var a := 0.65 + 0.35 * sin(_t * 9.0)
		draw_polyline(pts, Color(0.35, 0.2, 0.0, a), 12.0, true)
		draw_polyline(pts, Color(1.0, 0.85, 0.35, a), 6.0, true)

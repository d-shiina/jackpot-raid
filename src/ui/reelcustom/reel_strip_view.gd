class_name ReelStripView
extends Control
## リール編集画面の 1 本のリール。配列を円環として描き、絵柄の間の挿入スロット・仮配置・シナジーの線を重ねる。
## 番号の大きいコマが上（本番と同じで、回すと上から降りてくる）。画面の番号は 1 から。
## 何が起きるかは決めない: 渡された表示の内容（cells・marks・links・ghost）を描き、選ばれた場所を signal で返すだけ。

## 選んでいる場所が変わった（-1 = なし）。
signal target_hovered(slot: int)
signal target_pressed(slot: int)
## 自由編集で、コマ from を to へ落とした。
signal cell_swapped(from: int, to: int)
signal zoom_requested(step: int)

const STATUS_COLOR := {&"new": Color("FFC94D"), &"boost": Color("5AAEFF"), &"plain": Color("F3EFE3"), &"lost": Color("FF5E4D"), &"blocked": Color("93A0A5")}
const NUMBER_W := 46.0
const MAP_W := 14.0
const SCROLL_SPEED := 14.0

## コマ [{ texture, name, upgrade, enchant, locked, glow }]
var cells: Array[Dictionary] = []
## 場所 → { status, status2 }。slots が真なら絵柄の間、偽ならコマそのもの。
var marks: Dictionary = {}
var slots := true
## つなぐ線 [{ cells: [コマの番号。仮配置は -1], color, name, kind: &"active" / &"new" / &"boost" / &"lost" }]
var links: Array[Dictionary] = []
## 図鑑の目標で必要な場所 → 絵柄の画像。
var goal_slots: Dictionary = {}
var goal_cells: PackedInt32Array = PackedInt32Array()
var ghost: Texture2D
## 仮配置で起きること: &"add" / &"remove" / &"replace" / &"mark"
var ghost_kind: StringName = &"add"
## 選んでいる場所（-1 = なし）。
var target := -1
## 直前に配置したコマ（しばらく光らせる）。
var fresh := -1
var cell_h := 104.0
## 自由編集（コマのドラッグで交換）。
var can_swap := false
## 動かさない（テストの静止画用）。
var time := 0.0

var _pos := 0.0
var _goal_pos := 0.0
var _gap := {}          # 通し番号の挿入位置 → 開き具合 0〜1
var _gap_k := 0         # いま選んでいる場所の通し番号
var _press := Vector2.INF
var _press_pos := 0.0
var _dragging := false
var _swap_from := -1
var _mouse := Vector2.ZERO
var _fresh_t := 0.0


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mouse_exited.connect(func() -> void:
		if not _dragging:
			_hover(-1))


func set_cells(p_cells: Array[Dictionary]) -> void:
	cells = p_cells
	_goal_pos = clampf(_goal_pos, -1e6, 1e6)
	_gap.clear()
	set_zoom(cell_h)


func set_zoom(h: float) -> void:
	# 1 周より多くは見せない（同じコマが 2 か所に出ると、どちらに置いたか分からなくなる）
	cell_h = maxf(h, fit_height())
	queue_redraw()


func fit_height() -> float:
	return size.y / float(maxi(cells.size() + 1, 1))


func set_fresh(index: int) -> void:
	fresh = index
	_fresh_t = 1.6


## 場所 slot が真ん中に来るように滑らかに動かす。近い方へ回る。
func scroll_to(slot: int, instant: bool = false) -> void:
	if cells.is_empty():
		return
	var want := float(slot) - (0.5 if slots else 0.0)
	var n := cells.size()
	_goal_pos = want + roundf((_goal_pos - want) / n) * n
	if instant:
		_pos = _goal_pos
	queue_redraw()


func scroll_by(rows: float) -> void:
	_goal_pos += rows


## 選んでいる場所を変える（マウス以外から）。
func set_target(slot: int) -> void:
	target = slot
	if slot >= 0:
		_gap_k = _nearest_k(slot, slots)
	queue_redraw()


## コマ index の中心（画面の座標）。演出の線を引くため。
func cell_point(index: int) -> Vector2:
	var y := _cell_y(_nearest_k(index, false))
	return get_global_transform_with_canvas() * Vector2(_icon_x(), y)


func icon_size() -> float:
	return minf(cell_h * 0.86, 132.0)


func _icon_x() -> float:
	return NUMBER_W + (size.x - NUMBER_W - MAP_W) * 0.40


func _process(delta: float) -> void:
	time += delta
	_pos = lerpf(_pos, _goal_pos, 1.0 - exp(-SCROLL_SPEED * delta))
	if absf(_pos - _goal_pos) < 0.001:
		_pos = _goal_pos
	var want := _gap_k if target >= 0 and slots and ghost != null and ghost_kind == &"add" else (1 << 30)
	if want != 1 << 30 and not _gap.has(want):
		_gap[want] = 0.0
	for k: int in _gap.keys():
		_gap[k] = move_toward(_gap[k], 1.0 if k == want else 0.0, delta / 0.12)
		if _gap[k] <= 0.0 and k != want:
			_gap.erase(k)
	_fresh_t = maxf(_fresh_t - delta, 0.0)
	if is_visible_in_tree():
		queue_redraw()


# ---------------------------------------------------------------- 位置の計算

## 通し番号 k のコマの中心の y（仮配置で開いた分を含む）。
func _cell_y(k: int) -> float:
	var y := size.y * 0.5 - (k - _pos) * cell_h
	for g: int in _gap:
		y += (-0.5 if k >= g else 0.5) * _ease(_gap[g]) * cell_h
	return y


## 挿入位置 k（コマ k-1 と k の間）の y。
func _slot_y(k: int) -> float:
	var y := size.y * 0.5 - (k - 0.5 - _pos) * cell_h
	for g: int in _gap:
		if g != k:
			y += (-0.5 if k > g else 0.5) * _ease(_gap[g]) * cell_h
	return y


func _ease(v: float) -> float:
	return v * v * (3.0 - 2.0 * v)


## 番号 index のうち、画面の中央にいちばん近い通し番号。
func _nearest_k(index: int, as_slot: bool) -> int:
	var n := maxi(cells.size(), 1)
	var c := _pos + (0.5 if as_slot else 0.0)
	return index + roundi((c - index) / n) * n


## 画面の点から、場所の通し番号。
func _k_at(p: Vector2) -> int:
	var v := _pos + (size.y * 0.5 - p.y) / cell_h
	return floori(v + 1.0) if slots else roundi(v)


func _visible_range() -> Vector2i:
	var half := size.y * 0.5 / cell_h + 1.0
	return Vector2i(floori(_pos - half), ceili(_pos + half))


# ---------------------------------------------------------------- 入力

func _hover(k: int) -> void:
	var slot := posmod(k, cells.size()) if k >= 0 or (k < -1) else -1
	if k != -1 and not marks.has(slot):
		slot = -1
	if slot >= 0:
		_gap_k = k
	if slot != target:
		target = slot
		target_hovered.emit(slot)


func _gui_input(event: InputEvent) -> void:
	if cells.is_empty():
		return
	if event is InputEventMouseMotion:
		_mouse = event.position
		if _press != Vector2.INF and not _dragging and absf(event.position.y - _press.y) > 10.0:
			_dragging = true
			_hover(-1)
			if can_swap and _press.x > NUMBER_W:
				_swap_from = posmod(roundi(_pos + (size.y * 0.5 - _press.y) / cell_h), cells.size())
		if _dragging and _swap_from < 0:
			_goal_pos = _press_pos + (event.position.y - _press.y) / cell_h
		elif not _dragging:
			_hover_at(event.position)
		accept_event()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if event.pressed:
				var dir := 1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1
				if event.ctrl_pressed:
					zoom_requested.emit(dir)
				else:
					_goal_pos += dir * 1.0
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			if event.pressed:
				if event.position.x > size.x - MAP_W - 6.0:
					_goal_pos = _nearest_k(int((1.0 - event.position.y / size.y) * cells.size()), false)
					return
				_press = event.position
				_press_pos = _goal_pos
				return
			if _dragging and _swap_from >= 0:
				var to := posmod(roundi(_pos + (size.y * 0.5 - event.position.y) / cell_h), cells.size())
				if to != _swap_from:
					cell_swapped.emit(_swap_from, to)
			elif not _dragging and _press != Vector2.INF:
				_hover_at(event.position)
				if target >= 0:
					target_pressed.emit(target)
			_press = Vector2.INF
			_dragging = false
			_swap_from = -1


## 開いた隙間の中では、選んでいる場所を変えない（隙間が開く動きで隣へ移ってちらつくのを防ぐ）。
func _hover_at(p: Vector2) -> void:
	if slots and target >= 0 and _gap.has(_gap_k) and absf(p.y - _slot_y(_gap_k)) < cell_h * 0.5 * _ease(_gap[_gap_k]):
		return
	var k := _k_at(p)
	_hover(k if k != -1 else k + cells.size() * 1000)


func _can_drop_data(p: Vector2, data: Variant) -> bool:
	if not (data is Dictionary) or not (data as Dictionary).has("reel_symbol"):
		return false
	_hover_at(p)
	return target >= 0 and marks[target].status != &"blocked"


func _drop_data(p: Vector2, _data: Variant) -> void:
	_hover_at(p)
	if target >= 0:
		target_pressed.emit(target)


# ---------------------------------------------------------------- 描画

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("0A1418"))
	if cells.is_empty():
		return
	var tile := Rect2(NUMBER_W, 0, size.x - NUMBER_W - MAP_W - 6.0, size.y)
	draw_rect(tile, Color("E9E2CF"))
	var vis := _visible_range()
	for k in range(vis.x, vis.y + 1):
		_draw_cell(k, tile)
	if target >= 0:
		_draw_target(tile)
	for l in links:
		_draw_link(l)
	_draw_shade(tile)
	for k in range(vis.x, vis.y + 1):
		_draw_number(k)
		_draw_mark(k, tile)
	_draw_map()


func _draw_cell(k: int, tile: Rect2) -> void:
	var i := posmod(k, cells.size())
	var y := _cell_y(k)
	var h := cell_h
	if y + h < 0.0 or y - h > size.y:
		return
	var c := cells[i]
	draw_line(Vector2(tile.position.x, y + h * 0.5), Vector2(tile.end.x, y + h * 0.5), Color(0.45, 0.40, 0.30, 0.35), 1.0)
	if c.get("golden", false):
		draw_rect(Rect2(tile.position.x, y - h * 0.5, tile.size.x, h), Color(1.0, 0.76, 0.20, 0.38))
	if c.get("seal", false):
		draw_rect(Rect2(tile.end.x - 9.0, y - h * 0.5, 9.0, h), Color("7A3FD0"))
	var s := icon_size()
	var at := Vector2(_icon_x(), y)
	var tint := Color.WHITE
	if target >= 0 and not slots and i == target and ghost_kind in [&"remove", &"replace"]:
		tint.a = 0.22
	if i == _swap_from:
		tint.a = 0.35
	if i == fresh and _fresh_t > 0.0:
		draw_circle(at, s * 0.56, Color(1.0, 0.85, 0.4, 0.55 * minf(_fresh_t, 1.0)))
	draw_texture_rect(c.texture, Rect2(at - Vector2.ONE * s * 0.5, Vector2.ONE * s), false, tint)
	if int(c.get("stage", 0)) > 0 and h >= 34.0:   # 進化した絵柄: 系譜の名前と色
		var col := (c.glow as Color).darkened(0.45)
		draw_rect(Rect2(tile.position.x, y - h * 0.5 + 1.0, 5.0 * int(c.stage), h - 2.0), col)
		_text(c.path, Vector2(tile.end.x - 14.0, y - h * 0.5 + 18.0), 15, col, 1.0)
	var badge := ""
	if int(c.upgrade) > 0:
		badge += "+%d" % int(c.upgrade)
	if c.enchant:
		badge += "◆"
	if badge != "" and h >= 34.0:
		_text(badge, at + Vector2(s * 0.30, s * 0.42), 18, Color("7A4A00"), 0.0)


func _draw_number(k: int) -> void:
	var y := _cell_y(k)
	if y < -cell_h or y > size.y + cell_h:
		return
	var f := clampi(int(cell_h * 0.5), 14, 20)
	var i := posmod(k, cells.size())
	_text(str(i + 1), Vector2(NUMBER_W * 0.5 - 4.0, y + f * 0.36), f, GameTheme.HILITE if goal_cells.has(i) else GameTheme.SUB, 0.5)


## 選んでいる場所: 仮の絵柄（半透明）か、対象のコマの強調。
func _draw_target(tile: Rect2) -> void:
	var m: Dictionary = marks.get(target, {})
	var col: Color = STATUS_COLOR[m.get("status", &"plain")]
	var pulse := 0.5 + 0.5 * sin(time * 6.0)
	var y := _slot_y(_gap_k) if slots else _cell_y(_gap_k)
	var h: float = cell_h * (_ease(_gap.get(_gap_k, 0.0)) if slots else 1.0)
	var r := Rect2(tile.position.x, y - h * 0.5, tile.size.x, h)
	draw_rect(r, Color(col, 0.20 + 0.10 * pulse))
	if h > 4.0:
		draw_rect(r.grow(-1.5), Color(col.darkened(0.25), 0.95), false, 3.0)
	if ghost != null and h > 8.0 and ghost_kind in [&"add", &"replace"]:
		var s := icon_size() * (h / cell_h)
		draw_texture_rect(ghost, Rect2(Vector2(_icon_x(), y) - Vector2.ONE * s * 0.5, Vector2.ONE * s), false, Color(1, 1, 1, 0.55 + 0.2 * pulse))
	if ghost_kind == &"remove":
		var s := icon_size() * 0.36
		var c := Vector2(_icon_x(), y)
		draw_line(c - Vector2(s, s), c + Vector2(s, s), STATUS_COLOR[&"lost"], 6.0, true)
		draw_line(c + Vector2(s, -s), c + Vector2(-s, s), STATUS_COLOR[&"lost"], 6.0, true)


## シナジーの線: 対象のコマの光の輪と、流れる魔力の線、名前の札。
func _draw_link(l: Dictionary) -> void:
	var ys := _link_ys(l.cells)
	var x := _icon_x()
	var r := icon_size() * 0.5
	var kind: StringName = l.kind
	var strong := kind != &"active"
	var col: Color = STATUS_COLOR[&"lost"] if kind == &"lost" else (l.color as Color)
	var pulse := 0.5 + 0.5 * sin(time * (6.0 if strong else 2.5))
	var a := (0.75 + 0.25 * pulse) if strong else 0.55
	var ink := col.darkened(0.35)
	for y: float in ys:
		if strong:
			draw_circle(Vector2(x, y), r * 1.02, Color(col, 0.18 + 0.16 * pulse))
		draw_arc(Vector2(x, y), r * 1.02, 0.0, TAU, 40, Color(ink, a), 5.0, true)
		draw_arc(Vector2(x, y), r * 1.02, 0.0, TAU, 40, Color(col, a), 2.5, true)
	# 線は輪の右側を通す（絵柄に重ねない）
	var lx := x + r * 1.02 + 9.0 + 10.0 * float(l.get("lane", 0))
	var top: float = ys.min()
	var bottom: float = ys.max()
	draw_line(Vector2(lx, top), Vector2(lx, bottom), Color(ink, a), 7.0, true)
	draw_line(Vector2(lx, top), Vector2(lx, bottom), Color(col, a), 3.0, true)
	for y: float in ys:
		draw_line(Vector2(x + r * 1.02, y), Vector2(lx, y), Color(ink, a), 6.0, true)
		draw_line(Vector2(x + r * 1.02, y), Vector2(lx, y), Color(col, a), 2.5, true)
	if kind != &"lost":
		for i in 2:
			var f := fposmod(time * 0.9 + i * 0.5, 1.0)
			draw_circle(Vector2(lx, lerpf(bottom, top, f)), 5.0, Color(1, 1, 0.92, a))
	else:
		var c := Vector2(lx, (top + bottom) * 0.5)
		draw_line(c + Vector2(-9, -9), c + Vector2(9, 9), col, 5.0, true)
		draw_line(c + Vector2(9, -9), c + Vector2(-9, 9), col, 5.0, true)
	if cell_h < 30.0:
		return
	var y: float = clampf(ys[ys.size() / 2] + 22.0 * float(l.get("lane", 0)) * (1.0 if ys.size() > 0 else 0.0), 16.0, size.y - 16.0)
	var name: String = {&"new": "NEW ", &"boost": "▲ ", &"lost": "消失 "}.get(kind, "") + String(l.name)
	var font := GameTheme.sans(true)
	var w := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 14.0
	var left := minf(lx + 10.0, size.x - MAP_W - 10.0 - w)
	draw_rect(Rect2(left, y - 14.0, w, 28.0), Color(GameTheme.BG, 0.94))
	draw_rect(Rect2(left, y - 14.0, w, 28.0), Color(col, 0.9), false, 1.5)
	# 新しく成立するものは金色で知らせる（線の色はシナジーごとの色のまま）
	_text(name, Vector2(left + 7.0, y + 6.5), 18, STATUS_COLOR[&"new"] if kind == &"new" else col.lightened(0.25), 0.0)


## 線でつなぐコマの y。-1 は仮配置のコマ。並びは下から上へ 1 つずつ続いている。
func _link_ys(list: Array) -> Array:
	var ys := []
	var k := -(1 << 30)
	if list[0] == -1:
		k = _gap_k - 1
	else:
		k = _nearest_k(list[0], false) - 1
		# 仮配置を挟むときは、選んでいる場所の側へそろえる
		if list.has(-1):
			k = _gap_k - list.find(-1) - 1
	var prev := -1
	for c: int in list:
		if c == -1:
			ys.append(_slot_y(_gap_k))
		else:
			k += 1 if prev < 0 else posmod(c - prev, cells.size())
			prev = c
			ys.append(_cell_y(k))
	return ys


## 円筒らしい上下の陰。
func _draw_shade(tile: Rect2) -> void:
	var h := size.y * 0.16
	var dark := Color("0A1418")
	var clear := Color(dark, 0.0)
	for top: bool in [true, false]:
		var y0 := 0.0 if top else size.y
		var y1 := h if top else size.y - h
		draw_polygon(PackedVector2Array([Vector2(tile.position.x, y0), Vector2(tile.end.x, y0), Vector2(tile.end.x, y1), Vector2(tile.position.x, y1)]),
			PackedColorArray([Color(dark, 0.8), Color(dark, 0.8), clear, clear]))
	draw_rect(tile, Color(GameTheme.GOLD, 0.8), false, 2.0)


## 場所の印（形で意味が分かるように: 星 = 新しいシナジー、三角 = 強化、十字 = 通常、× = 消失、横棒 = 置けない）。
func _draw_mark(k: int, tile: Rect2) -> void:
	var i := posmod(k, cells.size())
	var y := _slot_y(k) if slots else _cell_y(k)
	if y < -20.0 or y > size.y + 20.0:
		return
	if marks.has(i):
		_draw_badge(i, y, tile)
	if goal_slots.has(i):
		var g := Vector2(tile.end.x - 26.0, y)
		var pulse := 0.5 + 0.5 * sin(time * 5.0)
		draw_circle(g, 21.0 + 2.0 * pulse, Color(GameTheme.BG, 0.95))
		draw_arc(g, 21.0 + 2.0 * pulse, 0.0, TAU, 32, GameTheme.MANA, 3.0, true)
		draw_texture_rect(goal_slots[i], Rect2(g - Vector2(15, 15), Vector2(30, 30)), false)


func _draw_badge(i: int, y: float, tile: Rect2) -> void:
	var m: Dictionary = marks[i]
	var st: StringName = m.status
	var s2: StringName = m.get("status2", &"")
	var on := i == target
	var big := st in [&"new", &"boost", &"lost"] or on
	var r := minf((14.0 if big else 9.0), cell_h * 0.30)
	var x := tile.position.x + 2.0
	if slots:
		var dash := Color(STATUS_COLOR[st].darkened(0.25), 0.9 if big else 0.25)
		draw_dashed_line(Vector2(x, y), Vector2(tile.end.x, y), dash, 3.0 if big else 1.0, 8.0)
	badge(self, Vector2(x, y), r, st)
	if s2 != &"":
		badge(self, Vector2(x + r * 2.1, y), r, s2)


## 右端の全体図（1 周ぶん）。見えている範囲と、注目の場所。
func _draw_map() -> void:
	var x := size.x - MAP_W
	var n := cells.size()
	draw_rect(Rect2(x, 0, MAP_W, size.y), Color(GameTheme.PANEL, 1.0))
	var row := size.y / n
	var half := size.y * 0.5 / cell_h
	for k in range(-n, n * 2):
		var a := maxf(k, _wrap_pos() - half)
		var b := minf(k + 1, _wrap_pos() + half)
		if b > a:
			var i := posmod(k, n)
			draw_rect(Rect2(x, size.y - (i + (b - k)) * row, MAP_W, (b - a) * row), Color(GameTheme.GOLD, 0.30))
	for i: int in marks:
		var st: StringName = marks[i].status
		if st in [&"new", &"boost", &"lost"]:
			draw_rect(Rect2(x + 2.0, size.y - (i + (0.0 if slots else 0.5)) * row - 3.0, MAP_W - 4.0, 6.0), STATUS_COLOR[st])
	for i: int in goal_slots:
		draw_rect(Rect2(x + 2.0, size.y - i * row - 2.0, MAP_W - 4.0, 4.0), GameTheme.MANA)


func _wrap_pos() -> float:
	return fposmod(_pos + 0.5, cells.size())


func _text(text: String, at: Vector2, font_size: int, color: Color, align: float) -> void:
	var font := GameTheme.sans(true)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, at - Vector2(w * align, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## 状態の印を描く（凡例でも使う）。
static func badge(ci: CanvasItem, c: Vector2, r: float, st: StringName) -> void:
	var col: Color = STATUS_COLOR[st]
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r * 1.35), c + Vector2(r * 1.35, 0), c + Vector2(0, r * 1.35), c + Vector2(-r * 1.35, 0)]), Color("0A1418"))
	ci.draw_polyline(PackedVector2Array([c + Vector2(0, -r * 1.35), c + Vector2(r * 1.35, 0), c + Vector2(0, r * 1.35), c + Vector2(-r * 1.35, 0), c + Vector2(0, -r * 1.35)]), col, 2.0, true)
	var q := r * 0.62
	var w := maxf(r * 0.28, 1.5)
	match st:
		&"new":
			var pts := PackedVector2Array()
			for i in 10:
				pts.append(c + Vector2.from_angle(-PI * 0.5 + i * TAU / 10.0) * (q * 1.15 if i % 2 == 0 else q * 0.5))
			ci.draw_colored_polygon(pts, col)
		&"boost":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -q), c + Vector2(q, q * 0.7), c + Vector2(-q, q * 0.7)]), col)
		&"plain":
			ci.draw_line(c - Vector2(q, 0), c + Vector2(q, 0), col, w, true)
			ci.draw_line(c - Vector2(0, q), c + Vector2(0, q), col, w, true)
		&"lost":
			q *= 0.8
			ci.draw_line(c - Vector2(q, q), c + Vector2(q, q), col, w * 1.2, true)
			ci.draw_line(c + Vector2(q, -q), c + Vector2(-q, q), col, w * 1.2, true)
		&"blocked":
			ci.draw_line(c - Vector2(q, 0), c + Vector2(q, 0), col, w, true)

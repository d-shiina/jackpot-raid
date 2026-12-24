class_name MapInk
extends Control
## マップの上に描く 2D の重ね: 書き込んだ線、部屋の名前（引いたときと、マウスを乗せた部屋）、仲間の票。
## 線は床の位置で持っているので、カメラが動くたびに画面の位置へ直して描く。見せるだけで、入力は受けない。

## 席ごとの線の色（青白い石の上で見分けられる色）。
const INKS: Array[Color] = [Color("FF6E4E"), Color("5AB4FF"), Color("FFC542"), Color("7BEB86")]
const TYPE_TINTS := {&"battle": Color("DCE6E8"), &"elite": Color("FF9A7A"), &"boss": Color("FF7A7A"), &"shop": Color("FFD98A"),
	&"rest": Color("FFB46A"), &"event": Color("D6A8FF"), &"treasure": Color("FFE27A"),
	&"trial": Color("6FF0DC"), &"workshop": Color("FFA36B")}

var map: RunMap3D
## 書いている途中で、まだ線へ足していない点。
var live := PackedVector2Array():
	set(v):
		live = v
		queue_redraw()

var _seen: Array = []


static func ink_of(seat: int) -> Color:
	return INKS[clampi(seat, 0, INKS.size() - 1)]


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## 見え方が変わったときだけ描き直す。
func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var now := [map._cam.transform, size, map._hover, map._sel, map._zoom > RunMap3D.ZOOM_LABELS, map.votes.hash(), map.order_ids.hash()]
	if now != _seen:
		_seen = now
		queue_redraw()


func _screen(points: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		var s := map.screen_of(RunMap3D._floor(p) + Vector3(0, 0.12, 0))
		if s != Vector2.INF and (out.is_empty() or s.distance_squared_to(out[-1]) > 4.0):
			out.append(s)
	return out


## 画面の pos が線の近くか（消しゴム）。
func near(points: PackedVector2Array, pos: Vector2, radius: float) -> bool:
	var s := _screen(points)
	for i in s.size():
		if Geometry2D.get_closest_point_to_segment(pos, s[maxi(i - 1, 0)], s[i]).distance_to(pos) <= radius:
			return true
	return false


func _draw() -> void:
	if map == null or map.sketch == null:
		return
	if map._zoom > RunMap3D.ZOOM_LABELS:
		_ways()
	var all := map.sketch.of_act(map.act)
	var going := false
	for s in all:
		var points: PackedVector2Array = s.points
		if not live.is_empty() and s.seat == map.seat and s.id == map._stroke_id:
			points = points + live
			going = true
		_line(points, ink_of(s.seat))
	if not going and not live.is_empty():
		_line(live, ink_of(map.seat))
	_names()
	_votes()


## 引いて見ると橋が細くて道が読めないので、つながりを線でなぞる。もう行けない道は薄くする。
func _ways() -> void:
	var cur := map._current_id()
	for l: Dictionary in map._links:
		var points := PackedVector2Array()
		# 部屋の真ん中どうしを結ぶ（橋の折れ目まで描くと、名前の札に隠れて読めない）
		var from: Vector3 = l.points[0] if l.a == -1 else map._rooms[l.a].pos
		for p: Vector3 in [from, map._rooms[l.b].pos]:
			var s := map.screen_of(p)
			if s == Vector2.INF:
				break
			points.append(s)
		if points.size() < 2:
			continue
		var open: bool = l.a == cur and map.order_ids.has(l.b)
		var can: bool = open or (l.a != -1 and map._ahead.has(l.a) and l.a != cur)
		var color := Color(GameTheme.HILITE, 0.95) if open else Color(GameTheme.MANA, 0.8 if can else 0.16)
		if can:
			draw_polyline(points, Color(0.01, 0.03, 0.04, 0.6), 6.0, true)
		draw_polyline(points, color, 3.0 if can else 2.0, true)


func _line(points: PackedVector2Array, color: Color) -> void:
	var s := _screen(points)
	if s.is_empty():
		return
	var w := clampf(8.0 / sqrt(map._zoom), 4.5, 9.0)
	if s.size() == 1:
		draw_circle(s[0], w * 0.5, color, true, -1.0, true)
		return
	draw_polyline(s, Color(0.02, 0.05, 0.06, 0.55), w + 4.0, true)
	draw_polyline(s, color, w, true)
	for e: Vector2 in [s[0], s[-1]]:
		draw_circle(e, w * 0.5, color, true, -1.0, true)


func _names() -> void:
	var far := map._zoom > RunMap3D.ZOOM_LABELS
	for id: int in map._rooms:
		var n := map._by_id(id)
		var open := map.order_ids.has(id)
		if n.get("visited", false) or n.get("current", false) or not (far or id == map._hover):
			continue
		# 引いたときは部屋の真ん中に重ねて、部屋と部屋の間の線を見せる
		var at := map.screen_of(map._rooms[id].pos + Vector3(0, 0, 0.0 if far else (1.4 if n.type != &"boss" else 3.6)))
		if at == Vector2.INF:
			continue
		var text := map.describe(id)
		if open:
			text = "%d %s" % [map.order_ids.find(id) + 1, text]
		_tag(at + Vector2(0, 0 if far else 14), text, GameTheme.HILITE if open else TYPE_TINTS.get(n.type, GameTheme.TEXT), open, id == map._sel)


func _tag(at: Vector2, text: String, color: Color, open: bool, selected: bool) -> void:
	var f := GameTheme.sans(true)
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	var r := Rect2(at - Vector2(w * 0.5 + 9.0, 13.0), Vector2(w + 18.0, 26.0))
	draw_rect(r, Color(GameTheme.BG, 0.82))
	if open:
		draw_rect(r, Color(GameTheme.HILITE if selected else GameTheme.GOLD, 1.0 if selected else 0.7), false, 2.5 if selected else 1.5)
	draw_string(f, r.position + Vector2(9, 19), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, color)


## 仲間の票: 行きたい部屋の上に、名前の 1 文字目の丸を並べる。
func _votes() -> void:
	var f := GameTheme.sans(true)
	var used := {}
	var seats := map.votes.keys()
	seats.sort()
	for s: int in seats:
		var node: int = map.votes[s].node
		if not map._rooms.has(node):
			continue
		var at := map.screen_of(map._rooms[node].pos + Vector3(0, 3.0, 0))
		if at == Vector2.INF:
			continue
		at.x += 44.0 * int(used.get(node, 0))
		used[node] = int(used.get(node, 0)) + 1
		draw_circle(at, 20.0, Color(GameTheme.BG, 0.9), true, -1.0, true)
		draw_circle(at, 18.0, ink_of(s), true, -1.0, true)
		var c: String = str(map.votes[s].name).left(1)
		var w := f.get_string_size(c, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		draw_string(f, at + Vector2(-w * 0.5, 8), c, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, GameTheme.INK)

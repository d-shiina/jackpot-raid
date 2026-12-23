class_name MapSketch
extends RefCounted
## マップへの書き込み（予定の道の線）。結果には関わらない覚え書きで、進める道も変えない。
## 線はマップの床の位置（x, z）で持つので、スクロールや縮小、画面の大きさが変わってもずれない。
## 席ごとに持ち、消せるのは自分の線だけ。オンラインでは apply に渡す命令（op）をそのまま仲間へ送る。

signal changed

const MAX_STROKES := 200
const MAX_POINTS := 1500

## { act, seat, id, points: PackedVector2Array }（書いた順）
var strokes: Array[Dictionary] = []


## 命令を 1 つ当てる。命令 = { op: "add" / "erase" / "clear", act, id, p }。受け取れない形なら何もせず false。
func apply(seat: int, d: Dictionary) -> bool:
	if not d.get("act") is int:
		return false
	var act: int = d.act
	match d.get("op", ""):
		"add":
			if not d.get("id") is int or not d.get("p") is PackedVector2Array:
				return false
			var points: PackedVector2Array = d.p
			for p in points:
				if not p.is_finite():
					return false
			var s := _find(act, seat, d.id)
			if s.is_empty():
				if of_seat(act, seat).size() >= MAX_STROKES:
					return false
				s = {"act": act, "seat": seat, "id": d.id, "points": PackedVector2Array()}
				strokes.append(s)
			if s.points.size() + points.size() > MAX_POINTS:
				return false
			s.points.append_array(points)
		"erase":
			if not d.get("id") is int:
				return false
			strokes.erase(_find(act, seat, d.id))
		"clear":
			strokes = strokes.filter(func(s: Dictionary) -> bool: return s.act != act or s.seat != seat)
		_:
			return false
	changed.emit()
	return true


func of_act(act: int) -> Array[Dictionary]:
	return strokes.filter(func(s: Dictionary) -> bool: return s.act == act)


func of_seat(act: int, seat: int) -> Array[Dictionary]:
	return strokes.filter(func(s: Dictionary) -> bool: return s.act == act and s.seat == seat)


## 次の線の番号（席の中で重ならない）。
func next_id(seat: int) -> int:
	var top := 0
	for s in strokes:
		if s.seat == seat:
			top = maxi(top, int(s.id))
	return top + 1


## 幕が変わった: 前の幕の線を捨てる（先に進んだ仲間が次の幕に書いた線は残す）。
func enter_act(act: int) -> void:
	strokes = strokes.filter(func(s: Dictionary) -> bool: return s.act >= act)
	changed.emit()


func reset() -> void:
	strokes.clear()
	changed.emit()


func _find(act: int, seat: int, id: int) -> Dictionary:
	for s in strokes:
		if s.act == act and s.seat == seat and s.id == id:
			return s
	return {}


func to_array() -> Array:
	return strokes.duplicate(true)


## セーブから戻す（無い・壊れているときは空）。
func load_array(a: Variant) -> void:
	strokes.clear()
	if a is Array:
		for s: Variant in a:
			if s is Dictionary and s.get("seat") is int:
				apply(s.seat, {"op": "add", "act": s.get("act"), "id": s.get("id"), "p": s.get("points")})
	changed.emit()

class_name SymbolMarking
extends RefCounted
## 絵柄マーキングの指定状態（プレイヤー 1 人ぶん。docs/SYMBOL_MARKING.md）。
##
## 「どの絵柄を強調して見せるか」だけを持つ。抽選・滑り制御・目押し判定・戦闘・乱数はこのクラスを参照せず、
## このクラスもそれらを書き換えない（SlotMachine のシグナルを聞いて、回転中の変更を断るだけ）。
## 将来の能力（魔眼・千里眼）のために、指定できる数とリール別の指定を値で持つ。標準は 1 種類・全リール共通。

signal changed

const ALL_REELS := -1

## 同時に指定できる絵柄の数（1 つの対象につき）。魔眼で増やす。
var capacity: int = 1
## リールごとに別の絵柄を指定できるか。千里眼で真にする。偽なら reel の指定は無視して全リール共通。
var per_reel: bool = false
## 真の間は変更できない（レバーオンから全停止まで）。
var locked: bool = false

## 指定した順の一覧 [{ symbol, reel }]。
var _marks: Array[Dictionary] = []


## 回転中は変更できないようにする。シグナルを聞くだけで、machine には何も書かない。
func follow_machine(machine: SlotMachine) -> void:
	machine.lever_pulled.connect(func(_t: int, _lock: int) -> void: locked = true)
	machine.all_reels_stopped.connect(func(_i: PackedInt32Array) -> void: locked = false)


## 指定する。すでに指定してあれば解除する。上限を超えるときは、いちばん古い指定と入れ替える。変更できたら true。
func toggle(symbol: StringName, reel: int = ALL_REELS) -> bool:
	if has_mark(symbol, reel):
		return unmark(symbol, reel)
	if locked or symbol == &"" or capacity < 1:
		return false
	reel = _scope(reel)
	while _count(reel) >= capacity:
		_marks.remove_at(_find(&"", reel))
	_marks.append({"symbol": symbol, "reel": reel})
	changed.emit()
	return true


func unmark(symbol: StringName, reel: int = ALL_REELS) -> bool:
	var i := _find(symbol, _scope(reel))
	if locked or symbol == &"" or i < 0:
		return false
	_marks.remove_at(i)
	changed.emit()
	return true


func clear() -> bool:
	if locked or _marks.is_empty():
		return false
	_marks.clear()
	changed.emit()
	return true


func has_mark(symbol: StringName, reel: int = ALL_REELS) -> bool:
	return symbol != &"" and _find(symbol, _scope(reel)) >= 0


func is_empty() -> bool:
	return _marks.is_empty()


## そのリールで強調する絵柄（全リール共通の指定を含む）。
func symbols_for(reel: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for m in _marks:
		if (m.reel == ALL_REELS or m.reel == reel) and not out.has(m.symbol):
			out.append(m.symbol)
	return out


## リール構成が変わったあとに呼ぶ。対象の絵柄がどのリールにも（リール別ならそのリールに）無くなった指定を外す。
func retain_existing(strips: Array[ReelStrip]) -> void:
	var before := _marks.size()
	_marks = _marks.filter(func(m: Dictionary) -> bool:
		for r in strips.size():
			if (m.reel == ALL_REELS or m.reel == r) and strips[r].symbols.has(m.symbol):
				return true
		return false)
	if _marks.size() != before:
		changed.emit()


## セーブ・通信用（協力プレイで相手の指定を見せるときもこの形で送る）。
func to_dict() -> Dictionary:
	return {"marks": _marks.map(func(m: Dictionary) -> Dictionary: return {"symbol": String(m.symbol), "reel": int(m.reel)})}


func load_dict(d: Dictionary) -> void:
	_marks.clear()
	for m: Dictionary in d.get("marks", []):
		var reel := _scope(int(m.get("reel", ALL_REELS)))
		if _count(reel) < capacity:
			_marks.append({"symbol": StringName(m.get("symbol", "")), "reel": reel})
	changed.emit()


func _scope(reel: int) -> int:
	return reel if per_reel else ALL_REELS


func _count(reel: int) -> int:
	return _marks.reduce(func(n: int, m: Dictionary) -> int: return n + (1 if m.reel == reel else 0), 0)


## symbol が &"" なら、その対象のいちばん古い指定。
func _find(symbol: StringName, reel: int) -> int:
	for i in _marks.size():
		if _marks[i].reel == reel and (symbol == &"" or _marks[i].symbol == symbol):
			return i
	return -1

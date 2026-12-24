class_name TurnCollector
extends RefCounted
## 部屋の主の仕事: 全員の行動を集め、そろったら 1 つの「確定」にする。通信もノードも使わない。

var battle_no: int = 0
var turn: int = 1
var seats: Array[int] = []
var gone: Array[int] = []
var _got: Dictionary = {}
## 部屋の主の、いまのターンの始めの状態（ずれたときに配る）。func() -> Dictionary
var snapshot: Callable


func start(p_battle_no: int, p_seats: Array[int]) -> void:
	battle_no = p_battle_no
	turn = 1
	seats = p_seats.duplicate()
	gone.clear()
	_got.clear()


func submit(seat: int, m: Dictionary) -> void:
	if int(m.get("b", -1)) == battle_no and int(m.get("t", 0)) == turn and seats.has(seat) and not gone.has(seat):
		_got[seat] = m


func leave(seat: int) -> void:
	if seats.has(seat) and not gone.has(seat):
		gone.append(seat)
		gone.sort()


## そろっていれば確定を返して次のターンへ。まだなら {}。
func take() -> Dictionary:
	var up := seats.filter(func(s: int) -> bool: return not gone.has(s))
	if up.is_empty() or not up.all(func(s: int) -> bool: return _got.has(s)):
		return {}
	var out := {"b": battle_no, "t": turn, "seats": {}, "gone": gone.duplicate()}
	var sums := {}
	for s: int in up:
		out.seats[s] = {"actions": _got[s].get("actions", []), "target": int(_got[s].get("target", 0)), "aid": int(_got[s].get("aid", -1))}
		sums[int(_got[s].get("sum", 0))] = true
	if sums.size() > 1 and snapshot.is_valid():
		out["snap"] = snapshot.call()
	_got.clear()
	turn += 1
	return out

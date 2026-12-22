class_name StatusSet
extends RefCounted
## 1 体ぶんの状態異常。{ 状態: { stacks, turns } }。計算だけで、乱数もノードも使わない。

const IDS: Array[StringName] = [&"poison", &"burn", &"bleed", &"vulnerable", &"attack_down", &"defense_down", &"stun", &"regen"]
static var _defs: Dictionary = {}

var active: Dictionary = {}


static func def(id: StringName) -> StatusData:
	if not _defs.has(id):
		_defs[id] = load("res://data/statuses/%s.tres" % id)
	return _defs[id]


func copy() -> StatusSet:
	var c := StatusSet.new()
	c.active = active.duplicate(true)
	return c


func has(id: StringName) -> bool:
	return active.has(id)


func stacks(id: StringName) -> int:
	return int(active[id].stacks) if active.has(id) else 0


## 付ける。resist は効きにくさ（%）。付いた強さを返す（0 なら効かなかった）。
func add(id: StringName, amount: int, turns: int, resist: int = 0) -> int:
	var d := def(id)
	var n := amount * (100 - clampi(resist, 0, 100)) / 100
	if n <= 0 or turns <= 0:
		return 0
	var now: Dictionary = active.get(id, {"stacks": 0, "turns": 0})
	now.stacks = mini(int(now.stacks) + n if d.stacking == &"add" else maxi(int(now.stacks), n), d.max_stacks)
	now.turns = maxi(int(now.turns), turns)
	active[id] = now
	return n


func clear(id: StringName) -> void:
	active.erase(id)


## その状態の効き目（強さ × 1 あたりの量）。
func power(id: StringName) -> int:
	return stacks(id) * def(id).value if active.has(id) else 0


## ターンの終わり: 毒・燃焼・出血・再生の量を返し、残りを減らす。[{ id, amount }]（再生は負）
func tick() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in IDS:
		if not active.has(id):
			continue
		var d := def(id)
		if d.timing == &"turn_end":
			out.append({"id": id, "amount": -power(id) if d.good else power(id)})
		active[id].turns = int(active[id].turns) - 1
		active[id].stacks = int(active[id].stacks) - d.decay
		if int(active[id].turns) <= 0 or int(active[id].stacks) <= 0:
			active.erase(id)
	return out

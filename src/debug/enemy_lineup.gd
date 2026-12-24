class_name EnemyLineup
extends RefCounted
## デバッグ用: 敵の並びだけを持つ、ランの代わり。SlotGame.start_battle に渡す。

## 0 なら HP 満タンで始まる（SlotGame が読む）。
var hp: int = 0
var list: Array[EnemyData] = []


## specs: [{ id: 敵の id, mutations: Array[StringName] }]
static func make(specs: Array[Dictionary]) -> EnemyLineup:
	var p := EnemyLineup.new()
	for s in specs:
		var data: EnemyData = load("res://data/enemies/%s.tres" % s.id)
		var marks: Array[StringName] = []
		marks.assign(s.get("mutations", []))
		if not marks.is_empty():
			data = data.duplicate(true)
			EnemyMutations.apply(data, marks)
		p.list.append(data)
	return p


func enemy_start_index(_e: EnemyData) -> int:
	return 0


func other_enemies(_e: EnemyData) -> Array[EnemyData]:
	var o: Array[EnemyData] = []
	o.assign(list.slice(1))
	return o

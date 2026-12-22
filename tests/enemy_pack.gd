extends RefCounted
## 表示の確認用: SlotGame.start_battle に渡す、敵の並びだけのラン。id に「+変異」を付けると変異した姿になる（mosslim+iron+giant）。

var hp := 0
var list: Array[EnemyData] = []


static func make(ids: Array) -> RefCounted:
	var p: RefCounted = load("res://tests/enemy_pack.gd").new()
	for id: String in ids:
		var parts := id.split("+")
		var data: EnemyData = load("res://data/enemies/%s.tres" % parts[0])
		if parts.size() > 1:
			data = data.duplicate(true)
			var marks: Array[StringName] = []
			for m in parts.slice(1):
				marks.append(StringName(m))
			EnemyMutations.apply(data, marks)
		p.list.append(data)
	return p


func enemy_start_index(_e: EnemyData) -> int:
	return 0


func other_enemies(_e: EnemyData) -> Array[EnemyData]:
	var o: Array[EnemyData] = []
	o.assign(list.slice(1))
	return o

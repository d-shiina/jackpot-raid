class_name MutationTable
extends Resource
## 変異の一覧と出方（data/mutations.tres。表は tools/data/gen_enemies.py）。

@export var entries: Array[MutationData] = []
## 幕ごとの、敵 1 体に変異が付く確率（%）。ボスとレア敵には付かない。
@export var normal_percent: PackedInt32Array = PackedInt32Array([10, 25, 35])
@export var elite_percent: PackedInt32Array = PackedInt32Array([0, 20, 30])
## 幕ごとの、1 体に付く最大の数と、1 戦で変異する敵の最大の数。
@export var max_per_enemy: PackedInt32Array = PackedInt32Array([1, 1, 2])
@export var max_per_battle: PackedInt32Array = PackedInt32Array([1, 1, 2])
## 第 1 幕でこの回数だけ戦ってから出る。
@export var min_battles: int = 2


func get_entry(id: StringName) -> MutationData:
	for m in entries:
		if m.id == id:
			return m
	return null


## ボスに付いてよい変異（深度の決まり）。逃げるもの・仲間が要るものは入れない。
@export var boss_ids: Array[StringName] = [&"frenzy", &"iron", &"rampage", &"charged", &"giant"]


## 敵 1 体ぶんの変異を選ぶ。enemies はいっしょに現れる敵の数。more: 確率に足す %（深度）。
func roll(rng: RandomNumberGenerator, act: int, tier: StringName, enemies: int, more: int = 0) -> Array[StringName]:
	var out: Array[StringName] = []
	if tier == &"boss":
		return out
	var table := elite_percent if tier == &"elite" else normal_percent
	var i := clampi(act - 1, 0, table.size() - 1)
	for n in max_per_enemy[clampi(act - 1, 0, max_per_enemy.size() - 1)]:
		if rng.randi_range(0, 99) >= table[i] + more:
			break
		var pool := entries.filter(func(m: MutationData) -> bool:
			return m.min_act <= act and m.min_enemies <= enemies and not out.has(m.id) \
				and not out.any(func(x: StringName) -> bool: return m.excludes.has(x) or get_entry(x).excludes.has(m.id)))
		var total := 0
		for m: MutationData in pool:
			total += m.weight
		if total <= 0:
			break
		var r := rng.randi_range(0, total - 1)
		for m: MutationData in pool:
			r -= m.weight
			if r < 0:
				out.append(m.id)
				break
	return out


## ボスに付く変異を 1 つ（深度の決まり）。
func roll_boss(rng: RandomNumberGenerator, act: int) -> Array[StringName]:
	var pool := entries.filter(func(m: MutationData) -> bool: return m.min_act <= act and boss_ids.has(m.id))
	var out: Array[StringName] = []
	if not pool.is_empty():
		out.append((pool[rng.randi_range(0, pool.size() - 1)] as MutationData).id)
	return out

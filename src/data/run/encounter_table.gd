class_name EncounterTable
extends Resource
## 編成の一覧と、幕ごとの強さ（data/encounters.tres。表は tools/data/gen_enemies.py）。

@export var entries: Array[EncounterData] = []
## 幕ごとの倍率（%）。敵の定義は「はじめて出る幕」の強さで書き、後の幕ではこの比で強くする。
@export var hp_by_act: PackedInt32Array = PackedInt32Array([100, 100, 100])
@export var attack_by_act: PackedInt32Array = PackedInt32Array([100, 100, 100])
## 敵 → 数値の基準にした幕。
@export var home_act: Dictionary = {}


func pool(act: int, tier: StringName, battles: int) -> Array[EncounterData]:
	return entries.filter(func(e: EncounterData) -> bool: return e.tier == tier and e.acts.has(act) and battles >= e.min_battles)


func act_hp(act: int, id: StringName) -> int:
	return _ratio(hp_by_act, act, id)


func act_attack(act: int, id: StringName) -> int:
	return _ratio(attack_by_act, act, id)


func _ratio(table: PackedInt32Array, act: int, id: StringName) -> int:
	return table[clampi(act - 1, 0, table.size() - 1)] * 100 / table[int(home_act.get(id, 1)) - 1]

class_name RareTable
extends Resource
## レア敵の乱入（data/rare_encounters.tres。表は tools/data/gen_enemies.py）。ふつうの戦闘が、低い確率でこれに置き換わる。

## 1 戦ごとの確率（1 万分の 1）と、ランの始めから何戦は出さないか。1 ランに出る最大の数。
@export var chance_bp: int = 400
@export var min_battles: int = 2
@export var max_per_run: int = 2
## 敵 → { acts: [幕], weight, hp, attack（%） }
@export var entries: Dictionary = {}


func roll(rng: RandomNumberGenerator, act: int) -> StringName:
	if rng.randi_range(0, 9999) >= chance_bp:
		return &""
	return pick(rng, act)


func pick(rng: RandomNumberGenerator, act: int) -> StringName:
	var total := 0
	for id: StringName in entries:
		total += int(entries[id].weight) if (entries[id].acts as Array).has(act) else 0
	if total <= 0:
		return &""
	var r := rng.randi_range(0, total - 1)
	for id: StringName in entries:
		if (entries[id].acts as Array).has(act):
			r -= int(entries[id].weight)
			if r < 0:
				return id
	return &""

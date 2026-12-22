class_name OverkillRules
extends Resource
## 撃破したときの余りのダメージによる追加報酬（data/overkill_rules.tres、docs/ENEMIES.md 11 章）。
## 余り = とどめの一撃が残り HP を超えたぶん。最後の敵なら、そのターンに残っていた攻撃が当たるはずだったぶんも足す。
## RUSH の回転はその場で反映するので、とどめを刺した回転のぶんだけを数える。

## 最大 HP に対する余りの割合（%）と、その格付けの名前。
@export var percents: PackedInt32Array = PackedInt32Array([75, 200, 500])
@export var labels: PackedStringArray = PackedStringArray(["OVERKILL", "GREAT OVERKILL", "JACKPOT KILL"])
## 格付けごとの、その敵のゴールドの増加（%）と素材の追加。
@export var gold_percent: PackedInt32Array = PackedInt32Array([20, 40, 80])
@export var materials: PackedInt32Array = PackedInt32Array([0, 1, 2])
## 最高の格付けで、希少な素材が出る確率（%）。
@export var rare_material_percent: int = 25
## 1 戦で追加される素材の上限。
@export var material_cap: int = 3


## 格付け（0 = 無し、1〜3）。
func rank(surplus: int, max_hp: int) -> int:
	var r := 0
	for i in percents.size():
		if surplus * 100 >= max_hp * percents[i]:
			r = i + 1
	return r

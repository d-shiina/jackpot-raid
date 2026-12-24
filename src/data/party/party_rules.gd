class_name PartyRules
extends Resource
## 協力（最大 4 人）の調整値。並びは人数順（1 人目の値が 1 人のとき）。

const MAX := 4

@export var enemy_hp_percent: PackedInt32Array = [100, 180, 260, 340]
## 敵の攻撃力。倒れても仲間が残るぶん、1 人あたりの痛さを増やす。
@export var enemy_attack_percent: PackedInt32Array = [100, 130, 140, 150]
@export var break_percent: PackedInt32Array = [100, 170, 240, 300]
## ふつうの攻撃が狙う人数。
@export var targets: PackedInt32Array = [1, 1, 2, 2]
## 全員に当たる行動の種類。このほか、溜めのあとの攻撃も全員に当たる。
@export var all_kinds: Array[StringName] = [&"devour"]
## 勝ったとき、倒れていた人が起き上がる HP（%）。
@export var revive_percent: int = 30
## 支援を仲間へ渡したときの強さ（%）。自分に使うより少し強い。
@export var aid_percent: int = 125
## 渡した回復が「救援」になる、相手の HP（%）。
@export var rescue_hp_percent: int = 30
## コンピューターの仲間が支援を渡す、相手の HP（%。自分より傷ついているときだけ）。
@export var ally_aid_hp_percent: int = 50
## 幕ごとの仲間の成長（%）。
@export var ally_attack_by_act: PackedInt32Array = [100, 130, 165]
@export var ally_hp_by_act: PackedInt32Array = [100, 120, 140]
@export var allies: Array[AllyData] = []
@export var links: Array[PartyLinkData] = []


func at(table: PackedInt32Array, size: int) -> int:
	return table[clampi(size - 1, 0, table.size() - 1)] if not table.is_empty() else 100


## この敵のいまの予告が全員を狙うか。
func hits_all(u: EnemyUnit) -> bool:
	if u.plan == null:
		return false
	if all_kinds.has(u.plan.kind):
		return true
	var before := u.action_at(u.intent_index - 1) if u.intent_index > 0 else null
	return u.plan.is_attack() and before != null and before.kind == &"charge"

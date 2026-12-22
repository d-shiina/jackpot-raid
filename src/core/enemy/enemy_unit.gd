class_name EnemyUnit
extends RefCounted
## 戦闘中の敵 1 体の状態。定義（EnemyData）は共有して書き換えず、変わるものはすべてここに持つ。
## 同じ種類の敵が何体いても混ざらない。計算は Battle と EnemyTraits、行動の決定は EnemyAI。

var data: EnemyData
## 並び順（0 始まり）。出来事の unit に入る。
var index: int = 0
var hp: int
var max_hp: int
var block: int = 0
## 攻撃力の増加（%）。
var strength_percent: int = 0
## 協力の人数による攻撃力（%。強化とは別に掛かり、画面の「攻撃 +」には出さない）。
var party_attack_percent: int = 100
## 予告した行動。決めたあとは、行動するか阻止されるまで変えない。
var plan: EnemyActionData
var intent_index: int = 0
## 狙っている人の番号（協力のときだけ。Battle.member）。
var aims: PackedInt32Array = PackedInt32Array()
## 段階（0 = はじめ、1 = 第 2 段階）。
var phase: int = 0
## 倒れたあとの処理（報酬・仲間の反応）を済ませたか。
var down: bool = false
## ブレイク。broken: 2 = 崩れた（次の行動ができない）/ 1 = 崩れたまま相手の番を迎えている / 0 = 立っている。
var break_value: int = 0
var break_max: int = 0
var broken: int = 0
var break_immune: int = 0
var break_count: int = 0
var statuses := StatusSet.new()
## 固有能力の記憶（名前 → 整数）。
var memo: Dictionary = {}
## 行動ごとの休み（data.actions の番号 → 残りターン）。
var cooldowns: Dictionary = {}
## 部位・核の残り HP（data.parts と同じ並び）。
var part_hp: PackedInt32Array = PackedInt32Array()
## バリア（変異「鉄壁」）。ブロックと違ってターンをまたいで残り、ブレイクではがれる。
var barrier: int = 0
## 逃げ出すまでの残りターン（0 なら逃げない）と、逃げたか。逃げた敵は報酬を残さない。
var flee_left: int = 0
var fled: bool = false
## 倒した一撃の余り（OverkillRules）。
var overkill: int = 0
## 図鑑に残す記録: 1 回の攻撃で受けた最大のダメージ、壊された部位 { id: true }。
var max_hit: int = 0
var parts_broken: Dictionary = {}


func _init(p_data: EnemyData, p_index: int = 0, start: int = 0) -> void:
	data = p_data
	index = p_index
	max_hp = maxi(data.max_hp, 1)
	hp = max_hp
	block = data.start_block
	break_max = data.break_max
	intent_index = maxi(start, 0)
	for p in data.parts:
		part_hp.append(maxi(max_hp * int(p.hp_percent) / 100, 1))


func copy() -> EnemyUnit:
	var c := EnemyUnit.new(data, index)
	for p in (get_script() as Script).get_script_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var v: Variant = get(p.name)
			c.set(p.name, v.duplicate() if v is Dictionary or v is PackedInt32Array else v)
	c.statuses = statuses.copy()
	return c


func alive() -> bool:
	return hp > 0 and not fled


func param(key: StringName, fallback: int = 0) -> int:
	return int(data.trait_params.get(key, fallback))


func note(key: StringName) -> int:
	return int(memo.get(key, 0))


## いまの段階の行動の並び。
func actions() -> Array[EnemyActionData]:
	return data.phase_actions if phase > 0 and not data.phase_actions.is_empty() else data.actions


## 並びの i 番目（くり返し）。
func action_at(i: int) -> EnemyActionData:
	var list := actions()
	return list[posmod(i, list.size())] if not list.is_empty() else null


## いま有効な部位（壊れていないもの）の数。
func parts_left() -> int:
	var n := 0
	for v in part_hp:
		n += 1 if v > 0 else 0
	return n

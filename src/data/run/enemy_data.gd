class_name EnemyData
extends Resource
## 敵 1 種類の定義（data/enemies/*.tres、docs/RUN_SYSTEM.md 4 章）。

@export var id: StringName
@export var display_name: String = ""
## normal / elite / boss
@export var tier: StringName = &"normal"
## 出てくる幕（1 始まり）。
@export var acts: PackedInt32Array = PackedInt32Array([1])
@export var max_hp: int = 100
## 行動の並び（順に繰り返す）。
@export var actions: Array[EnemyActionData] = []
## 最初の行動を並びのどこから始めるか、ランの乱数で決める。
@export var start_random: bool = false
## 戦闘開始時のブロック。
@export var start_block: int = 0
## 倒したときのゴールド（この範囲で抽選）。
@export var gold_min: int = 10
@export var gold_max: int = 20

@export_group("見た目（表示側）")
## 3D モデルの種類。いまは石の番人 1 体だけなので色違い・大きさ・発光色で区別する。
@export var model: StringName = &"stone_guardian"
@export var tint: Color = Color(1, 1, 1)
@export var scale: float = 1.0
@export var glow: Color = Color(0, 0, 0, 0)
@export_multiline var description: String = ""


## GameRules の旧形式（enemy_intent_kinds / enemy_intent_values）から作る。従来の 1 戦用。
static func from_rules(rules: GameRules) -> EnemyData:
	var e := EnemyData.new()
	e.id = &"legacy"
	e.display_name = rules.enemy_name
	e.max_hp = rules.enemy_max_hp
	for i in rules.enemy_intent_kinds.size():
		var v: int = rules.enemy_intent_values[i] if i < rules.enemy_intent_values.size() else 0
		e.actions.append(EnemyActionData.make(rules.enemy_intent_kinds[i], v))
	return e

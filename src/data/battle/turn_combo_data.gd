class_name TurnComboData
extends Resource
## 1 ターンに貯めた成立役の組み合わせ 1 つ（docs/BATTLE_PHASE.md 4 章）。
## 条件は「そのタグを持つスピンの数」。タグは SpinAction.tags() のもの（役の名前と、attack / guard / heal / boost / bonus）。

@export var id: StringName
@export var label: String = ""
@export var description: String = ""
## { タグ: 必要なスピン数 }。すべて満たすと成立する。
@export var requires: Dictionary = {}
## これらのタグが 1 つでもあると成立しない。
@export var excludes: Array[StringName] = []
## 同じ役が何スピンで成立すればよいか（0 なら見ない）。成立した役だけに効果が掛かる。
@export var same_role: int = 0
## 同じ group の組み合わせは、並びで先にあるものだけが効く（3 連と 2 連の重複を防ぐ）。
@export var group: StringName = &""

@export_group("効果（%）")
@export var attack_add: int = 0
@export var guard_add: int = 0
@export var heal_add: int = 0
## ブロックで防いだダメージのうち反撃する割合。
@export var reflect_percent: int = 0

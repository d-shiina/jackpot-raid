class_name AttackPresentationTable
extends Resource
## 成立役 → 攻撃の見せ方の一覧（data/attack_presentations.tres）。見た目だけの設定。

@export var entries: Array[AttackPresentation] = []
## 一覧にない役の見せ方。
@export var fallback: AttackPresentation
## 同じターンで攻撃がつながるたびに、揺れと効果を強める割合。
@export var combo_step: float = 0.18


func pick(symbol: StringName) -> AttackPresentation:
	for e in entries:
		if e.symbols.has(symbol):
			return e
	return fallback

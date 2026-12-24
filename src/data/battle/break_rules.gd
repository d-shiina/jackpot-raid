class_name BreakRules
extends Resource
## ブレイクゲージの調整値（data/break_rules.tres、docs/ENEMIES.md 2 章）。結果に効く値はここだけに置く。

@export_group("たまる量")
## 目押しの判定（PERFECT / GREAT / GOOD / MISS）ごと、リール 1 本ぶん。
@export var grade_points: PackedInt32Array = PackedInt32Array([2, 1, 0, 0])
## 当たった役ごと（1 ヒット）。表に無い攻撃は other。
@export var role_points: Dictionary = {&"sword": 3, &"bolt": 4, &"skull": 4, &"wild": 4, &"bar": 12, &"seven": 20, &"rainbow_seven": 25}
@export var other_points: int = 1
## 弱点の役で攻撃したときの倍率（%）。
@export var weak_percent: int = 200
## 3 スピンの組み合わせ 1 つにつき。
@export var combo_points: int = 4
## RUSH の回転でたまる割合（%）。
@export var rush_percent: int = 50

@export_group("ブレイク中")
## 体勢を崩している間に受けるダメージ（%）。
@export var broken_damage_percent: int = 140
## 復帰のあと、ゲージがたまらないターン数（通常・強敵・ボス）。永久に行動させない戦い方を防ぐ。
@export var immune_turns: Dictionary = {&"normal": 1, &"elite": 1, &"boss": 2}
## ブレイクするたびにゲージが長くなる割合（%）。
@export var growth_percent: int = 25

@export_group("弱点・複数の敵")
## 弱点の役のダメージ（%）。
@export var weak_damage_percent: int = 125
## 狙った敵のほかにも届く役と、その威力（%）。敵が 1 体なら関係ない。
@export var splash_percent: Dictionary = {&"bolt": 50, &"bar": 50, &"seven": 100, &"rainbow_seven": 100}


func role_break(role: StringName) -> int:
	return int(role_points.get(role, other_points))

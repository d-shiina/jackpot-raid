class_name AttackPresentation
extends Resource
## 攻撃 1 種類の見せ方（構図・間・効果）。成立役ごとに AttackPresentationTable が選ぶ。見た目だけで、ダメージや順番は変えない。

## DASH: 駆け寄って斬る / CAST: その場で唱える / HEAVY: 踏み込んで叩きつける
enum Style { DASH, CAST, HEAVY }

@export var id: StringName = &""
@export var symbols: Array[StringName] = []
@export var style: Style = Style.DASH
@export_group("構図（BattleStageConfig.shots の名前）")
## 溜めの構図。空なら変えない。
@export var windup_shot: StringName = &""
## 着弾の構図。続けて出すときは順に使い、同じ技でも角度が変わる。
@export var strike_shots: Array[StringName] = [&"IMPACT"]
## 着弾のあと、敵へ寄る割合（0 = 動かない）。
@export_range(0.0, 0.4) var push: float = 0.06
@export_group("間（秒）")
@export var windup: float = 0.17
## 着弾直前のスロー。
@export var slow: float = 0.0
@export var recover: float = 0.40
@export_group("効果")
## 着弾で床を走る衝撃波の大きさ（メートル。0 = なし）。
@export var shockwave: float = 0.0
## 足元と敵の下に出す魔法陣の大きさ（メートル。0 = なし）。
@export var circle: float = 0.0
## 揺れの倍率。
@export var shake: float = 1.0

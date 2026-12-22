class_name StatusData
extends Resource
## 状態異常 1 種類の定義（data/statuses/*.tres。表は tools/data/gen_statuses.py）。

@export var id: StringName
@export var display_name: String = ""
@export_multiline var description: String = ""
## 効くとき: turn_end = 敵の行動のあと / hit = 攻撃を受けるとき / attack = 攻撃するとき / act = 行動するとき
@export var timing: StringName = &"turn_end"
## 重ね方: add = 強さを足す / refresh = 強さは大きいほう、ターンは延ばす
@export var stacking: StringName = &"add"
@export var max_stacks: int = 99
## ターンの終わりごとに減る強さ（0 ならターン数だけで消える）。
@export var decay: int = 0
## 強さ 1 あたりの量（ダメージ、または %）。
@export var value: int = 1
## 体にとって良い状態か（表示の色）。
@export var good: bool = false
@export var icon: StringName = &"skull"
@export var color: Color = Color(0.8, 0.5, 0.9)

class_name AllyData
extends Resource
## いっしょに戦う仲間（コンピューターが操作）1 人の定義。強さと考え方だけで、見た目は CharacterData を ID で指す。

@export var id: StringName
@export var display_name: String = ""
## 人間が操作する仲間（オンライン）か。名前はその人が付けたもの。
@export var human: bool = false
@export var character: StringName = &"explorer"
## 見た目を見分けるための色（仮。専用のモデルができるまで）。
@export var tint := Color.WHITE
## 前衛か（戦場での立ち位置）。
@export var front: bool = true
## 狙う役（上ほど優先。ターンの回転ごとに順に使う）。
@export var favors: Array[StringName] = [&"sword"]
## 目押しが狙いどおりになる割合（%）と、そのときの誤差（mk）。
@export var aim_percent: int = 50
@export var aim_error_mk: int = 300
## 最大 HP（%、プレイヤーの基準に対して）。
@export var hp_percent: int = 100
## 攻撃力の補正（%）。
@export var attack_percent: int = 100
## 防御回転を使い始める目安: 受ける見込みが HP の何 % 以上か。
@export var guard_percent: int = 40

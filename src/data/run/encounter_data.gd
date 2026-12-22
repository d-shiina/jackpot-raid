class_name EncounterData
extends Resource
## いっしょに現れる敵の組（data/encounters.tres、docs/ENEMIES.md）。先頭が主役で、報酬の区分もそれに従う。

@export var enemy_ids: Array[StringName] = []
@export var acts: PackedInt32Array = PackedInt32Array([1])
@export var tier: StringName = &"normal"
## 出やすさ。
@export var weight: int = 10
## 難しさの目安（1 体の雑魚 = 10）。表の中の釣り合いを見るための値で、計算には使わない。
@export var cost: int = 10
## この幕でこの回数だけ戦ってから出る（始まりに複数の敵や妨害を出さない）。
@export var min_battles: int = 0
## 複数で出るときの 1 体ずつの HP と攻撃力（%）。
@export var hp_percent: int = 100
@export var attack_percent: int = 100

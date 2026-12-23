class_name CharacterAbility
extends Resource
## キャラクターの固有能力。使わない効果は空・0 のままにする。計算は CharacterState。
## RUSH の回転と運命解放中の回転では働かない（魔力が魔力を呼ぶ循環と、RUSH の倍率との掛け算を防ぐため）。

@export var id: StringName
@export var display_name: String = ""
@export_multiline var description: String = ""

@export_group("連撃: 同じターンの攻撃役の成立回数で攻撃力が上がる")
## 段階ごとの与ダメージの増加（%）。先頭が 1 段目。最後の値が上限。空なら連撃なし。
@export var chain_percent: PackedInt32Array = []
## ALL PERFECT の攻撃役で、余分に進む段階。
@export var chain_perfect_steps: int = 0
## そのターンの n 回目の攻撃役で得る魔力。先頭が 1 回目。
@export var chain_mana: PackedInt32Array = []

@export_group("魔力共鳴: 決まった役の成立で魔力を得る")
@export var mana_roles: Array[StringName] = []
## 成立したスピン 1 回で得る魔力と、ALL PERFECT だったときに足す魔力。
@export var mana_per_spin: int = 0
@export var mana_perfect_add: int = 0
## 1 ターンに共鳴で得られる魔力の上限（0 = 上限なし）。
@export var mana_turn_cap: int = 0

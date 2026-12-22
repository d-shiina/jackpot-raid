class_name LotteryRelicData
extends Resource
## 内部抽選に渡す値を変える効果（魔導基板・レリック。docs/EQUIPMENT_SYSTEM.md 7A.1）。
## 抽選そのもの（SlotGame._on_lever の 1 回の乱数）は書き換えず、その直前の抽選表と、抽選のあとの扱いだけを変える。

@export var id: StringName
@export var display_name: String = ""
@export_multiline var description: String = ""

@export_group("抽選表")
## ボーナスの成立確率（%）。300 = 3 倍。role が &"all" ならすべての役。
@export var bonus_percent: int = 100
@export var role: StringName = &"all"

@export_group("威力")
## ボーナスが発動しなかった回転の、敵へのダメージ（%）。50 = 半減（裏基板）。
@export var normal_power_percent: int = 100

@export_group("天井")
## 通常時にフラグなしの回転がこの回数続くと、次の抽選で pity_role が確定する（0 で無し）。
@export var pity_spins: int = 0
@export var pity_role: StringName = &"bar"

@export_group("ボーナスのあと")
## ボーナスの発動後、この回転数のあいだ成立確率を after_bonus_percent にする（確変）。
@export var after_bonus_spins: int = 0
@export var after_bonus_percent: int = 100
## ボーナスの発動時に追加回転 +1 を得る確率（1/10000、連鎖）。乱数は RngService.effect。
@export var after_bonus_free_spin_bp: int = 0

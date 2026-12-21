class_name GameRules
extends Resource
## 役・抽選・目押し・戦闘の調整値（暫定）。結果に効く値はすべてここに置く。数値はすべて整数。

@export_group("内部抽選")
## 抽選で成立する特殊役の絵柄。成立していないゲームでは、この絵柄は有効ラインに揃わない。
@export var jackpot_symbol: StringName = &"seven"
## 大当たりフラグの成立確率（jackpot_odds 分の 1）。成立したら揃うまで持ち越す。
@export var jackpot_odds: int = 10
## 何の代わりにもなる絵柄（大当たり絵柄の代わりにはならない）。
@export var wild_symbol: StringName = &"wild"
## 役にならない絵柄。
@export var blank_symbol: StringName = &"blank"

## 通常の絵柄（剣・盾など）を引き込んでくれる最大コマ数。大きいほど揃いやすい。大当たり絵柄は常に最大滑りまで引き込む。
@export_range(0, 4) var assist_slip: int = 2

@export_group("目押し判定")
## 滑りコマ数（0〜4）ごとの倍率（%）。滑りなし = PERFECT。
@export var grade_percent_by_slip: PackedInt32Array = PackedInt32Array([200, 150, 100, 75, 50])
@export var grade_name_by_slip: PackedStringArray = PackedStringArray(["PERFECT", "GREAT", "GOOD", "GOOD", "MISS"])

@export_group("役の効果")
## 絵柄ごとの基本値。剣=ダメージ、盾=ブロック、ハート=回復、雷=1個あたりのダメージ、
## ドクロ=ダメージ、宝石=倍率段階、赤7=ダメージ、ワイルド=ダメージ。
@export var role_power: Dictionary = {
	&"sword": 6, &"shield": 6, &"heart": 5, &"bolt": 3, &"skull": 14, &"gem": 1, &"seven": 40, &"wild": 12,
}
## ドクロ成立時に自分が受けるダメージ。
@export var skull_self_damage: int = 4
## 宝石1段階あたりの与ダメージ増加（%）。戦闘中ずっと残る。
@export var gem_bonus_percent: int = 25

@export_group("戦闘")
## 1 ターンに回せる回数。使い切ると敵が 1 回行動する。
@export_range(1, 9) var spins_per_turn: int = 3
@export var player_max_hp: int = 60
@export var enemy_name: String = "宵の番人"
## 1 ターン 3 スピン制に合わせた暫定値（2026-12-21、tools/sim/sim_battle.gd の試算で、狙わずに止める打ち手の撃破率が 4 割強）。
@export var enemy_max_hp: int = 210
## 敵の行動の並び（順に繰り返す）。attack = 攻撃、guard = ブロック。
@export var enemy_intent_kinds: Array[StringName] = [&"attack", &"attack", &"guard", &"attack"]
@export var enemy_intent_values: PackedInt32Array = PackedInt32Array([10, 14, 16, 22])


func grade_percent(slip: int) -> int:
	return grade_percent_by_slip[clampi(slip, 0, grade_percent_by_slip.size() - 1)]


func grade_name(slip: int) -> String:
	return grade_name_by_slip[clampi(slip, 0, grade_name_by_slip.size() - 1)]

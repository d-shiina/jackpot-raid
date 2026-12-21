class_name RushSimConfig
extends Resource
## RUSH のバランス検証（tools/sim/rush_sim.gd）の前提値。ゲームの結果には効かない。
## BAR と虹 7 はまだリールに無いので、RUSH 中の 1 回転あたりの成立確率を仮に置いている（bp）。

@export var trials: int = 100000
@export var seed_value: int = 20261221
## RUSH 中の 1 回転で成立する役の確率（bp）。1 回転に 1 役だけ、とみなす。
@export var role_bp: Dictionary = {&"bar": 800, &"seven": 400, &"rainbow_seven": 100, &"bolt": 1500}
## 攻撃倍率 100% のときの 1 回転あたりの平均与ダメージ（いまの戦闘の剣・雷・赤 7 などの平均の仮置き）。
@export var base_damage_per_spin: int = 20
## 1 回転の操作時間（レバー〜3 本停止〜判定、演出を除く。ミリ秒）。
@export var spin_ms: int = 3500
## 協力プレイ: 人数、1 ターンの基本回転数、基本回転 1 回で RUSH に突入する確率（bp）、試行ターン数。
@export var players: int = 4
@export var basic_spins_per_turn: int = 3
@export var entry_bp_per_basic_spin: int = 700
@export var multi_turns: int = 100000
## 協力プレイで比べる 1 フェーズの消化上限（0 = 無制限）。
@export var phase_caps: PackedInt32Array = PackedInt32Array([0, 20, 10, 5])

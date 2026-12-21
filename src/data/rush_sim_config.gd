class_name RushSimConfig
extends Resource
## RUSH のバランス検証（tools/sim/rush_sim.gd）の前提値。ゲームの結果には効かない。
## ボーナス（BAR・赤 7・虹 7）は本番と同じ内部抽選（data/bonus_lottery.tres、設定・RUSH ランク別）で引く。
## 目押しは「フラグがある回転で揃えられる確率」と「揃えたときの判定の割合」で近似する。

@export var trials: int = 100000
@export var seed_value: int = 20261221
## ボーナス以外で RUSH に関わる通常役（雷鳴の祝福の雷など）の 1 回転あたりの成立確率（bp）。
@export var normal_role_bp: Dictionary = {&"bolt": 1500}
## フラグがある回転で、そのボーナスを揃えられる確率（bp）。揃えられなければ持ち越す。
@export var aim_success_bp: int = 6000
## 揃えたときの判定の割合（bp）。[PERFECT, GREAT]。残りは GOOD / MISS（恩恵なし）。
@export var bonus_grade_bp: PackedInt32Array = PackedInt32Array([500, 1500])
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

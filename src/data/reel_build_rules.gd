class_name ReelBuildRules
extends Resource
## リール構築（デッキ構築にあたる改造）の制限（すべて暫定）。仕様: docs/REEL_BUILD.md

@export var initial_cells: int = 16
@export var min_cells: int = 12
## 暴食の顎が戦闘中に食べるとき、ここまで短くなる（戦闘が終わると戻る）。
@export var eaten_min_cells: int = 10
@export var max_cells: int = 30
## 1 本のリールに置ける同じ役の絵柄（元の絵柄で数える。特殊絵柄も含む）の上限。
@export var max_same_symbol: int = 4
## ワイルドの上限（左・中央・右）。初期は中央だけに置き、左右はあとから足して広げる（D-128）。
## 左右を増やすと、ワイルドだけで 5 ラインがいつも揃う（D-112 の試算）。変えたら ResonanceRules.full_max_wild（合計）も見直す。
@export var max_wild_by_reel: PackedInt32Array = [1, 3, 1]
## 絵柄の追加と「コマを強化」を、3 本のリールへ 1 コマずつまとめて施す（D-113）。役は 3 本そろって成立するので、1 本だけでは効き目が薄い。
@export var spread_ops: bool = true
## ボーナス絵柄（BAR・赤 7・虹 7）を通常の改造で触れるか。
@export var bonus_editable: bool = false
## 通常の戦闘報酬で行える改造の回数。
@export var ops_per_battle_reward: int = 1
## 改造の出どころごとの回数（-1 = 無制限）。workshop は、整備所の 1 回の調整で交換できる回数。
@export var ops_by_source: Dictionary = {&"battle_reward": 1, &"shop": -1, &"smith": -1, &"event": -1, &"workshop": -1, &"debug": -1}

## 整備所の並べ替えは無料。ただし、つながり（同じ絵柄が隣り合うところと、成立しているシナジー。AutoPlacer.bond_count）が前より増えるときは、増えた 1 つごとに払う（ゴールド）。
## 無料だと、同じ絵柄を隣へ集めるだけの遊び方がいつも最強になる（docs/reports/REWARD_BALANCE_REPORT.md）。
@export var workshop_bond_price: int = 200

@export_group("レア改造")
## ボーナス絵柄（BAR・赤 7・虹 7）は、複製・整列・移植のときだけ動かせる。1 本のリールにこの枚数まで。
@export var rare_bonus_cap: int = 3
## 共鳴刻印の付いた 3 コマの共鳴の強さに足す（%）。
@export var seal_strength: int = 60
## 黄金化したコマ: 役・共鳴の効果に足す（%）と、1 回転に 1 コマにつき増える戦闘後のゴールド（+%。1 戦闘の合計は共鳴のゴールドの上限まで）。
@export var golden_power: int = 20
@export var golden_gold: int = 3

@export_group("進化")
## 1 回の進化で変わるコマの数（選んだコマと、同じリールの同じ絵柄のうち近いもの）。
@export var evolve_cells: int = 2

@export_group("強化")
@export var max_upgrade: int = 3
## 強化 1 段階あたりの効果の増加（%）。
@export var upgrade_power_percent: int = 25
## 確定前に蹴飛ばし不能な配列を全押し位置で検査する（重い。数秒）。
@export var check_kick_on_commit: bool = true


## リール reel に置けるワイルドの枚数。
func wild_cap(reel: int) -> int:
	return mini(max_wild_by_reel[reel] if reel < max_wild_by_reel.size() else 1, max_same_symbol)

class_name ReelBuildRules
extends Resource
## リール構築（デッキ構築にあたる改造）の制限（すべて暫定）。仕様: docs/REEL_BUILD.md

@export var initial_cells: int = 21
@export var min_cells: int = 15
@export var max_cells: int = 30
## 1 本のリールに置ける同じ役の絵柄（元の絵柄で数える。特殊絵柄も含む）の上限。
@export var max_same_symbol: int = 6
@export var max_wild: int = 2
## ボーナス絵柄（BAR・赤 7・虹 7）を通常の改造で触れるか。
@export var bonus_editable: bool = false
## 通常の戦闘報酬で行える改造の回数。
@export var ops_per_battle_reward: int = 1
## 改造の出どころごとの回数（-1 = 無制限）。
@export var ops_by_source: Dictionary = {&"battle_reward": 1, &"shop": -1, &"smith": -1, &"event": -1, &"debug": -1}
@export var max_upgrade: int = 3
## 強化 1 段階あたりの効果の増加（%）。
@export var upgrade_power_percent: int = 25
## 確定前に蹴飛ばし不能な配列を全押し位置で検査する（重い。数秒）。
@export var check_kick_on_commit: bool = true

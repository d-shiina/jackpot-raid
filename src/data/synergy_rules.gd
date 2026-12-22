class_name SynergyRules
extends Resource
## 隣接シナジー全体の決まり（data/synergy_rules.tres）。

## シナジーを使うか（切ると従来どおりの戦闘。比較検証用）。
@export var enabled: bool = true
## ワイルドを、並びの中の好きな絵柄として数えるか（U-801）。
@export var wild_counts_as_any: bool = false
## 役ごとの、シナジーによる効果の合計の上限（+%）。複数のシナジーが同じ役を強くしたときの歯止め。
@export var role_power_cap: int = 60
@export var follow_chance_cap_bp: int = 10000
@export var follow_power_cap: int = 50
@export var heal_to_block_cap: int = 100
@export var counter_cap: int = 100
@export var gold_cap: int = 50

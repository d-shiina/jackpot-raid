class_name PlacementRules
extends Resource
## おすすめ配置の評価と、成立率の試算の条件（data/placement_rules.tres）。ゲームの結果には影響しない（助言の並び順だけ）。

@export_group("成立率の試算の条件")
## 「狙って押す」ときの誤差（mk。1 コマ = 1000）。早めを狙い、押す位置は絵柄の中心の 0〜2 倍手前で一様。
@export var aim_error_mk: int = 1000

@export_group("評価の重み")
## 1 回転あたりの効果（攻撃 + ブロック + 回復）が 1% 増えるごとの点。狙って押したときの試算を使う。
@export var weight_power: float = 1.5
## 新しいシナジー 1 つ。
@export var weight_new: float = 60.0
## 効果が重なる（2 つ目が成立する）。
@export var weight_stack: float = 40.0
## シナジーが消える（重なりが減る）。
@export var weight_lost: float = -90.0
## あと 1 枚で成立する形に近づく。
@export var weight_progress: float = 18.0
## 対象の絵柄の成立率（狙ったとき）が 1 ポイント上がるごと。
@export var weight_hit: float = 1.5
## 何かが揃う割合（適当に押したとき）が 1 ポイント上がるごと。既存の配列への影響。
@export var weight_any: float = 1.0
## 最大出現間隔が 1 コマ縮むごと（目押しの待ちが減る）。
@export var weight_gap: float = 1.0
## 同じ理由の候補を 2 つ目以降に出すときに引く点（似た候補ばかりにしない）。
@export var same_reason_penalty: float = 45.0
## 縦役（共鳴）が新しくできる・停止位置が増える・減る・なくなる。
@export var weight_resonance_new: float = 45.0
@export var weight_resonance_more: float = 15.0
@export var weight_resonance_less: float = -15.0
@export var weight_resonance_lost: float = -60.0
## 新しい複合役 1 つに届くようになる。
@export var weight_formation: float = 8.0
## 1 回転あたりの効果をまとめるときの、ブロックと回復の重み（攻撃 = 1）。
@export var block_value: float = 0.8
@export var heal_value: float = 1.0
@export_range(1, 5) var suggestions: int = 3

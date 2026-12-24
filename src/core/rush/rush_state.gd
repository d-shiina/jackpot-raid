class_name RushState
extends RefCounted
## 1 人ぶんの RUSH の状態（値だけ。処理は RushController）。

enum Mode { NONE, RUSH, SECOND_WIND }

var mode: Mode = Mode.NONE
## 現在のランク（RUSH 中）。SECOND WIND 中は復帰先のランク。
var rank: int = 0
var stock: int = 0
## 連チャン数（この RUSH で消化した RUSH 回転数。SECOND WIND の回転は数えない）。
var chain: int = 0
## 突入（または復帰）してから消化した RUSH 回転数。最低保証の判定に使う。
var spins_since_entry: int = 0
## この RUSH の累計ダメージ（SECOND WIND 中も含む）。
var total_damage: int = 0
var max_rank: int = 0
var second_wind_used: int = 0
var second_wind_left: int = 0
var second_wind_total: int = 0
## この RUSH で SECOND WIND の回転を何回消化したか。
var second_wind_spins: int = 0
var stock_gained: int = 0
var stock_lost_to_cap: int = 0


## ストック獲得の端数の積み立て（1/100 ストック単位。U-411 のランク別倍率）。
var stock_fraction: int = 0
## 減らしたストックの振り替えで得た攻撃倍率の加算（%）。
var cut_attack_percent: int = 0
## 減らしたストック（1/100 単位、集計用）。
var stock_cut_units: int = 0


func is_active() -> bool:
	return mode != Mode.NONE


func clear() -> void:
	mode = Mode.NONE
	rank = 0
	stock = 0
	chain = 0
	spins_since_entry = 0
	total_damage = 0
	max_rank = 0
	second_wind_used = 0
	second_wind_left = 0
	second_wind_total = 0
	second_wind_spins = 0
	stock_gained = 0
	stock_lost_to_cap = 0
	stock_fraction = 0
	cut_attack_percent = 0
	stock_cut_units = 0

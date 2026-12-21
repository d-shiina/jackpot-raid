class_name RushRules
extends Resource
## RUSH・設定・SECOND WIND の調整値（すべて暫定）。結果に効く値はすべてここに置く。
## 確率は「1 万分率（bp）」の整数。7000 = 70%。浮動小数は使わない。
## 仕様: docs/RUSH_SYSTEM.md

@export_group("RUSH ランク")
## ランクの内部名。0 = JACKPOT RUSH、1 = HEAVEN'S GATE、2 = GOD'S DOMAIN。数を増やせばランクも増える。
@export var rank_ids: Array[StringName] = [&"jackpot_rush", &"heavens_gate", &"gods_domain"]
@export var rank_names: PackedStringArray = PackedStringArray(["JACKPOT RUSH", "HEAVEN'S GATE", "GOD'S DOMAIN"])
## ランクごとの基本攻撃倍率（%）。
@export var rank_attack_percent: PackedInt32Array = PackedInt32Array([200, 300, 500])
## 継続率の表。[ランク][設定 - 1] の bp。
@export var continue_bp_table: Array[PackedInt32Array] = [
	PackedInt32Array([7000, 7100, 7200, 7300, 7400, 7500]),
	PackedInt32Array([8500, 8600, 8700, 8800, 8900, 9000]),
	PackedInt32Array([9000, 9100, 9200, 9300, 9400, 9500]),
]
## 継続率の上限（bp）。装備などで足し込んでもこれを超えない（無限ループ防止の一部）。
@export var continue_bp_cap: int = 9800
## 突入時に保証する回転数。この回転数に達するまでは継続抽選をせずに次の回転へ進む。
@export var min_guaranteed_spins: int = 1

@export_group("突入")
## 通常戦闘で成立したときに RUSH へ突入する絵柄と、突入するランク。
@export var entry_rank_by_symbol: Dictionary = {&"seven": 0, &"rainbow_seven": 1}

@export_group("ストックと昇格")
@export var stock_max: int = 5
## RUSH 中に成立したとき（1 ラインごと）に得るストック数。
@export var stock_by_symbol: Dictionary = {&"bar": 1, &"seven": 2}
## RUSH 中に成立するとランクを 1 段階上げる絵柄。
@export var upgrade_symbol: StringName = &"rainbow_seven"
## 最上位ランクで昇格の絵柄が成立したとき（昇格できないとき）に得るストック数。
@export var top_rank_upgrade_stock: int = 3
## ランクごとのストック獲得の倍率（%）。[JACKPOT RUSH, HEAVEN'S GATE, GOD'S DOMAIN]。U-411（2026-12-21 の人間の指示）:
## 上位は 50%、最上位は 25%。端数は RUSH ごとに積み立てて、たまったら 1 個にする（期待値どおり。乱数は使わない）。
## 全部の獲得経路（絵柄・目押し・最上位の昇格・レリック）に掛かる。
@export var stock_gain_percent_by_rank: PackedInt32Array = PackedInt32Array([100, 35, 15])
## 減らしたストック 1 個ぶんを、その RUSH の攻撃倍率の加算（%）に振り替える。0 なら振り替えない（検討中の案、U-411）。
@export var stock_cut_attack_percent: int = 0
## 振り替えの上限（%）。
@export var stock_cut_attack_cap_percent: int = 100

@export_group("SECOND WIND")
@export var second_wind_enabled: bool = true
@export var second_wind_spins: int = 3
## 1 回転ごとの引き戻し確率（bp）。
@export var second_wind_return_bp: int = 1000
## 1 回の RUSH で使える回数。復帰後・昇格後も使用回数は残る。
@export var second_wind_uses_per_rush: int = 1
## SECOND WIND 中に成立した役でストック・昇格を得られるか（未確定 U-404。暫定: 得られない）。
@export var second_wind_allows_stock: bool = false

@export_group("設定")
@export var setting_min: int = 1
@export var setting_max: int = 6
## ラン開始時の設定。
@export var setting_start: int = 1

@export_group("進行と安全装置")
## 1 回の RUSH の回転数の上限。達したら強制終了する（無限ループ防止）。
@export var max_spins_per_rush: int = 500
## 1 回の RUSH フェーズで消化できる RUSH 回転数（0 = 無制限）。ソロ用。
@export var spins_per_phase_solo: int = 0
## 協力プレイで 1 回の RUSH フェーズで消化できる回転数。残りは次ターンの RUSH フェーズへ繰り越す。
@export var spins_per_phase_multi: int = 10
## 戦闘が終わったら RUSH を終える（未確定 U-410。暫定: 終える）。
@export var end_rush_on_battle_end: bool = true


func rank_count() -> int:
	return rank_ids.size()


func top_rank() -> int:
	return rank_count() - 1


func rank_name(rank: int) -> String:
	return rank_names[clampi(rank, 0, rank_names.size() - 1)] if not rank_names.is_empty() else ""


## ランク rank でのストック獲得の倍率（%）。
func stock_gain_percent(rank: int) -> int:
	if stock_gain_percent_by_rank.is_empty():
		return 100
	return stock_gain_percent_by_rank[clampi(rank, 0, stock_gain_percent_by_rank.size() - 1)]


func attack_percent(rank: int) -> int:
	return rank_attack_percent[clampi(rank, 0, rank_attack_percent.size() - 1)] if not rank_attack_percent.is_empty() else 100


## ランク rank・設定 setting の継続率（bp）。
func continue_bp(rank: int, setting: int) -> int:
	if continue_bp_table.is_empty():
		return 0
	var row: PackedInt32Array = continue_bp_table[clampi(rank, 0, continue_bp_table.size() - 1)]
	if row.is_empty():
		return 0
	return row[clampi(setting - setting_min, 0, row.size() - 1)]

class_name RushModifiers
extends RefCounted
## レリック・装備・セット効果を合算した、RUSH・設定・SECOND WIND への修正値。
## 効果の出どころ（レリックか装備か）はここで区別しない。足し込む側が add_relic / add_stock_trigger を呼ぶ。

var setting_fixed: int = 0
var max_hp_percent: int = 0
var attack_bonus_percent: int = 0
var continue_bonus_bp: int = 0
var entry_stock: int = 0
var rank_on_first_max_setting: int = -1
var second_wind_extra_spins: int = 0
## 最終回転の確率倍率（%）。複数あれば掛け合わせる。100 = 変化なし。
var second_wind_last_spin_percent: int = 100
var second_wind_return_stock: int = 0
var second_wind_return_rank_up: int = 0
## 追加のストック獲得条件。[{ "symbol", "bp", "amount", "source" }]
var stock_triggers: Array[Dictionary] = []
var relic_ids: Array[StringName] = []


## レリックを足し込む。設定の増減（setting_delta）は取得の瞬間の出来事なので MachineSetting 側で扱う。
func add_relic(relic: RushRelicData) -> void:
	relic_ids.append(relic.id)
	if relic.setting_fixed != 0:
		setting_fixed = relic.setting_fixed
	max_hp_percent += relic.max_hp_percent
	attack_bonus_percent += relic.attack_bonus_percent
	entry_stock += relic.entry_stock
	if relic.rank_on_first_max_setting >= 0:
		rank_on_first_max_setting = maxi(rank_on_first_max_setting, relic.rank_on_first_max_setting)
	second_wind_extra_spins += relic.second_wind_extra_spins
	if relic.second_wind_last_spin_percent > 0:
		second_wind_last_spin_percent = second_wind_last_spin_percent * relic.second_wind_last_spin_percent / 100
	second_wind_return_stock += relic.second_wind_return_stock
	second_wind_return_rank_up += relic.second_wind_return_rank_up
	if relic.stock_trigger_symbol != &"" and relic.stock_trigger_bp > 0:
		add_stock_trigger(relic.stock_trigger_symbol, relic.stock_trigger_bp, relic.stock_trigger_amount, relic.id)


## 装備・セット効果からストック獲得条件を足すための入口。
func add_stock_trigger(symbol: StringName, bp: int, amount: int, source: StringName) -> void:
	stock_triggers.append({"symbol": symbol, "bp": bp, "amount": amount, "source": source})


func has_relic(id: StringName) -> bool:
	return relic_ids.has(id)

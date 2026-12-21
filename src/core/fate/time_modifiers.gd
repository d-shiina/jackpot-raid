class_name TimeModifiers
extends RefCounted
## レリック・装備・セット効果を合算した、時間干渉への修正値（ランごと）。

var assist_bp: int = 0
var assist_level: StringName = &""
var assist_extra_spins: int = 0
## [{ symbol, bp, level, source }]
var reach_slows: Array[Dictionary] = []
var base_speed_percent: int = 100
var slow_success_damage: int = 0
var slow_success_mana: int = 0
var foresight_bp: int = 0
var fate_rate_percent: int = 100
var reversal_charges: int = 0
var reversal_bp: int = 0
var relic_ids: Array[StringName] = []


func add(relic: TimeRelicData) -> void:
	relic_ids.append(relic.id)
	assist_bp += relic.assist_bp
	if relic.assist_level != &"":
		assist_level = relic.assist_level
	assist_extra_spins += relic.assist_extra_spins
	if relic.reach_slow_symbol != &"" and relic.reach_slow_bp > 0:
		reach_slows.append({"symbol": relic.reach_slow_symbol, "bp": relic.reach_slow_bp, "level": relic.reach_slow_level, "source": relic.id})
	if relic.base_speed_percent > 0:
		base_speed_percent = base_speed_percent * relic.base_speed_percent / 100
	slow_success_damage += relic.slow_success_damage
	slow_success_mana += relic.slow_success_mana
	foresight_bp += relic.foresight_bp
	if relic.fate_rate_percent > 0:
		fate_rate_percent = fate_rate_percent * relic.fate_rate_percent / 100
	reversal_charges += relic.reversal_charges
	reversal_bp = maxi(reversal_bp, relic.reversal_bp)

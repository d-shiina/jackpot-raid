class_name LotteryModifiers
extends RefCounted
## LotteryRelicData を合算した、内部抽選への修正（ランごと）。

var bonus_mods: Array[Dictionary] = []
var normal_power_percent: int = 100
var pity_spins: int = 0
var pity_role: StringName = &""
var after_bonus_spins: int = 0
var after_bonus_percent: int = 100
var after_bonus_free_spin_bp: int = 0
var relic_ids: Array[StringName] = []


func add(r: LotteryRelicData) -> void:
	relic_ids.append(r.id)
	if r.bonus_percent != 100:
		bonus_mods.append({"source": r.id, "role": r.role, "percent": r.bonus_percent})
	normal_power_percent = normal_power_percent * r.normal_power_percent / 100
	if r.pity_spins > 0 and (pity_spins == 0 or r.pity_spins < pity_spins):
		pity_spins = r.pity_spins
		pity_role = r.pity_role
	after_bonus_spins = maxi(after_bonus_spins, r.after_bonus_spins)
	if r.after_bonus_spins > 0:
		after_bonus_percent = after_bonus_percent * r.after_bonus_percent / 100
	after_bonus_free_spin_bp += r.after_bonus_free_spin_bp

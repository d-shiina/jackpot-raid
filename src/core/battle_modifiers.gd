class_name BattleModifiers
extends RefCounted
## 戦闘・役の判定に効くレリックの効果を足し合わせたもの（ランごと）。BattleRelicData を add_relic で足す。

var min_match: int = 3
var extra_wild_symbols: Array[StringName] = []
var center_wild: bool = false
var copy_left_to_right: bool = false
var diagonal_line_percent: int = 100
var role_power_bonus: Dictionary = {}
var combo_strike_bonus: Dictionary = {}
var gem_bonus_add: int = 0
var attack_bonus_percent: int = 0
var perfect_effect_add: int = 0
var max_hp_add: int = 0
var start_block: int = 0
var heal_after_battle: int = 0
var spins_per_turn_add: int = 0
var guard_block_add: int = 0
var skull_self_damage_add: int = 0
var resonance_power_add: int = 0
var twin_strike_power: int = 0
var cross_mana: int = 0
var bolt_resonance_chase: int = 0
var heart_overflow_block: int = 0
var skull_rage_percent: int = 0
var formation_free_spin: bool = false
var resonance_sight: bool = false
var heart_mana: int = 0
var ultimate_flat_cost: bool = false
var ultimate_power_percent: int = 0
var shield_eat_percent: int = 0
var gold_percent: int = 0
var shop_price_percent: int = 0
var relic_ids: Array[StringName] = []


func add_relic(r: BattleRelicData) -> void:
	relic_ids.append(r.id)
	if r.min_match > 0:
		min_match = mini(min_match, r.min_match)
	for s in r.extra_wild_symbols:
		if not extra_wild_symbols.has(s):
			extra_wild_symbols.append(s)
	center_wild = center_wild or r.center_wild
	copy_left_to_right = copy_left_to_right or r.copy_left_to_right
	if r.diagonal_line_percent > 0:
		diagonal_line_percent = diagonal_line_percent * r.diagonal_line_percent / 100
	for k in r.combo_strike_bonus:
		combo_strike_bonus[k] = int(combo_strike_bonus.get(k, 0)) + int(r.combo_strike_bonus[k])
	for k in r.role_power_bonus:
		role_power_bonus[k] = int(role_power_bonus.get(k, 0)) + int(r.role_power_bonus[k])
	gem_bonus_add += r.gem_bonus_add
	attack_bonus_percent += r.attack_bonus_percent
	perfect_effect_add += r.perfect_effect_add
	max_hp_add += r.max_hp_add
	start_block += r.start_block
	heal_after_battle += r.heal_after_battle
	spins_per_turn_add += r.spins_per_turn_add
	guard_block_add += r.guard_block_add
	skull_self_damage_add += r.skull_self_damage_add
	resonance_power_add += r.resonance_power_add
	twin_strike_power += r.twin_strike_power
	cross_mana += r.cross_mana
	bolt_resonance_chase += r.bolt_resonance_chase
	heart_overflow_block += r.heart_overflow_block
	skull_rage_percent += r.skull_rage_percent
	formation_free_spin = formation_free_spin or r.formation_free_spin
	resonance_sight = resonance_sight or r.resonance_sight
	heart_mana += r.heart_mana
	ultimate_flat_cost = ultimate_flat_cost or r.ultimate_flat_cost
	ultimate_power_percent += r.ultimate_power_percent
	shield_eat_percent = maxi(shield_eat_percent, r.shield_eat_percent)
	gold_percent += r.gold_percent
	shop_price_percent += r.shop_price_percent


## LineJudge に渡す判定の修正。何も無ければ空。
func judge_mods() -> Dictionary:
	var d := {}
	if min_match < 3:
		d["min_match"] = min_match
	if not extra_wild_symbols.is_empty():
		d["extra_wild"] = extra_wild_symbols
	if center_wild:
		d["center_wild"] = true
	if copy_left_to_right:
		d["copy_left_to_right"] = true
	return d

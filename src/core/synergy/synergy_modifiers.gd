class_name SynergyModifiers
extends RefCounted
## 成立しているシナジーの効果を足し合わせたもの。リール構成が変わるたびに作り直す（SlotGame._refresh_synergies）。

var role_power: Dictionary = {}
## 追加攻撃 [{ "id", "role", "chance_bp", "power_percent", "symbol" }]
var follows: Array[Dictionary] = []
var heal_to_block_percent: int = 0
var counter_percent: int = 0
var gold_percent: int = 0


## state: SynergyDetector.detect の戻り値。
static func from_state(state: Dictionary, catalog: SynergyCatalog) -> SynergyModifiers:
	var m := SynergyModifiers.new()
	var r := catalog.rules
	for s in catalog.list:
		var n: int = state.stacks.get(s.id, 0)
		if n <= 0:
			continue
		for role: StringName in s.role_power:
			m.role_power[role] = mini(int(m.role_power.get(role, 0)) + int(s.role_power[role]) * n, r.role_power_cap)
		if s.follow_role != &"" and s.follow_chance_bp > 0:
			# 必ず起きる追加攻撃は威力が、確率のものは確率が重なる
			var sure := s.follow_chance_bp >= 10000
			m.follows.append({"id": s.id, "role": s.follow_role, "symbol": s.follow_symbol,
				"chance_bp": mini(s.follow_chance_bp * (1 if sure else n), r.follow_chance_cap_bp),
				"power_percent": mini(s.follow_power_percent * n, r.follow_power_cap) if sure else s.follow_power_percent})
		m.heal_to_block_percent = mini(m.heal_to_block_percent + s.heal_to_block_percent * n, r.heal_to_block_cap)
		m.counter_percent = mini(m.counter_percent + s.counter_percent * n, r.counter_cap)
		m.gold_percent = mini(m.gold_percent + s.gold_percent * n, r.gold_cap)
	return m

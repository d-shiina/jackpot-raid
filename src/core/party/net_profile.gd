class_name NetProfile
extends RefCounted
## 戦闘の始めに全員へ配る、1 人ぶんの戦い方（HP・レリックや装備による戦闘の修正・リールの配列）。
## これと毎ターンの行動があれば、ほかの端末でも同じ戦闘を計算できる。

## SlotGame._push_battle_mods が Battle へ入れる値。
const MODS: Array[String] = ["gem_bonus_add", "skull_self_add", "role_power_bonus", "combo_strike_bonus", "counter_percent", "awaken", "shield_eat_percent"]


## hp: ランから持ち越す HP。
static func of(game: SlotGame, hp: int) -> Dictionary:
	var top := game.player_max_hp()
	return {"max_hp": top, "hp": clampi(hp, 1, top), "start_block": game.battle_mods.start_block,
		"gem_bonus_add": game.battle_mods.gem_bonus_add, "skull_self_add": game.battle_mods.skull_self_damage_add,
		"role_power_bonus": game.role_power_total(), "combo_strike_bonus": game.battle_mods.combo_strike_bonus.duplicate(), "counter_percent": game.synergy_mods.counter_percent, "awaken": game.awaken_pack(), "shield_eat_percent": game.battle_mods.shield_eat_percent,
		"strips": game.machine.config.strips.map(func(s: ReelStrip) -> Array: return Array(s.symbols))}


static func apply(p: Dictionary, game: SlotGame) -> void:
	var b := game.battle
	b.player_max_hp = maxi(int(p.get("max_hp", b.player_max_hp)), 1)
	b.player_hp = clampi(int(p.get("hp", b.player_max_hp)), 1, b.player_max_hp)
	b.player_block = maxi(int(p.get("start_block", 0)), 0)
	for k in MODS:
		if p.has(k) and typeof(p[k]) == typeof(b.get(k)):
			b.set(k, p[k])
	# 観戦で見せるリールの並び（計算には使わない）
	var strips: Array = p.get("strips", [])
	if strips.size() == SlotMachine.REEL_COUNT and strips.all(func(s: Variant) -> bool: return s is Array and not s.is_empty()):
		var c: SlotConfig = game.machine.config.duplicate()
		var list: Array[ReelStrip] = []
		for s: Array in strips:
			var r := ReelStrip.new()
			for x: Variant in s:
				r.symbols.append(StringName(str(x)))
			list.append(r)
		c.strips = list
		game.machine.config = c

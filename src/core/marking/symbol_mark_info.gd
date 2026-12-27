class_name SymbolMarkInfo
extends RefCounted
## 絵柄の説明（マーキングの一覧のツールチップ用）。SlotGame の公開されている値を読むだけで、何も変えない。
## 内部成立しているフラグ・告知の予定・確率など、プレイヤーに見せていない値は読まない（tests/test_marking.gd で確認）。

const ATTACK_SYMBOLS: Array[StringName] = [&"sword", &"bolt", &"skull", &"wild", &"bar", &"seven", &"rainbow_seven"]


## { symbol, name, effect（基本効果の文）, percent（いまの効果の倍率 %。役にならない絵柄は -1）,
##   counts: リールごとの枚数, related: 関連する装備・レリック・改造の文の配列 }
## sources: [{ label, description, effects: Array[Resource] }]（sources_of で作る）
static func describe(game: SlotGame, symbol_set: SymbolSet, symbol: StringName, sources: Array[Dictionary] = []) -> Dictionary:
	var def := symbol_set.get_symbol(symbol)
	return {
		"symbol": symbol,
		"name": def.display_name if def != null and def.display_name != "" else String(symbol),
		"effect": effect_text(game, symbol),
		"percent": effect_percent(game, symbol),
		"counts": counts(game.machine.config.strips, symbol),
		"related": _related(game, symbol, sources),
	}


## いまのリールにある絵柄（symbol_set の並び順。役にならない絵柄は最後）。
static func available(strips: Array[ReelStrip], symbol_set: SymbolSet, blank: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for s in symbol_set.symbols:
		if s.id != blank and _exists(strips, s.id):
			out.append(s.id)
	if _exists(strips, blank):
		out.append(blank)
	return out


static func counts(strips: Array[ReelStrip], symbol: StringName) -> PackedInt32Array:
	var out := PackedInt32Array()
	for s in strips:
		out.append(s.symbols.count(symbol))
	return out


static func effect_text(game: SlotGame, symbol: StringName) -> String:
	var rules := game.rules
	var power: int = rules.role_power.get(symbol, 0)
	match symbol:
		&"sword": return "敵に %d ダメージ" % power
		&"shield": return "ブロック +%d" % power
		&"heart": return "HP を %d 回復" % power
		&"bolt": return "敵に %d × 盤面の雷の数 ダメージ" % power
		&"skull": return "敵に %d ダメージ。自分も %d 受ける" % [power, maxi(rules.skull_self_damage + game.battle_mods.skull_self_damage_add, 0)]
		&"gem": return "この戦闘の与ダメージ +%d%%（重なる）" % (rules.gem_bonus_percent + game.battle_mods.gem_bonus_add)
		&"wild": return "通常の絵柄の代わりになる。3 つで %d ダメージ" % power
	if symbol == rules.blank_symbol:
		return "役にならない"
	if rules.is_bonus(symbol):
		var text := "敵に %d ダメージ" % power
		var rr := game.rush_rules
		if rr.entry_rank_by_symbol.has(symbol):
			text += "。%sに突入" % ("上位 RUSH " if int(rr.entry_rank_by_symbol[symbol]) > 0 else "RUSH ")
		if symbol == rr.upgrade_symbol:
			text += "、RUSH 中は昇格"
		elif rr.stock_by_symbol.has(symbol):
			text += "。RUSH 中はストック +%d" % int(rr.stock_by_symbol[symbol])
		return text
	return "そろうと効果 %d" % power


## 基本効果に掛かっている、いまの倍率（%）。Battle.resolve_player と同じ順に整数で掛ける。
## 目押し・ライン・同時成立の倍率は回転ごとに変わるので含めない。
static func effect_percent(game: SlotGame, symbol: StringName) -> int:
	if symbol == game.rules.blank_symbol:
		return -1
	if symbol == &"gem":
		return 100
	var p := 100 + int(game.battle_mods.role_power_bonus.get(symbol, 0))
	p = p * (100 + int(game.battle.charge_percent.get(symbol, 0))) / 100
	if symbol in ATTACK_SYMBOLS:
		var snap := game.rush.hud_snapshot()
		var attack := (int(snap.attack_percent) if snap.active else 100) + game.battle_mods.attack_bonus_percent
		if not game.rules.is_bonus(symbol):
			attack = attack * game.lot_mods.normal_power_percent / 100
		p = p * game.battle.damage_percent() / 100 * attack / 100
	return p


## ランで持っているレリックと、付けている装備・シリーズ効果の一覧。
static func sources_of(run: RunState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if run == null:
		return out
	for id in run.relic_ids:
		var e := run.relic_catalog.get_entry(id)
		if not e.is_empty():
			out.append({"label": e.label, "description": e.description, "effects": [e.res]})
	var lo := run.loadout
	for slot in lo.rules.slots:
		var eq := lo.equipped(slot)
		if eq != null:
			out.append({"label": eq.display_name, "description": eq.description, "effects": eq.effects_at(int(lo.upgrades.get(slot, 0)))})
	var set_counts := lo.set_counts()
	for sid: StringName in set_counts:
		var sd: EquipmentSetData = lo.catalog.sets.get(sid)
		if sd == null:
			continue
		for i in sd.bonus_counts.size():
			if mini(int(set_counts[sid]), lo.pieces_open()) >= sd.bonus_counts[i] and i < sd.bonus_effects.size():
				out.append({"label": "%s（%d 部位）" % [sd.display_name, sd.bonus_counts[i]],
					"description": sd.bonus_texts[i] if i < sd.bonus_texts.size() else "", "effects": [sd.bonus_effects[i]]})
	return out


static func _exists(strips: Array[ReelStrip], symbol: StringName) -> bool:
	return strips.any(func(s: ReelStrip) -> bool: return s.symbols.has(symbol))


static func _related(game: SlotGame, symbol: StringName, sources: Array[Dictionary]) -> PackedStringArray:
	var out := PackedStringArray()
	for src in sources:
		if (src.effects as Array).any(func(e: Resource) -> bool: return _affects(game, e, symbol)):
			out.append("%s：%s" % [src.label, src.description])
	# リール改造: この絵柄の役を持つコマの、特殊絵柄・エンチャント・強化
	var specials := {}
	var enchants := {}
	var upgraded := 0
	for r in game.build.reel_count():
		for i in game.build.length(r):
			var c := game.build.cell_at(r, i)
			if game.catalog.role_of(c.symbol_id) != symbol:
				continue
			if c.symbol_id != symbol:
				specials[c.symbol_id] = int(specials.get(c.symbol_id, 0)) + 1
			if c.enchantment_id != &"":
				enchants[c.enchantment_id] = int(enchants.get(c.enchantment_id, 0)) + 1
			if c.upgrade_level > 0:
				upgraded += 1
	for id: StringName in specials:
		out.append("%s %d 枚" % [game.catalog.get_symbol(id).display_name, specials[id]])
	for id: StringName in enchants:
		var en: EnchantData = game.catalog.enchants.get(id)
		out.append("%s %d 枚" % [en.display_name if en != null else String(id), enchants[id]])
	if upgraded > 0:
		out.append("強化したコマ %d 枚" % upgraded)
	return out


## その効果が、この絵柄の役に関わるか。
static func _affects(game: SlotGame, e: Resource, symbol: StringName) -> bool:
	var bonus := game.rules.is_bonus(symbol)
	if e is BattleRelicData:
		var b := e as BattleRelicData
		return (b.role_power_bonus.has(symbol) or b.extra_wild_symbols.has(symbol)
				or (symbol == &"gem" and b.gem_bonus_add != 0) or (symbol == &"skull" and b.skull_self_damage_add != 0)
				or (b.attack_bonus_percent != 0 and symbol in ATTACK_SYMBOLS))
	if e is LotteryRelicData:
		var l := e as LotteryRelicData
		if bonus:
			return (l.bonus_percent != 100 and (l.role == &"all" or l.role == symbol)) or (l.pity_spins > 0 and l.pity_role == symbol) or l.after_bonus_spins > 0
		return l.normal_power_percent != 100 and symbol in ATTACK_SYMBOLS
	if e is TimeRelicData:
		return bonus and (e as TimeRelicData).reach_slow_symbol == symbol
	return false

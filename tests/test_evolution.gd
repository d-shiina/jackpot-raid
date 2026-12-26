extends SceneTree
## 図柄の進化・3 スピンの組み合わせの締めの一撃と案内・真覚醒の戦い方の自動テスト（描画なし）。
## 仕様: docs/REEL_BUILD.md 9 章、docs/BATTLE_PHASE.md 4 章、docs/EQUIPMENT_SYSTEM.md 15 章
## 使い方: godot --headless --path . -s tests/test_evolution.gd

var _fail := 0
var _count := 0


func _initialize() -> void:
	_test_tree()
	_test_evolve_op()
	_test_offers()
	_test_effects()
	_test_finishers()
	_test_guide()
	_test_awaken()
	_test_awaken_pack()
	_test_preview_matches()
	print("%d checks, %d failed" % [_count, _fail])
	quit(1 if _fail > 0 else 0)


func _check(cond: bool, what: String) -> void:
	_count += 1
	if not cond:
		_fail += 1
		printerr("FAIL: ", what)


func _game(seed_value: int = 1) -> SlotGame:
	var m := SlotMachine.new(load("res://data/slot_config.tres"))
	var g := SlotGame.new(m, load("res://data/game_rules.tres"), RngService.new(seed_value), load("res://data/rush_rules.tres"),
		load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	g.battle.enemy_max_hp = 100000
	g.battle.enemy_hp = 100000
	g.battle.units[0].break_max = 0
	return g


## 役 role が 1 ライン成立した行動。symbol を渡すと、その特殊絵柄のコマ 1 枚が乗っている。
func _action(g: SlotGame, role: StringName, symbol: StringName = &"") -> SpinAction:
	var a := SpinAction.new()
	a.line_multipliers = PackedInt32Array([1, 1, 1, 1, 1])
	a.bolt_count = 3
	a.grades = [2, 2, 2]
	if role == &"":
		return a
	a.wins = [{"line": 0, "symbol": role}] as Array[Dictionary]
	var eff := {}
	if symbol != &"":
		eff = SymbolEffects.cell_effect(ReelCell.make(1, symbol), g.catalog, 25)
		if eff.keys().any(func(k: StringName) -> bool: return SymbolEffects.TRIGGER_KEYS.has(k)):
			a.triggers = [{"cell": 1, "effect": eff, "symbol": role, "lines": [0]}]
	a.line_mods = [SymbolEffects.line_mods([eff])]
	return a


func _resolve(g: SlotGame, list: Array) -> Dictionary:
	for a: SpinAction in list:
		g.stock.add(a)
	return g.stock.resolve(g.battle)


func _sum(events: Array, fx: StringName) -> int:
	var n := 0
	for e: Dictionary in events:
		if e.type == &"damage_enemy" and e.get("fx", &"") == fx:
			n += int(e.amount)
	return n


func _test_tree() -> void:
	var cat := ReelCatalog.load_default()
	for id: StringName in cat.symbols:
		var s: SymbolData = cat.symbols[id]
		if s.evolves_from == &"":
			continue
		var from := cat.get_symbol(s.evolves_from)
		_check(from != null and from.role_symbol() == s.role_symbol(), "%s は元と同じ役のまま" % id)
		_check(s.evolve_path != "" and s.description != "", "%s に系譜と説明がある" % id)
		for k in s.effect:
			_check(SymbolEffects.LINE_KEYS.has(k) or SymbolEffects.TRIGGER_KEYS.has(k), "%s の部品 %s は知っているもの" % [id, k])
	_check(cat.evolutions_of(&"sword") == ([&"twin_blade", &"vampire_sword"] as Array[StringName]), "剣は 2 つに枝分かれ")
	_check(cat.evolutions_of(&"vampire_sword").size() == 2 and cat.evolutions_of(&"charged_bolt").size() == 2 and cat.evolutions_of(&"reflect_shield").size() == 2, "2 段目も枝分かれ")


func _test_evolve_op() -> void:
	var g := _game()
	g.outside_battle = true
	var ed := g.begin_reel_edit(&"debug")
	var at := -1
	for i in ed.draft.length(0):
		if ed.draft.cell_at(0, i).symbol_id == &"sword":
			at = i
			break
	var roles := ed.draft.role_strips()[0].symbols.duplicate()
	var c := ed.draft.cell_at(0, at)
	c.upgrade_level = 2
	c.golden = true
	_check(not ed.evolve(0, at, &"chase_blade").ok, "段を飛ばして進化できない")
	_check(not ed.evolve(0, at, &"sword").ok, "進化先でない絵柄は断る")
	var r := ed.evolve(0, at, &"twin_blade")
	_check(r.ok, "進化できる（%s）" % r.error)
	var n := 0
	for i in ed.draft.length(0):
		n += int(ed.draft.cell_at(0, i).symbol_id == &"twin_blade")
	_check(n == g.build_rules.evolve_cells, "%d コマが進化する（%d）" % [g.build_rules.evolve_cells, n])
	_check(ed.draft.cell_at(0, at).upgrade_level == 2 and ed.draft.cell_at(0, at).golden, "強化と黄金化を引き継ぐ")
	_check(ed.draft.role_strips()[0].symbols == roles, "役の並びは変わらない")
	_check(ed.evolve(0, at, &"chase_blade").ok, "続けて 2 段目へ")
	ed.undo_last()
	_check(ed.draft.cell_at(0, at).symbol_id == &"twin_blade", "1 つだけ取り消せる")
	_check(ed.commit().ok and g.build.cell_at(0, at).symbol_id == &"twin_blade", "確定できる")
	var back := ReelBuild.from_dict(g.build.to_dict(), g.catalog)
	_check(back.cell_at(0, at).symbol_id == &"twin_blade", "セーブで戻る")


func _test_offers() -> void:
	var found := 0
	var deep := 0
	for s in 40:
		var g := _game(s)
		var run := RunState.new()
		run.start(s, g)
		var state := run.rng.state
		var list := run._evolve_offers(100, "t")
		_check(run.rng.state == state, "進化の抽選はランの乱数を進めない")
		for o in list:
			found += 1
			var d := g.catalog.get_symbol(o.arg)
			_check(o.op == &"evolve" and run._rare_possible(&"evolve", o.arg), "施せる進化だけが出る（%s）" % o.arg)
			_check(not d.evolved_only, "初期リールからは 1 段目だけ")
		if list.size() == 2:
			_check(g.catalog.get_symbol(list[0].arg).evolves_from == g.catalog.get_symbol(list[1].arg).evolves_from, "2 つ並ぶのは同じ絵柄の枝分かれ")
		for i in g.build.length(0):
			if g.build.cell_at(0, i).symbol_id == &"sword":
				g.build.cell_at(0, i).symbol_id = &"vampire_sword"
		for o in run._evolve_offers(100, "u%d" % s):
			deep += int(g.catalog.get_symbol(o.arg).evolves_from == &"vampire_sword")
		_check(run._evolve_offers(0, "v").is_empty(), "確率 0 なら出ない")
		for i in 30:
			var o := run._reel_offer(&"add_special")
			_check(o.op != &"add" or not g.catalog.get_symbol(o.arg).evolved_only, "2 段目は「足す」に出ない")
	_check(found > 40 and deep > 30, "進化が出て、始めた系譜の続きが優先される（%d・%d）" % [found, deep])


func _test_effects() -> void:
	# 追撃: 先に剣が成立した回数だけ増える
	var g := _game()
	var base: int = _resolve(g, [_action(g, &"sword"), _action(g, &"sword")]).damage
	g = _game()
	var first: int = _resolve(g, [_action(g, &"sword", &"chase_blade")]).damage
	_check(first == 12, "追撃の剣だけなら 2 回攻撃（%d）" % first)
	g = _game()
	var plan := _resolve(g, [_action(g, &"sword"), _action(g, &"sword", &"chase_blade")])
	var chase := 0
	for e: Dictionary in plan.events:
		if e.get("source", &"") == &"chase":
			chase += int(e.amount)
	_check(chase > 0 and int(plan.damage) > base, "剣のあとなら追撃が出る（%d）" % chase)
	# 鮮血: HP が減っているほど強い
	var out := []
	for hp in [100, 50, 10]:
		g = _game()
		g.battle.player_hp = g.battle.player_max_hp * hp / 100
		out.append(_resolve(g, [_action(g, &"sword", &"crimson_blade")]).damage)
	_check(out[0] == 6 and out[1] == 12 and out[2] > 15, "鮮血の剣は瀕死ほど強い（%s）" % str(out))
	# 電力: 3 回で放電し、0 に戻る。ターンをまたいで残る
	g = _game()
	_resolve(g, [_action(g, &"bolt", &"storm_core")])
	_check(g.battle.volt == 2, "電力 2")
	g.battle.resolve_enemy()
	plan = _resolve(g, [_action(g, &"bolt", &"storm_core"), _action(g, &"bolt", &"storm_core")])
	_check(g.battle.volt == 0 and _sum(plan.events, &"discharge") >= g.rules.volt_cap * g.rules.volt_power, "満ちると放電（%d）" % _sum(plan.events, &"discharge"))
	# 感電
	g = _game()
	_resolve(g, [_action(g, &"bolt", &"shock_bolt")])
	_check(g.battle.units[0].statuses.has(&"vulnerable"), "感電の雷で脆弱")
	# 城塞
	g = _game()
	plan = _resolve(g, [_action(g, &"shield", &"bastion_shield")])
	_check(_sum(plan.events, &"bash") == 6 * 80 / 100 and g.battle.player_block == 6, "ブロックの 80%% で殴り、ブロックは減らない（%d）" % _sum(plan.events, &"bash"))
	# 守護: 持ち越し
	g = _game()
	g.battle.units[0].broken = 2   # 敵は動かない
	_resolve(g, [_action(g, &"shield", &"oath_shield")])
	g.battle.resolve_enemy()
	_check(g.battle.player_block == 3 and g.battle.keep_block_percent == 0, "残ったブロックの半分を持ち越す（%d）" % g.battle.player_block)
	# 奔流: あふれた回復
	g = _game()
	plan = _resolve(g, [_action(g, &"heart", &"overflow_heart")])
	_check(_sum(plan.events, &"overflow") == 5 * 2, "あふれた回復 5 × 2（%d）" % _sum(plan.events, &"overflow"))
	# 虹彩: ほかの敵へも
	for sym: StringName in [&"", &"prism_gem"]:
		g = _game()
		var e2 := EnemyUnit.new(g.battle.units[0].data, 1)
		e2.max_hp = 1000
		e2.hp = 1000
		g.battle.units.append(e2)
		_resolve(g, [_action(g, &"gem", sym), _action(g, &"sword")])
		_check((e2.hp < 1000) == (sym != &""), "虹彩の宝石があるときだけ、ほかの敵にも届く（%s）" % sym)
	# 発動は 1 回転にコマごと 1 回
	g = _game()
	var a := _action(g, &"bolt", &"storm_core")
	a.wins.append({"line": 1, "symbol": &"bolt"})
	a.line_mods.append(a.line_mods[0])
	a.triggers[0].lines = [0, 1]
	_resolve(g, [a])
	_check(g.battle.volt == 2, "2 ラインに乗っても電力は 1 回ぶん")


func _finish(roles: Array, prepare: Callable = Callable()) -> Dictionary:
	var g := _game()
	if prepare.is_valid():
		prepare.call(g)
	var plan := _resolve(g, roles.map(func(r: StringName) -> SpinAction: return _action(g, r)))
	plan["game"] = g
	return plan


func _test_finishers() -> void:
	for c: Array in [[&"bulwark", [&"shield", &"shield", &"sword"]], [&"feint", [&"sword", &"shield", &"sword"]], [&"judgement", [&"sword", &"sword", &"skull"]],
			[&"blood_rite", [&"sword", &"skull", &"heart"]], [&"elemental", [&"gem", &"bolt", &"sword"]], [&"aurora", [&"gem", &"gem", &"bolt"]], [&"rebound", [&"", &"", &"sword"]]]:
		var plan := _finish(c[1])
		var ids := (plan.combos as Array).map(func(x: Dictionary) -> StringName: return x.id)
		_check(ids.has(c[0]) and _sum(plan.events, c[0]) > 0, "%s が成立して一撃が出る（%s、%d）" % [c[0], ids, _sum(plan.events, c[0])])
		var rev: Array = c[1].duplicate()
		rev.reverse()
		if rev != c[1]:
			var other := (_finish(rev).combos as Array).map(func(x: Dictionary) -> StringName: return x.id)
			_check(not other.has(c[0]), "%s は順番が違うと成立しない" % c[0])
	var plan := _finish([&"bolt", &"bolt", &"bolt"], func(g: SlotGame) -> void: g.battle.volt = 3)
	_check((plan.game as SlotGame).battle.volt == 0 and _sum(plan.events, &"discharge") >= 8 * 7, "過充電は、たまった電力も使い切る")
	# 締めの一撃は 1 ターンに 1 つ、必殺技より前
	var g := _game()
	var ult := SpinAction.new()
	ult.ultimate = {"name": "試し", "role": "sword", "power": 5, "hits": 1}
	var p2 := _resolve(g, [_action(g, &"shield"), _action(g, &"shield"), _action(g, &"sword"), ult])
	var dmg := (p2.events as Array).filter(func(e: Dictionary) -> bool: return e.type == &"damage_enemy")
	_check(dmg.back().source == &"ultimate" and dmg.any(func(e: Dictionary) -> bool: return e.has("finisher")), "必殺技が最後")


func _test_guide() -> void:
	var g := _game()
	_check(g.stock.guide(3).is_empty(), "まだ何も成立していなければ案内しない")
	g.stock.add(_action(g, &"shield"))
	var one := g.stock.guide(2)
	var ids := one.map(func(x: Dictionary) -> StringName: return x.id)
	_check(ids.has(&"bulwark") and ids.has(&"twin"), "盾 1 回のあと: 城壁返しなどが候補（%s）" % str(ids))
	var firsts := {}
	for x in one:
		firsts[x.steps[0]] = true
	_check(firsts.size() >= 2, "次の狙いは 1 つに決まらない（%s）" % str(firsts.keys()))
	g.stock.add(_action(g, &"shield"))
	var two := g.stock.guide(1)
	var bul := two.filter(func(x: Dictionary) -> bool: return x.id == &"bulwark")
	_check(bul.size() == 1 and bul[0].steps == ([&"attack"] as Array[StringName]), "2 回目のあとは「攻撃」だけ残る")
	_check(two.all(func(x: Dictionary) -> bool: return x.steps.size() <= 1), "残りの回転で届かないものは出さない")
	_check(g.stock.guide(0).is_empty(), "回転が残っていなければ出さない")
	# 案内どおりにすると、本当に成立する（全候補を総当たり）
	var pick := {&"attack": &"sword", &"guard": &"shield", &"heal": &"heart", &"boost": &"gem", &"miss": &""}
	for r: StringName in [&"sword", &"bolt", &"skull", &"shield", &"heart", &"gem", &""]:
		g = _game()
		g.stock.add(_action(g, r))
		for x in g.stock.guide(2):
			var list: Array[SpinAction] = g.stock.actions.duplicate()
			for s: StringName in x.steps:
				list.append(_action(g, pick.get(s, s)))
			_check(g.stock.rules.active_combos(list).any(func(c: Dictionary) -> bool: return c.data.id == x.id), "案内 %s → %s のとおりで成立する" % [r, x.id])


func _awakened(set_id: String, hero: StringName = &"") -> SlotGame:
	var g := _game()
	var sd: EquipmentSetData = load("res://data/equipment/sets/%s.tres" % set_id)
	g.awaken_styles = {"main": sd.style, "sub": null}
	g.battle.awaken = AwakenStyleData.pack(sd.style, null, hero)
	g.battle.player_max_hp = 100
	g.battle.player_hp = 100
	return g


func _test_awaken() -> void:
	# 雷神: 相性のよい魔法使いなら、雷 3 回で神鳴。ブロックは 7 割
	var g := _awakened("thunder_legacy", &"mage")
	var plan := _resolve(g, [_action(g, &"bolt"), _action(g, &"bolt"), _action(g, &"bolt")])
	_check(_sum(plan.events, &"awaken_thunder_legacy") >= 36 and g.battle.awaken_gauge == 0 and g.battle.awaken_bursts == 1, "雷 3 回で神鳴（%d）" % _sum(plan.events, &"awaken_thunder_legacy"))
	g = _awakened("thunder_legacy")
	_resolve(g, [_action(g, &"shield")])
	_check(g.battle.player_block == 4, "代償: ブロック 7 割（%d）" % g.battle.player_block)
	# 血族: 払って、瀕死ほど強く
	g = _awakened("blood_pact")
	_resolve(g, [_action(g, &"sword")])
	_check(g.battle.player_hp == 97 and g.battle.awaken_gauge == 3, "攻撃で HP 3% を払い、ゲージになる")
	g.battle.player_hp = 1
	_resolve(g, [_action(g, &"sword")])
	_check(g.battle.player_hp >= 1 and not g.battle.fallen, "払いで倒れることはない")
	_check(g.battle.damage_percent() > 170, "失った HP で強くなる（%d%%）" % g.battle.damage_percent())
	# 暴食: 空腹のターンは弱く、ハズレを喰らって大捕食
	g = _awakened("maw_feast")
	var weak: int = _resolve(g, [_action(g, &"sword")]).damage
	_check(weak == 4, "空腹は攻撃 -20%%（%d）" % weak)
	var hp0 := g.battle.player_max_hp
	plan = _resolve(g, [_action(g, &""), _action(g, &""), _action(g, &"")])
	_check(_sum(plan.events, &"awaken_maw_feast") >= 85 and g.battle.player_max_hp == hp0 + 2, "ハズレ 3 回で大捕食（%d）" % _sum(plan.events, &"awaken_maw_feast"))
	# 天球: 違う役 4 つ
	g = _awakened("orrery_core")
	_resolve(g, [_action(g, &"sword"), _action(g, &"shield"), _action(g, &"bolt")])
	_check(g.battle.awaken_gauge == 3 and g.battle.awaken_bursts == 0, "3 つ灯る")
	g.battle.resolve_enemy()
	plan = _resolve(g, [_action(g, &"heart")])
	_check(g.battle.awaken_bursts == 1 and g.battle.bonus_spins == 1 and g.battle.awaken_lit.is_empty(), "4 つで惑星直列、次のターンの回転 +1")
	g = _awakened("orrery_core")
	var d2: int = _resolve(g, [_action(g, &"sword"), _action(g, &"sword")]).damage
	var g0 := _game()
	_check(d2 < int(_resolve(g0, [_action(g0, &"sword"), _action(g0, &"sword")]).damage), "同じ役の連続は弱い")
	# 海鮮丼: 具をのせて山盛り。次のターンの魔力が増える
	g = _awakened("kaisen_don")
	g.battle.player_hp = 20
	plan = _resolve(g, [_action(g, &"heart"), _action(g, &"shield"), _action(g, &"heart")])
	_check(g.battle.awaken_gauge == 6 and g.battle.awaken_bursts == 0, "ハートと盾は 2 つずつのる（%d）" % g.battle.awaken_gauge)
	g.battle.resolve_enemy()
	var eaten := g.battle.player_hp
	plan = _resolve(g, [_action(g, &"heart"), _action(g, &"shield"), _action(g, &"sword")])
	_check(g.battle.awaken_bursts == 1 and _sum(plan.events, &"awaken_kaisen_don") >= 40, "山盛りで全部のせ（%d）" % _sum(plan.events, &"awaken_kaisen_don"))
	_check(g.battle.player_hp >= eaten + 6 and g.battle.bonus_mana == 2, "回復と、次のターンの魔力 +2")
	var mana := g.gauge.mana
	g._begin_turn()
	_check(g.gauge.mana == mana + 2 and g.battle.bonus_mana == 0, "次のターンの始めに魔力が入る（%d → %d）" % [mana, g.gauge.mana])
	# 海鮮丼のセット効果: 盾は食べて回復、必殺技の魔力は増えない
	var kit := CharacterKit.load_id(&"sakai")
	g = _game()
	g.set_character(kit)
	var fx: Array[Resource] = []
	fx.assign((load("res://data/equipment/sets/kaisen_don.tres") as EquipmentSetData).bonus_effects)
	g.set_equipment_effects(fx)
	g.battle.player_hp = 20
	g.battle.player_block = 0
	_resolve(g, [_action(g, &"shield")])
	_check(g.battle.player_hp > 20 and g.battle.player_block == 0, "盾の役はブロックの代わりに回復（HP %d）" % g.battle.player_hp)
	var row := RoleTable.line(g, &"shield")
	_check(row.kind == &"heal" and int(row.value) > 0, "役の一覧でも盾は回復（%s）" % RoleTable.text(row))
	var first := int(g._ultimate_action().ultimate.power)
	_check(first == kit.ultimate.pack(0, 0).power * 75 / 100, "必殺技の威力は 7 割 5 分（%d）" % first)
	g.gauge.mana = g.gauge.rules.gauge_max
	_check(g.hero.cost(10, true) == kit.ultimate.cost, "はじめに要る魔力")
	g.hero.used = 2
	_check(g.hero.cost(10, g.battle_mods.ultimate_flat_cost) == kit.ultimate.cost and g.hero.cost(10) > kit.ultimate.cost, "何度撃っても、要る魔力は増えない")
	# RUSH の回転でも溜まり、その場で放つ
	g = _awakened("orrery_core")
	var got := 0
	for i in 4:
		var a := _action(g, &"")
		a.rush = true
		got += _sum(BattleResolver.resolve_now(g.battle, a), &"awaken_orrery_core")
	_check(got >= 28, "RUSH の回転だけでも満ちる（%d）" % got)


func _test_awaken_pack() -> void:
	var sets := {}
	for id in ["thunder_legacy", "blood_pact", "maw_feast", "orrery_core", "kaisen_don"]:
		var sd: EquipmentSetData = load("res://data/equipment/sets/%s.tres" % id)
		sets[id] = sd.style
		_check(sd.style != null and sd.style.id != &"" and not sd.style.passive.is_empty(), "%s に戦い方と代償がある" % id)
		var plain := AwakenStyleData.pack(sd.style, null, &"")
		_check(int(AwakenStyleData.pack(sd.style, null, sd.style.affinity).cap) < int(plain.cap), "%s は相性の良いキャラクターだと早く満ちる" % id)
	for a in sets:
		for b in sets:
			if a == b:
				continue
			var p := AwakenStyleData.pack(sets[a], sets[b], &"")
			var t := AwakenStyleData.pack(sets[a], null, &"")
			_check(int(p.cap) > int(t.cap) and p.burst != t.burst and p.sub == String(sets[b].id), "融合 %s×%s は主を弱めて副を足す" % [a, b])
	# 装備をそろえると本当に入る
	var g := _game()
	var run := RunState.new()
	run.start(3, g)
	for id: StringName in [&"thunder_eye_cabinet", &"thunder_lever", &"thunder_button", &"thunder_button", &"thunder_button"]:
		var i := run.loadout.add_item(id, &"run")
		for s in run.loadout.rules.slots:
			if run.loadout.equip(i, s).ok and run.loadout.slots[s] == i:
				if s in [&"cabinet", &"lever"] or run.loadout.set_counts().get(&"thunder_legacy", 0) == 5:
					break
	for i in run.loadout.items.size():
		pass
	var buttons := run.loadout.rules.slots.filter(func(s: StringName) -> bool: return String(s).contains("button"))
	for k in buttons.size():
		run.loadout.equip(run.loadout.items.size() - 1 - k, buttons[k])
	for s in run.loadout.rules.upgradable_slots:
		while run.loadout.can_upgrade(s):
			run.loadout.upgrade(s)
	run._apply_equipment()
	_check(run.loadout.awakening().type == &"true", "5 部位で真覚醒（%s）" % run.loadout.awakening().type)
	_check(g.battle.awaken.get("id", "") == "thunder_legacy", "戦闘に戦い方が入る")
	g.start_battle()
	_check(g.battle.awaken.get("id", "") == "thunder_legacy" and g.battle.awaken_gauge == 0, "次の戦闘でも入り、ゲージは 0 から")


## 予告（写し）と本番が、締めの一撃を含めて一致する。
func _test_preview_matches() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var roles := [&"sword", &"bolt", &"skull", &"shield", &"heart", &"gem", &""]
	var specials := {&"sword": [&"chase_blade", &"crimson_blade", &"cursed_sword"], &"bolt": [&"storm_core", &"shock_bolt", &"charged_bolt"], &"shield": [&"bastion_shield", &"oath_shield", &"reflect_shield"],
		&"heart": [&"overflow_heart"], &"gem": [&"prism_gem"]}
	var ids := ["thunder_legacy", "blood_pact", "maw_feast", "orrery_core", "kaisen_don"]
	for n in 300:
		var g := _awakened(ids[n % ids.size()])
		g.battle.player_hp = 30 + n % 60
		for turn in 3:
			for i in 3:
				var r: StringName = roles[rng.randi_range(0, 6)]
				var s: Array = specials.get(r, [&""])
				g.stock.add(_action(g, r, s[rng.randi_range(0, s.size() - 1)]))
			var before := BattleSync.sum(g.battle)
			var pv := g.stock.preview(g.battle, true)
			_check(BattleSync.sum(g.battle) == before, "予告は本物を変えない")
			var plan := g.stock.resolve(g.battle)
			_check(int(plan.damage) == int(pv.damage), "予告 %d = 本番 %d" % [pv.damage, plan.damage])
			g.battle.player_hp = maxi(g.battle.player_hp, 20)
			g.battle.resolve_enemy()
			if g.battle.outcome != Battle.Outcome.ONGOING:
				break

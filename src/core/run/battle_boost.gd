class_name BattleBoost
extends RefCounted
## ふつうの戦闘の報酬「強化」。1 つ選ぶとその場で効き、リールの配置画面は開かない。
## どのコマに付くかは AutoPlacer が決める（乱数なし）。種類の重みと量は RunRules、抽選は RunState.rng。

const KINDS: Array[StringName] = [&"upgrade", &"lean", &"tactic", &"enchant", &"forge", &"material", &"gold"]


## いま選べる強化を count 個（同じ種類・同じ絵柄は重ねない）。[{ op: &"boost", kind, arg, role, label, description }]
static func offers(run: RunState, count: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var weights := run.rules.boost_weights.duplicate()
	if not run.equipment_rules.manual_forge:   # 装備は勝手に育ち、素材は自動で手に入る。選ぶのはリールと戦い方だけ
		weights.erase(&"forge")
		weights.erase(&"material")
	var seen := {}
	for tries in 40:
		if out.size() >= count or weights.is_empty():
			break
		var kind: StringName = RunMap._weighted(weights, [], run.rng)
		var o := _offer(run, kind, seen)
		if o.is_empty():
			weights.erase(kind)
			continue
		seen["%s:%s" % [kind, o.role]] = true
		if kind != &"upgrade":   # 絵柄の強化だけは、絵柄を変えて 2 つ以上並んでよい
			weights.erase(kind)
		out.append(o)
	return out


static func _offer(run: RunState, kind: StringName, seen: Dictionary) -> Dictionary:
	var g := run.game
	var rules := run.rules
	match kind:
		&"upgrade":
			var pool := _roles(run, func(role: StringName) -> bool: return not seen.has("upgrade:%s" % role) and not AutoPlacer.upgrade_cells(g, g.build, role, 1).is_empty())
			if pool.is_empty():
				return {}
			var role: StringName = RunMap._weighted(pool, [], run.rng)
			var at := AutoPlacer.upgrade_cells(g, g.build, role, rules.boost_upgrade_cells)
			return _make(kind, &"", role, "%sを強化" % _name(g, role), "%sの%sを 1 コマずつ、効果 +%d%%" % [_where(at), _name(g, role), g.build_rules.upgrade_power_percent])
		&"lean":
			var ups := _roles(run, func(role: StringName) -> bool: return not run.leans.has(role) and AutoPlacer.upgrade_cells(g, g.build, role, rules.lean_cells).size() > rules.boost_upgrade_cells)
			if ups.is_empty():
				return {}
			var up: StringName = RunMap._weighted(ups, [], run.rng)
			# 代わりに弱くなるのは、まだ懸けていない別の役。攻めに懸ければ守りの役、守りに懸ければ攻めの役
			var attack := up in PlacementAdvisor.ATTACK_ROLES
			var downs := _roles(run, func(role: StringName) -> bool: return role != up and (role in PlacementAdvisor.ATTACK_ROLES) != attack and not run.leans.has(role) and run.lean_cut(role) + rules.lean_cut_percent <= rules.lean_cut_max)
			if downs.is_empty():
				return {}
			var down: StringName = RunMap._weighted(downs, [], run.rng)
			var at := AutoPlacer.upgrade_cells(g, g.build, up, rules.lean_cells)
			return _make(kind, down, up, "%sに懸ける" % _name(g, up), "%s %d コマを効果 +%d%%。代わりに、このランの間%sの効果 −%d%%" % [_name(g, up), at.size(), g.build_rules.upgrade_power_percent, _name(g, down), rules.lean_cut_percent])
		&"tactic":
			if g == null:
				return {}
			var plans := {}
			var have := _roles(run, func(_role: StringName) -> bool: return true)
			for c in g.stock.rules.combos:
				if c.is_finisher() and not run.tactics.has(c.id) and _reachable(c, have):
					plans[c.id] = 1
			if plans.is_empty():
				return {}
			var id: StringName = RunMap._weighted(plans, [], run.rng)
			var t := g.stock.rules.combo(id)
			return _make(kind, id, &"", "作戦「%s」" % t.label, "%s。このランの間、この一撃が %s" % [t.description, power_text(rules.tactic_percent)])
		&"enchant":
			var ens: Array = g.catalog.enchants.keys() if g != null else []
			if ens.is_empty():
				return {}
			ens.sort()
			var en: EnchantData = g.catalog.enchants[ens[run.rng.randi_range(0, ens.size() - 1)]]
			var pool := _roles(run, func(role: StringName) -> bool: return AutoPlacer.enchant_cell(g.build, role).x >= 0 and (role in PlacementAdvisor.ATTACK_ROLES or not en.effect.has(&"lifesteal_percent")))
			if pool.is_empty():
				return {}
			var role: StringName = RunMap._weighted(pool, [], run.rng)
			return _make(kind, en.id, role, "%sに%sを刻む" % [_name(g, role), en.display_name], "%sの%s 1 コマに刻む。%s" % [_where([AutoPlacer.enchant_cell(g.build, role)]), _name(g, role), en.description])
		&"forge":
			var slot := run._weakest_slot()
			if slot == &"":
				return {}
			var e := run.loadout.equipped(slot)
			return _make(kind, slot, &"", "装備を鍛える", "「%s」の部位強化 +%d（+%d → +%d）" % [e.display_name, rules.boost_forge_levels, run.loadout.upgrades[slot], int(run.loadout.upgrades[slot]) + rules.boost_forge_levels])
		&"material":
			if run.collection == null:
				return {}
			var id := run.equipment_rules.default_material
			return _make(kind, id, &"", "%s ×%d" % [run.equipment_rules.material_names.get(id, String(id)), rules.boost_material], "装備の制作に使う素材。冒険が終わっても残る")
		&"gold":
			return _make(kind, &"", &"", "%d ゴールド" % rules.boost_gold, "店での買い物に")
	return {}


## 進化も、選んだその場で効く形にする（RunState._evolve_offers の品を渡す）。
static func from_evolve(run: RunState, o: Dictionary) -> Dictionary:
	var at := AutoPlacer.evolve_cell(run.game.build, o.arg)
	var d := o.duplicate()
	d["op"] = &"boost"
	d["role"] = run.game.catalog.role_of(o.arg)
	d["description"] = "%s（%s）" % [String(o.description), _where([at])]
	return d


## 選んだ強化をその場で施す。{ ok, error, cells: [Vector2i] }
static func apply(run: RunState, o: Dictionary) -> Dictionary:
	var g := run.game
	var kind := StringName(o.kind)
	match kind:
		&"gold":
			run._gain_gold(run.rules.boost_gold)
			return {"ok": true, "cells": []}
		&"material":
			run._add_material(StringName(o.arg), run.rules.boost_material)
			return {"ok": true, "cells": []}
		&"forge":
			for i in run.rules.boost_forge_levels:
				if run.loadout.can_upgrade(StringName(o.arg)):
					run.loadout.upgrade(StringName(o.arg))
			return run._with_awakening({"ok": true, "cells": []}, run._apply_equipment())
		&"tactic":
			run.tactics[StringName(o.arg)] = run.rules.tactic_percent
			run._apply_equipment()
			return {"ok": true, "cells": []}
	if g == null:
		return {"ok": false, "error": "リールが無い"}
	var role := StringName(o.role)
	var cells: Array[Vector2i] = []
	match kind:
		&"upgrade": cells = AutoPlacer.upgrade_cells(g, g.build, role, run.rules.boost_upgrade_cells)
		&"lean": cells = AutoPlacer.upgrade_cells(g, g.build, role, run.rules.lean_cells)
		&"enchant": cells = [AutoPlacer.enchant_cell(g.build, role)]
		&"evolve": cells = [AutoPlacer.evolve_cell(g.build, StringName(o.arg))]
	g.outside_battle = true
	var ed := g.begin_reel_edit(&"battle_reward")
	if ed == null:
		return {"ok": false, "error": "いまは改造できない"}
	ed.ops_left = -1   # 1 つの報酬で複数のコマに付く
	ed.spread = false   # コマは AutoPlacer が 3 本ぶん選んである
	for c in cells:
		var r := ReelEditSession.apply_op(ed, &"upgrade" if kind == &"lean" else kind, StringName(o.arg), {"reel": c.x, "index": c.y})
		if not r.ok:
			ed.cancel()
			return r
	var done := g.commit_reel_edit(ed)
	if done.ok and kind == &"lean":
		run.leans[role] = StringName(o.arg)
		run._apply_equipment()
	return {"ok": true, "cells": cells} if done.ok else done


## +100% は「2 倍」と書く。
static func power_text(percent: int) -> String:
	return "%d 倍" % (1 + percent / 100) if percent % 100 == 0 else "+%d%%" % percent


## いまのリールで、その組み合わせを起こせるか（役の名前で指定された絵柄がすべてある）。
static func _reachable(c: TurnComboData, have: Dictionary) -> bool:
	var need: Array = c.sequence + c.requires.keys()
	return need.all(func(t: StringName) -> bool: return not SpinAction.ROLES.has(t) or int(have.get(t, 0)) >= 2)


static func _make(kind: StringName, arg: StringName, role: StringName, label: String, description: String) -> Dictionary:
	return {"op": &"boost", "kind": kind, "arg": arg, "role": role, "label": label, "description": description}


## いまのリールにある、効果を持つ通常の絵柄 { 役: 枚数 }（条件 ok を満たすものだけ）。
static func _roles(run: RunState, ok: Callable) -> Dictionary:
	var out := {}
	if run.game == null:
		return out
	for role in run.rules.add_symbols:
		if role == run.game.rules.wild_symbol or int(run.game.rules.role_power.get(role, 0)) <= 0 or not ok.call(role):
			continue
		var n := 0
		for r in run.game.build.reel_count():
			n += int(run.game.build.role_counts(r).get(role, 0))
		if n > 0:
			out[role] = n
	return out


static func _name(g: SlotGame, role: StringName) -> String:
	return g.catalog.get_symbol(role).display_name


## 「左・中・右リール 1 コマずつ」のような場所の文。
static func _where(cells: Array) -> String:
	var count := [0, 0, 0]
	for c: Vector2i in cells:
		if c.x >= 0:
			count[c.x] += 1
	var parts := PackedStringArray()
	for r in 3:
		if count[r] > 0:
			parts.append(["左", "中", "右"][r] + ("" if count[r] == 1 else "×%d" % count[r]))
	return "・".join(parts) + "リール"

class_name TurnActionBuffer
extends RefCounted
## 1 ターンのスピンの成立結果を貯め、ターンの終わりに戦闘行動へ組み立てる（docs/BATTLE_PHASE.md 3 章）。
## 反映は 1 回だけ。予告（preview）は Battle の写しで計算するので、何度呼んでも本物の状態は変わらない。

var rules: TurnRules
var actions: Array[SpinAction] = []


func _init(p_rules: TurnRules) -> void:
	rules = p_rules


func clear() -> void:
	actions.clear()


func add(action: SpinAction) -> void:
	action.number = actions.size() + 1
	actions.append(action)


func combos() -> Array[Dictionary]:
	return rules.active_combos(actions)


## RUSH へ入る前に、貯めた支援（宝石・盾・回復）を先に反映する。RUSH の攻撃に宝石の倍率が乗り、
## RUSH 中に敵を倒しても回復が無駄にならない。攻撃は貯めたまま残す。
func commit_support(battle: Battle) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var bonus := _bonus(combos())
	for a in actions:
		events.append_array(BattleResolver.resolve_support(battle, a, bonus))
	return events


## 貯めた行動をすべて戦闘へ反映し、空にする。
## { events, combos: [{ id, label, role }], actions, basic: 基本攻撃だけのターンか, damage, killed }
func resolve(battle: Battle) -> Dictionary:
	var plan := _resolve(battle, actions)
	actions = []
	return plan


## いま貯まっているぶんで行動したらどうなるか（状態は変えない）。
## { damage, block, heal, gem, self_damage, combos, incoming: 敵の行動で受ける見込み, kills }
func preview(battle: Battle, with_basic: bool = false) -> Dictionary:
	var copy := battle.clone()
	var list: Array[SpinAction] = []
	for a in actions:
		list.append(a.copy_for_preview())
	var plan := _resolve(copy, list, with_basic)
	var out := summarize(plan.events)
	out["combos"] = plan.combos
	out["kills"] = copy.outcome == Battle.Outcome.WIN
	out["incoming"] = copy.preview_incoming()
	return out


## 1 スピンだけの見込み（役の告知に出す数字）。先に貯まっている支援は乗せて計算する。
func preview_action(battle: Battle, action: SpinAction) -> Array[Dictionary]:
	var copy := battle.clone()
	for u in copy.units:
		if u.alive():
			u.hp = 1 << 40   # 敵の残り HP で数字が切れないように
			u.max_hp = 1 << 40
			u.block = 0
			u.break_max = 0
	for a in actions:
		if a != action:
			BattleResolver.resolve_support(copy, a.copy_for_preview())
	copy.outcome = Battle.Outcome.ONGOING
	return BattleResolver.resolve_now(copy, action)


static func summarize(events: Array) -> Dictionary:
	var out := {"damage": 0, "block": 0, "heal": 0, "gem": 0, "self_damage": 0}
	for e: Dictionary in events:
		match e.type:
			&"damage_enemy": out.damage += int(e.amount)
			&"block": out.block += int(e.amount)
			&"heal": out.heal += int(e.amount)
			&"gem": out.gem += int(e.amount)
			&"damage_player": out.self_damage += int(e.amount)
	return out


func _bonus(active: Array[Dictionary]) -> Dictionary:
	var out := {}
	for role in SpinAction.ROLES:
		var add := rules.role_bonus(active, role)
		if add != 0:
			out[role] = add
	return out


func _resolve(battle: Battle, list: Array[SpinAction], with_basic: bool = true) -> Dictionary:
	var active := rules.active_combos(list)
	var bonus := _bonus(active)
	var events: Array[Dictionary] = []
	for a in list:
		events.append_array(BattleResolver.resolve_support(battle, a, bonus))
	for c in active:
		var pct := (c.data as TurnComboData).reflect_percent
		if pct > 0 and battle.outcome == Battle.Outcome.ONGOING:
			battle.reflect_percent = maxi(battle.reflect_percent, pct)
			events.append({"type": &"reflect_ready", "percent": battle.reflect_percent, "spin": 0, "step": &"support"})
	var has_attack := false
	for a in list:
		for r in a.roles():
			has_attack = has_attack or not SpinAction.is_support(r)
	if not active.is_empty() and battle.outcome == Battle.Outcome.ONGOING:
		battle.add_break(battle.break_rules.combo_points * active.size(), events)
	for a in list:
		if battle.outcome == Battle.Outcome.ONGOING:
			events.append_array(BattleResolver.resolve_attack(battle, a, bonus))
		else:
			BattleResolver.add_surplus(battle, a, bonus)
			events.append_array(BattleResolver.salvage(battle, a))
	var basic := with_basic and not has_attack and rules.basic_attack_power > 0
	if basic:
		for e in battle.strike(rules.basic_attack_power, &"basic"):
			e["spin"] = 0
			e["step"] = &"attack"
			events.append(e)
	BattleResolver.tell_overkill(battle, events)
	var names: Array[Dictionary] = []
	for c in active:
		names.append({"id": c.data.id, "label": c.data.label, "role": c.role, "description": c.data.description})
	return {"events": events, "combos": names, "actions": list.duplicate(), "basic": basic,
		"damage": summarize(events).damage, "killed": battle.outcome == Battle.Outcome.WIN}

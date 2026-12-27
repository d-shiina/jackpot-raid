class_name TurnActionBuffer
extends RefCounted
## 1 ターンのスピンの成立結果を貯め、ターンの終わりに戦闘行動へ組み立てる（docs/BATTLE_PHASE.md 3 章）。
## 反映は 1 回だけ。予告（preview）は Battle の写しで計算するので、何度呼んでも本物の状態は変わらない。

var rules: TurnRules
var actions: Array[SpinAction] = []
## 予約した必殺技（null なら無し）。ターンの終わりに SlotGame が最後の行動として貯める。
var pending: SpinAction


func _init(p_rules: TurnRules) -> void:
	rules = p_rules


func clear() -> void:
	actions.clear()
	pending = null


func add(action: SpinAction) -> void:
	action.number = actions.size() + 1
	actions.append(action)


func combos() -> Array[Dictionary]:
	return rules.active_combos(actions.filter(func(a: SpinAction) -> bool: return not a.rush))


## 残り spins 回で完成させられる組み合わせの案内（TurnRules.guide）。
func guide(spins: int) -> Array[Dictionary]:
	return rules.guide(actions.filter(func(a: SpinAction) -> bool: return not a.rush), spins)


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
	if pending != null:
		list.append(pending.copy_for_preview())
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
	var out := {"damage": 0, "block": 0, "heal": 0, "gem": 0, "self_damage": 0, "bite": 0, "units": {}}
	for e: Dictionary in events:
		match e.type:
			&"damage_enemy":
				out.damage += int(e.amount)
				out.units[int(e.get("unit", 0))] = int(out.units.get(int(e.get("unit", 0)), 0)) + int(e.amount)
				if e.get("fx", &"") == &"blood_fang":
					out.bite += int(e.amount)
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
	var plan := begin_plan(battle, list)
	finish_plan(battle, plan, with_basic)
	BattleResolver.tell_overkill(battle, plan.events)
	return plan


func _settle(battle: Battle, plan: Dictionary) -> void:
	battle._action_add = 0
	BattleFinishers.settle_turn(battle, plan.active, plan.events, plan.actions)


## 天球: 違う役を 3 つ出したターンは、1 回転目の役がもう一度出る。
func _echo_first(battle: Battle, plan: Dictionary) -> void:
	if not battle.play.has("echo_first") or battle.outcome != Battle.Outcome.ONGOING:
		return
	var list: Array = (plan.actions as Array).filter(func(a: SpinAction) -> bool: return not a.rush and a.ultimate.is_empty() and not a.roles().is_empty())
	var seen := {}
	for a: SpinAction in list:
		for r in a.roles():
			seen[r] = true
	if list.size() < 3 or seen.size() < 3:
		return
	var c := (list[0] as SpinAction).copy_for_preview()
	c.grade_percent = c.grade_percent * int(battle.play.echo_first) / 100
	c.resonances = []
	c.triggers = []
	c.follows = []
	c.support_done = false
	c.guard_spin = false
	plan.events.append_array(BattleResolver.resolve_support(battle, c, {}))
	plan.events.append_array(BattleResolver.resolve_attack(battle, c, {}))


## 前半: 支援（宝石・盾・回復）と反撃の準備。協力では、全員の前半を済ませてから後半へ進む（PartyResolver）。
func begin_plan(battle: Battle, list: Array[SpinAction]) -> Dictionary:
	var active := rules.active_combos(list.filter(func(a: SpinAction) -> bool: return not a.rush))
	var bonus := _bonus(active)
	var events: Array[Dictionary] = []
	for a in list:
		events.append_array(BattleResolver.resolve_support(battle, a, bonus))
	for c in active:
		var pct := (c.data as TurnComboData).reflect_percent
		if pct > 0 and battle.outcome == Battle.Outcome.ONGOING:
			battle.reflect_percent = maxi(battle.reflect_percent, pct)
			events.append({"type": &"reflect_ready", "percent": battle.reflect_percent, "spin": 0, "step": &"support"})
	var names: Array[Dictionary] = []
	for c in active:
		names.append({"id": c.data.id, "label": c.data.label, "role": c.role, "description": c.data.description})
	return {"events": events, "active": active, "combos": names, "actions": list.duplicate(), "bonus": bonus, "basic": false, "damage": 0, "killed": false}


## 後半: 組み合わせのブレイク値、貯めた順の攻撃、攻撃役が無いときの基本攻撃。
func finish_plan(battle: Battle, plan: Dictionary, with_basic: bool = true) -> void:
	var events: Array[Dictionary] = plan.events
	var has_attack := false
	for a: SpinAction in plan.actions:
		has_attack = has_attack or not a.ultimate.is_empty()
		for r in a.roles():
			has_attack = has_attack or not SpinAction.is_support(r)
	if not (plan.combos as Array).is_empty() and battle.outcome == Battle.Outcome.ONGOING:
		battle.add_break(battle.break_rules.combo_points * (plan.combos as Array).size(), events)
	var settled := false
	for a: SpinAction in plan.actions:
		if not a.ultimate.is_empty() and not settled:
			settled = true   # 必殺技はいつも最後。締めの一撃はその前に出し切る
			_settle(battle, plan)
		if battle.outcome == Battle.Outcome.ONGOING:
			events.append_array(BattleResolver.resolve_attack(battle, a, plan.bonus))
		else:
			BattleResolver.add_surplus(battle, a, plan.bonus)
			events.append_array(BattleResolver.salvage(battle, a))
	if not settled:
		_settle(battle, plan)
	_echo_first(battle, plan)
	plan.basic = with_basic and not has_attack and rules.basic_attack_power > 0
	if plan.basic:
		for e in battle.strike(rules.basic_attack_power, &"basic"):
			e["spin"] = 0
			e["step"] = &"attack"
			events.append(e)
	plan.damage = summarize(events).damage
	plan.killed = battle.outcome == Battle.Outcome.WIN

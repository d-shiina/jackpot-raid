class_name TurnRules
extends Resource
## ターン終了時の解決（ストックした成立役 → 戦闘行動）の調整値。結果に効く値はここだけに置く。

## 攻撃役が 1 つも成立しなかったターンに出す基本攻撃の威力。0 なら出さない。
@export var basic_attack_power: int = 4
## 組み合わせ（上から順に調べる）。
@export var combos: Array[TurnComboData] = []
## 組み合わせによる増加の合計の上限（%）。攻撃・防御・回復それぞれに掛ける。
@export var combo_cap_percent: int = 40


## id の組み合わせ。無ければ null。
func combo(id: StringName) -> TurnComboData:
	for c in combos:
		if c.id == id:
			return c
	return null


## 成立している組み合わせ。戻り値 [{ "data": TurnComboData, "role": 同じ役の組み合わせのときの役 }]
func active_combos(actions: Array[SpinAction], play: Dictionary = {}) -> Array[Dictionary]:
	var count := {}
	for a in actions:
		for t: StringName in a.tags():
			count[t] = int(count.get(t, 0)) + 1
	var out: Array[Dictionary] = []
	var used := {}
	for c in combos:
		if c.group != &"" and used.has(c.group):
			continue
		var ok := true
		for t: StringName in c.requires:
			ok = ok and int(count.get(t, 0)) >= int(c.requires[t])
		for t in c.excludes:
			ok = ok and not count.has(t)
		if play.has("free_order"):
			ok = ok and _any_order(c, actions)
		ok = ok and (play.has("free_order") or _left_in(c, actions).is_empty())
		if not ok:
			continue
		if c.same_role > 0:
			for role in SpinAction.ROLES:
				if int(count.get(role, 0)) >= c.same_role:
					out.append({"data": c, "role": role})
					used[c.group] = true
					break
			continue
		out.append({"data": c, "role": &""})
		used[c.group] = true
	return out


## 順番を問わずに、1 スピンに 1 つずつ割り当てて満たせるか。
func _any_order(c: TurnComboData, actions: Array[SpinAction], step: int = 0, used: Array = []) -> bool:
	if step >= c.sequence.size():
		return true
	for i in actions.size():
		if not used.has(i) and TurnComboData.fits(actions[i].tags(), c.sequence[step]) and _any_order(c, actions, step + 1, used + [i]):
			return true
	return false


## 順番のある条件の、まだ満たしていない残り。
func _left_in(c: TurnComboData, actions: Array[SpinAction]) -> Array[StringName]:
	var i := 0
	for a in actions:
		if i < c.sequence.size() and TurnComboData.fits(a.tags(), c.sequence[i]):
			i += 1
	return c.sequence.slice(i)


## 残り spins 回で完成させられる組み合わせの案内（結果には関わらない）。近いものから。
## [{ id, label, description, steps: これから成立させるタグ（順番どおり）, role }]。まだ 1 歩も進んでいないものは出さない。
func guide(actions: Array[SpinAction], spins: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if actions.is_empty() or spins <= 0:
		return out
	var count := {}
	for a in actions:
		for t: StringName in a.tags():
			count[t] = int(count.get(t, 0)) + 1
	var used := {}
	for a in active_combos(actions):
		used[(a.data as TurnComboData).id] = true
		if (a.data as TurnComboData).group == &"finisher":
			used[&"finisher"] = true   # 締めの一撃は 1 ターンに 1 つ
	for c in combos:
		if used.has(c.id) or (c.group != &"" and used.has(c.group)) or c.excludes.any(func(t: StringName) -> bool: return count.has(t)):
			continue
		var rows := []   # [役, 残り]
		if c.same_role > 0:
			for role in SpinAction.ROLES:
				var have := int(count.get(role, 0))
				if have > 0 and have < c.same_role:
					var left: Array[StringName] = []
					left.resize(c.same_role - have)
					left.fill(role)
					rows.append([role, left])
		elif not c.sequence.is_empty():
			rows.append([&"", _left_in(c, actions)])
		else:
			var left: Array[StringName] = []
			for t: StringName in c.requires:
				for i in maxi(int(c.requires[t]) - int(count.get(t, 0)), 0):
					left.append(t)
			rows.append([&"", left])
		for r: Array in rows:
			var steps: Array[StringName] = r[1]
			var total := c.same_role if c.same_role > 0 else c.sequence.size() if not c.sequence.is_empty() else int(c.requires.values().reduce(func(s: int, v: int) -> int: return s + v, 0))
			if steps.is_empty() or steps.size() > spins or steps.size() >= total:
				continue
			out.append({"id": c.id, "label": c.label, "description": c.description, "steps": steps, "role": r[0], "finisher": c.is_finisher()})
	# 近いもの → 締めの一撃 → 表の順
	var order := out.duplicate()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return [a.steps.size(), int(not a.finisher), order.find(a)] < [b.steps.size(), int(not b.finisher), order.find(b)])
	return out


## 役ごとの増加（%）。
func role_bonus(active: Array[Dictionary], role: StringName) -> int:
	var add := 0
	for a in active:
		var c: TurnComboData = a.data
		if a.role != &"" and a.role != role:
			continue
		match SpinAction.category(role):
			&"attack", &"bonus":
				add += c.attack_add
			&"guard":
				add += c.guard_add
			&"heal":
				add += c.heal_add
	return mini(add, combo_cap_percent)

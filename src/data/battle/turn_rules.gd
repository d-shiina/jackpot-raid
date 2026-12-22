class_name TurnRules
extends Resource
## ターン終了時の解決（ストックした成立役 → 戦闘行動）の調整値。結果に効く値はここだけに置く。

## 攻撃役が 1 つも成立しなかったターンに出す基本攻撃の威力。0 なら出さない。
@export var basic_attack_power: int = 4
## 組み合わせ（上から順に調べる）。
@export var combos: Array[TurnComboData] = []
## 組み合わせによる増加の合計の上限（%）。攻撃・防御・回復それぞれに掛ける。
@export var combo_cap_percent: int = 40


## 成立している組み合わせ。戻り値 [{ "data": TurnComboData, "role": 同じ役の組み合わせのときの役 }]
func active_combos(actions: Array[SpinAction]) -> Array[Dictionary]:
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

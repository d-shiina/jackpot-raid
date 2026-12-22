class_name EnemyMutations
extends RefCounted
## 変異の効き目（docs/ENEMIES.md 9 章）。EnemyTraits と同じく Battle が決まった場面で呼ぶ。乱数もノードも使わない。

const TABLE: MutationTable = preload("res://data/mutations.tres")


static func param(id: StringName, key: StringName) -> int:
	return TABLE.get_entry(id).param(key)


## 敵の定義（複製）に変異を付ける。HP・大きさ・報酬に効くものはここで決まる。
static func apply(e: EnemyData, ids: Array[StringName]) -> void:
	e.mutations.assign(ids)
	for id in ids:
		e.display_name = TABLE.get_entry(id).prefix + e.display_name
		match id:
			&"giant":
				e.max_hp = e.max_hp * (100 + param(id, &"hp")) / 100
				e.scale *= (100 + param(id, &"size")) / 100.0
			&"golden":
				e.gold_min = e.gold_min * (100 + param(id, &"gold")) / 100
				e.gold_max = e.gold_max * (100 + param(id, &"gold")) / 100
				e.flee_turns = param(id, &"turns")


static func setup(u: EnemyUnit) -> void:
	u.flee_left = u.data.flee_turns
	if u.data.mutations.has(&"iron"):
		u.barrier = u.max_hp * param(&"iron", &"barrier") / 100


static func attack_add(u: EnemyUnit) -> int:
	var add := 0
	if u.data.mutations.has(&"frenzy") and u.hp * 100 <= u.max_hp * param(&"frenzy", &"hp"):
		add += param(&"frenzy", &"attack")
	if u.data.mutations.has(&"rampage"):
		add += param(&"rampage", &"attack")
	return add


## このターンに帯電の追加攻撃をするなら、その基本の値。しないなら 0。
static func shock_value(b: Battle, u: EnemyUnit) -> int:
	if not u.data.mutations.has(&"charged") or b.turn % param(&"charged", &"every") != 0:
		return 0
	for a in u.data.actions:
		if a.kind == &"attack" or a.kind == &"multi_attack":
			return maxi(a.value * maxi(a.hits, 1) * param(&"charged", &"power") / 100, 1)
	return 0


## 仲間が倒れた。
static func on_ally_down(b: Battle, dead: EnemyUnit, events: Array[Dictionary]) -> void:
	for u in b.units:
		if u != dead and u.alive() and u.data.mutations.has(&"resonance"):
			u.strength_percent += param(&"resonance", &"attack")
			events.append({"type": &"enemy_buff", "percent": u.strength_percent, "unit": u.index, "source": &"resonance"})


## 行動したあと（動けなかったターンには呼ばれない）。
static func after_act(b: Battle, u: EnemyUnit, a: EnemyActionData, events: Array[Dictionary]) -> void:
	var shock := shock_value(b, u)
	if shock > 0:
		events.append({"type": &"trait", "unit": u.index, "key": &"shock", "text": "帯びた雷が放たれた", "good": false})
		b.enemy_attack(u, shock, 1, events)
	if a.is_attack() and u.alive() and b.outcome == Battle.Outcome.ONGOING and u.data.mutations.has(&"rampage"):
		b.hurt_unit(u, maxi(u.max_hp * param(&"rampage", &"recoil") / 100, 1), &"rampage", events)


## ターンの終わり。崩れている間は、再生も逃げ足も止まる。
static func end_turn(b: Battle, u: EnemyUnit, events: Array[Dictionary]) -> void:
	if u.broken > 0:
		return
	if u.data.mutations.has(&"regen") and u.hp < u.max_hp:
		var n := mini(maxi(u.max_hp * param(&"regen", &"heal") / 100, 1), u.max_hp - u.hp)
		u.hp += n
		events.append({"type": &"enemy_heal", "unit": u.index, "amount": n, "from": u.index})
	if u.flee_left > 0:
		u.flee_left -= 1
		if u.flee_left == 0:
			u.fled = true
			u.down = true
			events.append({"type": &"enemy_flee", "unit": u.index})
			b.release_holds(u)

class_name EnemyAI
extends RefCounted
## 敵の次の行動を決める。ターンの始めに 1 回だけ呼ばれ、決めた行動は予告として画面に出る。
## 重み付きの選択も、戦闘ごとの種と経過ターンから決まる（同じ種なら必ず同じ。スロットの乱数は使わない）。


static func plan(battle: Battle, u: EnemyUnit) -> EnemyActionData:
	var special := EnemyTraits.plan(battle, u)
	if special != null:
		return special
	return _weighted(battle, u) if u.data.pattern == &"weighted" else u.action_at(u.intent_index)


static func _weighted(battle: Battle, u: EnemyUnit) -> EnemyActionData:
	var list := u.actions()
	var total := 0
	for i in list.size():
		total += _weight(u, i)
	if total <= 0:
		return u.action_at(u.intent_index)
	var roll := posmod(hash([battle.ai_seed, battle.turn, u.index]), total)
	for i in list.size():
		roll -= _weight(u, i)
		if roll < 0:
			u.memo[&"picked"] = i
			return list[i]
	return list[0]


static func _weight(u: EnemyUnit, i: int) -> int:
	var a := u.actions()[i]
	if int(u.cooldowns.get(i, 0)) > 0 or u.hp * 100 > u.max_hp * a.hp_below_percent:
		return 0
	return maxi(a.weight, 0)


## 行動し終えた（または阻止された）。並びを進め、休みを数える。
static func advance(u: EnemyUnit) -> void:
	u.intent_index += 1
	for i: int in u.cooldowns.keys():
		u.cooldowns[i] = int(u.cooldowns[i]) - 1
	if u.data.pattern == &"weighted" and u.memo.has(&"picked"):
		var i := u.note(&"picked")
		if i < u.actions().size() and u.actions()[i].cooldown > 0:
			u.cooldowns[i] = u.actions()[i].cooldown

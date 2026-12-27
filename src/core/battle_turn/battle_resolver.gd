class_name BattleResolver
extends RefCounted
## 確定した SpinAction を Battle へ反映する計算。乱数もノードも使わない。
## ターンの終わりは「支援（宝石・盾・回復）→ 攻撃（スピン順）」の 2 段。RUSH の回転は resolve_now でその場で反映する。
## 出来事には spin（何スピン目の行動か）と step（&"support" / &"attack"）を付ける。


## その場で 1 スピンぶんをすべて反映する（RUSH の回転）。
static func resolve_now(battle: Battle, action: SpinAction) -> Array[Dictionary]:
	var events := _run(battle, action, func(_s: StringName) -> bool: return true, {}, &"attack", true)
	BattleFinishers.settle_spin(battle, events, action)
	tell_overkill(battle, events)
	return events


## 支援の部分だけを反映する（二重に反映しない）。
static func resolve_support(battle: Battle, action: SpinAction, bonus: Dictionary = {}) -> Array[Dictionary]:
	if action.support_done:
		return []
	action.support_done = true
	return _run(battle, action, SpinAction.is_support, bonus, &"support", true)


## 攻撃の部分だけを反映する。
static func resolve_attack(battle: Battle, action: SpinAction, bonus: Dictionary = {}) -> Array[Dictionary]:
	return _run(battle, action, func(s: StringName) -> bool: return not SpinAction.is_support(s), bonus, &"attack", false)


## 敵が先に倒れて使わなかった行動から、ランに残る効果（最大 HP・ゴールド）だけを受け取る。成立させたものを失わせないため。
static func salvage(battle: Battle, action: SpinAction) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	for t: Dictionary in action.triggers:
		if action.support_done and SpinAction.is_support(t.symbol):
			continue
		var e: Dictionary = t.effect
		if e.has(&"max_hp_gain"):
			battle.player_max_hp += int(e[&"max_hp_gain"])
			battle.player_hp += int(e[&"max_hp_gain"])
			events.append({"type": &"max_hp_gain", "amount": int(e[&"max_hp_gain"]), "cell": t.cell, "spin": action.number, "step": &"support"})
		if e.has(&"gold_percent"):
			events.append({"type": &"gold_bonus", "percent": int(e[&"gold_percent"]), "cell": t.cell, "spin": action.number, "step": &"support"})
		if e.has(&"golden"):
			battle._gain_gold(int(e[&"golden"]), events)
	return events


## 最後の敵を倒したあとに残っていた攻撃が、続けて当たっていたらのダメージを余りに足す（写しで計算し、ほかの状態は変えない）。
static func add_surplus(battle: Battle, action: SpinAction, bonus: Dictionary) -> void:
	if battle.outcome != Battle.Outcome.WIN or battle.last_down < 0:
		return
	var c := battle.clone()
	c.outcome = Battle.Outcome.ONGOING
	c.target = battle.last_down
	var u := c.units[battle.last_down]
	u.hp = 1 << 40
	u.down = false
	for e in resolve_attack(c, action.copy_for_preview(), bonus):
		if e.type == &"damage_enemy" and int(e.unit) == u.index:
			battle.units[u.index].overkill += int(e.amount)


## このとき倒れた敵の余りの格付けを、出来事に足す。
static func tell_overkill(battle: Battle, events: Array[Dictionary]) -> void:
	for e in events.duplicate():
		if e.type == &"enemy_down":
			var u := battle.units[int(e.unit)]
			var r := battle.overkill_rank(u)
			if r > 0:
				events.append({"type": &"overkill", "unit": u.index, "rank": r, "label": battle.overkill_rules.labels[r - 1], "amount": u.overkill,
					"percent": u.overkill * 100 / u.max_hp, "spin": e.get("spin", 0), "step": &"attack"})


## pick: この段で扱う役か。bonus: { 役: 組み合わせによる増加 % }。first: 防御回転のブロックを含めるか。
static func _run(battle: Battle, action: SpinAction, pick: Callable, bonus: Dictionary, step: StringName, first: bool) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if battle.outcome != Battle.Outcome.ONGOING or battle.fallen:
		return events
	if first and action.guard_spin:
		events.append(battle.add_block(action.guard_block, &"guard_spin"))
	var wins: Array[Dictionary] = []
	var mods := []
	for i in action.wins.size():
		var w: Dictionary = action.wins[i]
		if not pick.call(w.symbol):
			continue
		if not action.full_board.is_empty():
			continue   # FULL BOARD: ラインごとの効果の代わりに、専用の報酬を 1 回だけ出す
		wins.append(w)
		var m: Dictionary = (action.line_mods[i] as Dictionary).duplicate() if i < action.line_mods.size() else {}
		var add := int(bonus.get(w.symbol, 0))
		if add != 0:
			m["power_percent"] = int(m.get("power_percent", 100)) * (100 + add) / 100
		mods.append(m)
	if not action.ultimate.is_empty():
		if pick.call(&"sword"):
			events.append_array(battle.cast_ultimate(action.ultimate, action.attack_percent))
		for e in events:
			e["spin"] = action.number
			e["step"] = step
		return events
	battle.release_effect = action.release_effect
	if pick.call(&"sword"):
		events.append_array(battle.on_action(action, action.rush or pick.call(&"shield")))   # 支援も一緒に扱うのは RUSH の回転だけ
	events.append_array(battle.resolve_player(wins, action.grade_percent, action.line_bonus, action.line_multipliers,
		action.bolt_count, action.attack_percent, mods, false))
	if not action.snipe.is_empty() and pick.call(action.snipe.symbol):
		events.append_array(battle.snipe(action, int(bonus.get(action.snipe.symbol, 0))))
	if not action.stars.is_empty():
		for role: StringName in action.stars.roles:
			if pick.call(role):
				events.append_array(battle.star(action, role))
	# 縦役（共鳴）と FULL BOARD。横・斜めの役のあとに、リールの順で反映する
	if not action.full_board.is_empty():
		events.append_array(battle.strike_full_board(action.full_board, action.grade_percent, action.attack_percent, pick.call(&"shield"), pick.call(&"sword"), action.line_mods))
	for r: Dictionary in action.resonances:
		events.append_array(battle.resonate(r, action.bolt_count, action.attack_percent, pick.call(&"shield"), pick.call(&"sword")))
	# 特殊絵柄の発動。そのコマを含むラインの与ダメージを添える
	var by_line := {}
	var block_line := {}
	var over_line := {}
	for e in events:
		if e.type == &"block" and int(e.get("line", -1)) >= 0:
			block_line[e.line] = int(block_line.get(e.line, 0)) + int(e.amount)
		if e.type == &"heal" and e.has("over"):
			over_line[e.line] = int(over_line.get(e.line, 0)) + int(e.over)
		if e.type == &"damage_enemy" and int(e.line) >= 0:
			by_line[e.line] = int(by_line.get(e.line, 0)) + int(e.amount)
	var trig := []
	for t: Dictionary in action.triggers:
		if not pick.call(t.symbol):
			continue
		var d := t.duplicate()
		var dmg := 0
		var guard := 0
		var over := 0
		for wi: int in t.lines:
			var line: int = action.wins[wi].line
			dmg += int(by_line.get(line, 0))
			guard += int(block_line.get(line, 0))
			over += int(over_line.get(line, 0))
		d["line_damage"] = dmg
		d["line_block"] = guard
		d["line_over"] = over
		trig.append(d)
	events.append_array(battle.apply_triggers(trig))
	# シナジーの追撃と、回復 → ブロック
	var healed := 0
	for e in events:
		if e.type == &"heal":
			healed += int(e.amount)
	for f: Dictionary in action.follows:
		if not pick.call(f.role):
			continue
		var base := 0
		for e in events:
			if e.type == &"damage_enemy" and e.symbol == f.role and (int(e.line) >= 0 or e.get("source", &"") == &"full_board"):
				base += int(e.amount) + int(e.blocked)
		for e in battle.strike(base * int(f.power_percent) / 100, f.symbol):
			if e.type == &"damage_enemy":
				e["synergy"] = f.id
			events.append(e)
	var gain := healed * action.heal_to_block_percent / 100
	if gain > 0 and battle.outcome == Battle.Outcome.ONGOING:
		var ev := battle.add_block(gain, &"synergy")
		ev["synergy"] = action.heal_to_block_id
		events.append(ev)
	if pick.call(&"sword"):
		for s: Dictionary in action.slow_hits:
			for e in battle.strike(int(s.damage), &"causal"):
				e["reel"] = s.reel
				events.append(e)
			if int(s.mana) > 0:
				events.append({"type": &"mana_gain", "amount": int(s.mana), "reel": s.reel, "source": &"chrono_set"})
		for s: Dictionary in action.skills:
			if not s.big:   # 大きい技は、ターンの最後（BattleFinishers.settle_turn）
				events.append_array(battle.cast_skill(s, Battle.plain_damage(events)))
	for e in events:
		e["spin"] = action.number
		e["step"] = step
	return events

extends SceneTree
## 敵の固有能力・ブレイク・状態異常・複数の敵のテスト（docs/ENEMIES.md）。
## 使い方: godot --headless --path . -s tests/test_enemies.gd

var _n := 0
var _failed := 0


func _check(ok: bool, what: String) -> void:
	_n += 1
	if not ok:
		_failed += 1
		print("FAIL: ", what)


func _initialize() -> void:
	_test_data()
	_test_statuses()
	_test_break()
	_test_multi()
	_test_stockpile_accel()
	_test_gaze()
	_test_shell_life()
	_test_overcharge()
	_test_thief()
	_test_mimic()
	_test_warden()
	_test_odds()
	_test_countdown()
	_test_gluttony()
	_test_cores()
	_test_preview_matches()
	_test_encounters()
	print("%d checks, %d failed" % [_n, _failed])
	quit(1 if _failed > 0 else 0)


func _def(id: StringName) -> EnemyData:
	return load("res://data/enemies/%s.tres" % id)


func _battle(ids: Array, seed_value: int = 1) -> Battle:
	var rest: Array[EnemyData] = []
	for id in ids.slice(1):
		rest.append(_def(id))
	var b := Battle.new(load("res://data/game_rules.tres"), 100, _def(ids[0]), 0, rest, seed_value)
	b.player_max_hp = 100000
	b.player_hp = 100000
	return b


## 1 スピンぶんの行動。grades: 0 = PERFECT 〜 3 = MISS。
func _action(roles: Array, grades: Array = [3, 3, 3]) -> SpinAction:
	var a := SpinAction.new()
	for r in roles:
		a.wins.append({"symbol": r, "line": 0, "count": 3})
	a.grades.assign(grades)
	return a


func _types(ev: Array[Dictionary]) -> Array:
	return ev.map(func(e: Dictionary) -> StringName: return e.type)


func _keys(ev: Array[Dictionary]) -> Array:
	return ev.map(func(e: Dictionary) -> StringName: return e.get("key", &""))


func _test_data() -> void:
	for id: StringName in [&"mosslim", &"gear_rat", &"float_eye", &"moss_crab", &"lamp_wisp", &"scrap_golem", &"clock_bird", &"mimic", &"fate_warden", &"odds_eater", &"time_executor", &"mol", &"ordia"]:
		var e := _def(id)
		_check(e != null and e.trait_id != &"" and e.trait_text != "" and e.counter_text != "" and e.break_max > 0, "%s の固有能力・対処法・ブレイクが書いてある" % id)
		for r in e.weak_roles:
			_check(SpinAction.ROLES.has(r), "%s の弱点は実在の役" % id)


func _test_statuses() -> void:
	for id in StatusSet.IDS:
		var d := StatusSet.def(id)
		_check(d.id == id and d.display_name != "" and d.description != "" and d.max_stacks > 0, "状態異常 %s の定義" % id)
	var s := StatusSet.new()
	s.add(&"poison", 3, 9)
	_check(s.tick()[0].amount == 3 and s.stacks(&"poison") == 2, "毒は毎ターン 1 弱まる")
	s.add(&"burn", 99, 2)
	_check(s.stacks(&"burn") == StatusSet.def(&"burn").max_stacks, "重ねる上限")
	s.tick()
	s.tick()
	_check(not s.has(&"burn"), "ターン数が過ぎると消える")
	_check(s.add(&"bleed", 3, 2, 100) == 0 and not s.has(&"bleed"), "耐性 100% には効かない")
	var c := s.copy()
	c.add(&"regen", 4, 2)
	_check(not s.has(&"regen"), "写しは元を変えない")
	var b := _battle([&"moss_crab"])
	var ev: Array[Dictionary] = []
	b.add_enemy_status(b.units[0], &"stun", 1, 1, ev)
	var hp := b.player_hp
	b.resolve_enemy()
	_check(b.player_hp == hp, "スタンで 1 回休む")
	b.add_enemy_status(b.units[0], &"stun", 1, 1, ev)
	_check(not b.units[0].statuses.has(&"stun"), "スタンは続けて効かない")
	b.add_enemy_status(b.units[0], &"vulnerable", 1, 3, ev)
	var before := b.units[0].hp
	b.strike(20, &"sword")
	_check(before - b.units[0].hp == 25, "脆弱で受けるダメージ +25%")
	b.player_status.add(&"attack_down", 1, 2)
	_check(b.damage_percent() == 75, "攻撃力低下で与えるダメージ −25%")
	b.player_status.clear(&"attack_down")
	b.player_status.add(&"defense_down", 1, 2)
	b._gain_block(20)
	_check(b.player_block == 15, "防御力低下でブロック −25%")
	# 敵の攻撃で付く状態は、付いたターンの終わりには効かず、次のターンから効く
	var w := _battle([&"lamp_wisp"])
	var hit := w.resolve_enemy()
	_check(w.player_status.has(&"burn") and not hit.any(func(e: Dictionary) -> bool: return e.get("source", &"") == &"burn"), "燃焼は次のターンから")
	_check(w.resolve_enemy().any(func(e: Dictionary) -> bool: return e.get("source", &"") == &"burn" and e.amount == 2), "燃焼のダメージ")


func _test_break() -> void:
	var b := _battle([&"mosslim"])
	var u := b.units[0]
	var ev: Array[Dictionary] = []
	b.add_break(u.break_max - 1, ev)
	_check(u.broken == 0, "満ちるまでは崩れない")
	b.add_break(1, ev)
	_check(u.broken == 2 and _types(ev).has(&"enemy_break") and b.enemy_intent().kind == &"broken", "満ちると崩れ、予告が消える")
	var hp := u.hp
	b.strike(10, &"basic")
	_check(hp - u.hp == 14, "ブレイク中は被ダメージ 140%")
	var php := b.player_hp
	var act := b.resolve_enemy()
	_check(b.player_hp == php and act.any(func(e: Dictionary) -> bool: return e.get("kind", &"") == &"broken"), "予告した攻撃が取り消される")
	_check(u.broken == 1, "次の自分のターンも崩れたまま")
	b.resolve_enemy()
	_check(u.broken == 0 and b.player_hp < php, "立ち直って行動する")
	b.add_break(999, ev)
	_check(u.broken == 0 and u.break_value == 0, "立ち直った直後はたまらない")
	b.resolve_enemy()
	b.add_break(10, ev)
	_check(u.break_value == 10 and u.break_max > u.data.break_max, "休みが明けるとまたたまり、ゲージは長くなる")
	# 目押しでたまる
	var c := _battle([&"mosslim"])
	c.on_action(_action([], [0, 0, 1]), false)
	_check(c.units[0].break_value == 5, "PERFECT 2・GREAT 1 でたまる")
	var d := _battle([&"mosslim"])
	d.on_action(_action([], [0, 0, 1]), true)
	_check(d.units[0].break_value == 2, "RUSH の回転は半分")


func _test_multi() -> void:
	var b := _battle([&"gear_rat", &"gear_rat", &"lamp_wisp"])
	b.units[0].memo[&"speed"] = 3
	_check(b.enemy_intent(0).hits == 4 and b.enemy_intent(1).hits == 1, "同じ敵でも状態が混ざらない")
	_check(b.set_target(1) and b.enemy_hp == b.units[1].hp, "狙いを替える")
	b.strike(5, &"basic")
	_check(b.units[1].hp == b.units[1].max_hp - 5 and b.units[0].hp == b.units[0].max_hp, "狙った敵だけに当たる")
	var ev := b.strike(99999, &"basic")
	_check(b.target == 0 and _types(ev).has(&"retarget") and _types(ev).has(&"enemy_down"), "倒れたら次の敵へ狙いが移る")
	_check(b.outcome == Battle.Outcome.ONGOING and not b.set_target(1), "全員倒すまで終わらない。倒れた敵は狙えない")
	var h0 := b.units[0].hp
	var h2 := b.units[2].hp
	b.strike(10, &"bolt")
	_check(h0 - b.units[0].hp == 10 and h2 - b.units[2].hp == 5, "雷はほかの敵にも半分届く")
	b.strike(99999, &"seven")
	_check(b.outcome == Battle.Outcome.WIN, "赤 7 は全体に届き、全員倒すと勝ち")


func _test_stockpile_accel() -> void:
	var b := _battle([&"mosslim"])
	var small: int = b.enemy_intent().damage
	b.resolve_enemy()
	b.resolve_enemy()
	_check(int(b.enemy_intent().damage) >= small * 2, "モスリムの 3 回目は倍")
	var g := _battle([&"gear_rat"])
	for i in 6:
		_check(g.enemy_intent().hits == mini(i + 1, 5), "ギアラット %d ターン目の回数" % (i + 1))
		g.resolve_enemy()
	var ev: Array[Dictionary] = []
	g.add_break(999, ev)
	g.resolve_enemy()
	_check(g.enemy_intent().hits == 1, "ブレイクで回数が戻る")


func _test_gaze() -> void:
	var b := _battle([&"float_eye"])
	b.resolve_enemy()
	var it := b.enemy_intent()
	_check(it.kind == &"gaze" and it.note != "", "どのリールかを予告する")
	b.resolve_enemy()
	_check(b.reel_haste.percent == 15, "次のターンに 15%")
	var reel := int(b.reel_haste.reel)
	var bad := [3, 3, 3]
	b.on_action(_action([], bad), false)
	_check(not b.reel_haste.is_empty(), "外すと続く")
	bad[reel] = 1
	var hp := b.enemy_hp
	b.on_action(_action([], bad), false)
	_check(b.reel_haste.is_empty() and b.enemy_hp < hp, "GREAT で解け、敵が傷つく")
	# ゲーム側: 予告したリールだけ速くなり、1 ターンで戻る
	var g := _game(3)
	g.start_battle(_def(&"float_eye"))
	g.battle.reel_haste = {"reel": 1, "percent": 15, "unit": 0}
	g._prepare_next_spin()
	var v := g.machine.next_speed_percent
	_check(v[1] == v[0] * 115 / 100 and v[0] == v[2], "速くなるのは 1 本だけ %s" % str(v))
	g.battle.reel_haste = {}
	g._prepare_next_spin()
	_check(g.machine.next_speed_percent[1] == v[0], "解けると元の速さ")


func _game(seed_value: int) -> SlotGame:
	var m := SlotMachine.new(load("res://data/slot_config.tres"))
	var g := SlotGame.new(m, load("res://data/game_rules.tres"), RngService.new(seed_value), load("res://data/rush_rules.tres"),
		load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	return g


func _test_shell_life() -> void:
	var b := _battle([&"moss_crab"])
	b.resolve_enemy()
	b.resolve_enemy()
	var hp := b.enemy_hp
	b.strike(10, &"basic")
	_check(hp - b.enemy_hp == 15, "攻撃の直後は 150%")
	b.resolve_enemy()
	hp = b.enemy_hp
	b.strike(10, &"basic")
	_check(hp - b.enemy_hp == 2, "殻の間は 20%")
	var ev: Array[Dictionary] = []
	b.add_break(999, ev)
	hp = b.enemy_hp
	b.strike(10, &"basic")
	_check(hp - b.enemy_hp == 14, "ブレイクで殻がはがれる")
	var w := _battle([&"moss_crab", &"lamp_wisp"])
	_check(w.enemy_intent(1).kind == &"attack", "傷ついた仲間がいなければ攻撃")
	w.strike(30, &"basic")
	w.resolve_enemy()
	_check(w.enemy_intent(1).kind == &"heal_ally", "仲間が傷つくと回復を予告")
	hp = w.units[0].hp
	w.resolve_enemy()
	_check(w.units[0].hp > hp and w.enemy_intent(1).kind == &"attack", "回復して、そのあと休む")
	w.strike(99999, &"basic")
	w.strike(99999, &"basic")
	w = _battle([&"lamp_wisp"])
	for i in 6:
		w.resolve_enemy()
		_check(w.enemy_intent().kind == &"attack", "単独なら攻撃し続ける")


func _test_overcharge() -> void:
	var b := _battle([&"scrap_golem"])
	var normal: int = b.enemy_intent().damage
	b.resolve_enemy()
	_check(b.enemy_intent().kind == &"charge", "溜め 1")
	b.resolve_enemy()
	_check(b.enemy_intent().kind == &"charge", "溜め 2")
	b.resolve_enemy()
	_check(int(b.enemy_intent().damage) >= normal * 29 / 10, "3 倍の一撃")
	var c := _battle([&"scrap_golem"])
	c.resolve_enemy()
	c.strike(c.enemy_max_hp * 31 / 100, &"basic")
	_check(c.enemy_intent().kind == &"broken", "規定のダメージで中断")
	var hp := c.player_hp
	c.resolve_enemy()
	_check(c.player_hp == hp and c.enemy_intent().kind == &"attack" and int(c.enemy_intent().damage) == normal, "1 ターン動けず、始めから")


func _test_thief() -> void:
	var g := _game(5)
	g.start_battle(_def(&"clock_bird"))
	var b := g.battle
	b.player_hp = 90000
	b.resolve_enemy()
	_check(b.enemy_intent().kind == &"steal", "時間窃盗を予告")
	var c := b.clone()
	b.resolve_enemy()
	g._begin_turn()
	_check(g.spins_left == 2 and g.free_spins == 0, "次のターンは 2 回転")
	_check(b.enemy_intent().kind != &"steal", "続けては使わない")
	g.battle = c
	var ev: Array[Dictionary] = []
	c.add_break(999, ev)
	c.resolve_enemy()
	g._begin_turn()
	_check(g.spins_left == 3 and g.free_spins == 1, "予告中のブレイクで阻止し、追加スピン +1")


func _test_mimic() -> void:
	for x: Array in [[&"sword", &"攻撃"], [&"shield", &"防御"], [&"heart", &"回復"], [&"gem", &"強化"], [&"seven", &"大技"]]:
		var b := _battle([&"mimic"])
		b.strike(50, &"basic")
		b.on_action(_action([x[0]]), false)
		_check(b.enemy_intent().note == String(x[1]), "%s → %s を予告" % [x[0], x[1]])
		var hp := b.player_hp
		var ehp := b.enemy_hp
		b.resolve_enemy()
		match x[0]:
			&"shield": _check(b.enemy_block > 0 and b.player_hp == hp, "盾をまねる")
			&"heart": _check(b.enemy_hp > ehp and b.player_hp == hp, "回復をまねる")
			&"gem": _check(b.enemy_strength_percent == 10 and b.player_hp == hp, "強化をまねる")
			_: _check(b.player_hp < hp, "攻撃をまねる")


func _test_warden() -> void:
	var b := _battle([&"fate_warden"])
	var hp := b.enemy_hp
	b.strike(10, &"basic")
	_check(hp - b.enemy_hp == 6, "盾がある間は −40%")
	b.resolve_enemy()
	b.resolve_enemy()
	_check(b.enemy_intent().kind == &"counter", "反撃の構えを予告")
	b.resolve_enemy()
	b.enemy_block = 0
	hp = b.enemy_hp
	b.strike(20, &"basic")
	var dealt := hp - b.enemy_hp
	var php := b.player_hp
	var ev := b.resolve_enemy()
	_check(_keys(ev).has(&"counter_hit") and ev.filter(func(e: Dictionary) -> bool: return e.type == &"damage_player")[0].amount == dealt * 40 / 100 and b.player_hp < php, "受けた 40% を返す")
	b.enemy_block = 0
	ev = b.strike(100, &"bolt")
	_check(_types(ev).has(&"part_break") and b.units[0].phase == 1 and EnemyTraits.damage_percent(b, b.units[0]) == 100, "盾が壊れると行動が変わる")


func _test_odds() -> void:
	var b := _battle([&"odds_eater"])
	var u := b.units[0]
	var base := b._attack_damage(u, 100)
	b.on_action(_action([&"seven", &"gem"]), false)
	_check(u.note(&"energy") == 6 and b._attack_damage(u, 100) == base + 36, "強い役ほど多く喰らい、攻撃力が上がる")
	for i in 9:
		b.on_action(_action([&"sword"]), false)
	_check(u.note(&"energy") == 10, "上限 10")
	var hp := u.hp
	var ev: Array[Dictionary] = []
	b.add_break(999, ev)
	_check(u.note(&"energy") == 0 and hp - u.hp == u.max_hp * 20 / 100, "ブレイクで逆流し、自分が傷つく")
	var same := true
	var x := _battle([&"odds_eater"], 7)
	var y := _battle([&"odds_eater"], 7)
	var kinds := {}
	for i in 30:
		same = same and x.enemy_intent().label == y.enemy_intent().label
		kinds[x.enemy_intent().label] = true
		x.resolve_enemy()
		y.resolve_enemy()
	_check(same and kinds.size() >= 3, "重み付きの選択は同じ種なら同じ、行動は偏りきらない")


func _test_countdown() -> void:
	var b := _battle([&"time_executor"])
	for i in 3:
		_check(b.enemy_intent().kind == &"count", "刻む %d" % i)
		b.resolve_enemy()
	_check(b.enemy_intent().kind == &"attack", "0 で大技")
	b.on_action(_action([], [0, 0, 0]), false)
	b.on_action(_action([], [0, 0, 3]), false)
	_check(b.enemy_intent().kind == &"count", "PERFECT 5 回で 1 ターン延びる")
	b.on_action(_action([], [0, 0, 0]), false)
	b.on_action(_action([], [0, 0, 0]), false)
	b.on_action(_action([], [0, 0, 0]), false)
	_check(b.enemy_intent().kind == &"count", "延びるのは 1 回だけ")
	b.on_action(_action([], [0, 3, 3]), false)
	_check(b.bonus_spins == 1 and b.enemy_intent().kind == &"broken", "15 回で止まり、追加スピン")


func _test_gluttony() -> void:
	var b := _battle([&"mol"])
	var u := b.units[0]
	b.on_action(_action([&"sword"]), false)
	_check(u.note(&"satiety") == 6, "通常役 +6")
	b.on_action(_action([&"sword"]), true)
	_check(u.note(&"satiety") == 18, "RUSH 中は 2 倍")
	for i in 4:
		b.on_action(_action([&"seven"]), false)
	_check(u.note(&"satiety") == 100 and b.enemy_intent().kind != &"devour", "満ちても、予告済みの行動は変わらない")
	b.resolve_enemy()
	_check(b.enemy_intent().kind == &"devour", "次のターンに大技を予告")
	b.resolve_enemy()
	u.block = 0
	var hp := u.hp
	b.strike(10, &"basic")
	_check(hp - u.hp == 20 and b.enemy_intent().kind == &"rest", "消化中は 2 倍")
	b.resolve_enemy()
	_check(u.note(&"digest") == 0 and b.enemy_intent().kind != &"rest", "消化が終わる")
	# 第 2 段階: 図柄を奪う
	u.hp = u.max_hp / 2 + 1
	b.on_action(_action([&"shield"]), false)
	b.strike(10, &"basic")
	_check(u.phase == 1, "HP 50% 以下で第 2 段階")
	b.resolve_enemy()
	_check(b.sealed.get("role", &"") == &"shield", "最後に成立した図柄を奪う")
	var block := b.player_block
	b.resolve_player([{"symbol": &"shield", "count": 3, "line": 0}], 100, 1, PackedInt32Array([1]), 0)
	_check(b.player_block == block, "奪われた図柄は効果が出ない")
	var c := b.clone()
	c.on_action(_action([&"sword"]), false)
	_check(c.sealed.is_empty() and c.role_boost.role == &"shield", "弱点の役で取り返し、強くなる")
	b.resolve_enemy()
	b.resolve_enemy()
	_check(b.sealed.is_empty(), "放っておいても戻る")
	var d := _battle([&"mol"])
	d.units[0].phase = 1
	d.on_action(_action([&"seven"]), false)
	d.resolve_enemy()
	_check(d.sealed.is_empty(), "大当たりの図柄は奪わない")


func _test_cores() -> void:
	var b := _battle([&"ordia"])
	var u := b.units[0]
	_check(EnemyTraits.active_cores(b, u) == PackedInt32Array([0]) and b._attack_damage(u, 100) == 130, "1 ターン目は赤、攻撃 +30%")
	b.resolve_enemy()
	_check(EnemyTraits.active_cores(b, u) == PackedInt32Array([1]) and EnemyTraits.damage_percent(b, u) == 60, "2 ターン目は青、被ダメージ −40%")
	b.resolve_enemy()
	u.block = 0
	u.hp -= 300
	var hp := u.hp
	b.resolve_enemy()
	_check(u.hp > hp, "3 ターン目は緑、自己修復")
	for i in 3:
		u.part_hp[i] = 1
	for i in 3:
		u.block = 0
		b.strike(10, &"basic")
	_check(u.parts_left() == 0 and u.note(&"bare") > 0, "3 つ壊すと中央の核が露出")
	hp = u.hp
	b.strike(10, &"basic")
	_check(hp - u.hp == 20, "露出中は 2 倍")
	for i in 3:
		b.resolve_enemy()
	_check(u.parts_left() == 3, "やがて核が戻る")
	u.hp = u.max_hp / 4
	_check(EnemyTraits.active_cores(b, u).size() == 2, "HP が減ると 2 つ同時")


## 画面の予告（被ダメージの見込み）は、本番と必ず一致する。
func _test_preview_matches() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var table: EncounterTable = load("res://data/encounters.tres")
	var ok := true
	var turns := 0
	for e in table.entries:
		for s in 6:
			var b := _battle(e.enemy_ids, s)
			for t in 14:
				for k in 3:
					var a := _action([SpinAction.ROLES[rng.randi_range(0, 9)]] if rng.randf() < 0.6 else [], [rng.randi_range(0, 3), rng.randi_range(0, 3), rng.randi_range(0, 3)])
					b.on_action(a, false)
					if not a.wins.is_empty() and b.outcome == Battle.Outcome.ONGOING:
						b.strike(rng.randi_range(1, 40), a.wins[0].symbol)
				if b.outcome != Battle.Outcome.ONGOING:
					break
				b.player_block = rng.randi_range(0, 30)
				var saved := str(b.units.map(func(u: EnemyUnit) -> Array: return [u.hp, u.block, u.memo, u.intent_index, u.part_hp]))
				var pv := b.preview_incoming()
				ok = ok and saved == str(b.units.map(func(u: EnemyUnit) -> Array: return [u.hp, u.block, u.memo, u.intent_index, u.part_hp]))
				var hp := b.player_hp
				b.resolve_enemy()
				ok = ok and hp - b.player_hp == int(pv.damage)
				turns += 1
				if b.outcome != Battle.Outcome.ONGOING:
					break
	_check(ok and turns > 500, "予告と実際の被ダメージが一致（%d ターン）" % turns)


func _test_encounters() -> void:
	var table: EncounterTable = load("res://data/encounters.tres")
	for e in table.entries:
		_check(e.enemy_ids.size() >= 1 and e.enemy_ids.size() <= 3 and e.weight > 0 and _def(e.enemy_ids[0]).tier == e.tier, "編成 %s" % str(e.enemy_ids))
	_check(table.pool(1, &"normal", 0).all(func(e: EncounterData) -> bool: return e.enemy_ids.size() == 1 and e.enemy_ids[0] != &"float_eye"), "最初の戦闘に複数の敵や妨害は出ない")
	# 保存して続きから: 編成と強さが戻る
	var g := _game(9)
	var run := RunState.new()
	run.start(4, g)
	run.battles_this_act = 3
	run.act = 2
	var tries := 0
	while run.enemies.size() < 2 and tries < 100:
		tries += 1
		run.enemy = run._pick_enemy(&"battle")
	run.screen = RunState.Screen.BATTLE
	run.current_id = 0
	var r2 := RunState.from_dict(JSON.parse_string(JSON.stringify(run.to_dict())), _game(9))
	_check(r2.enemies.size() == run.enemies.size() and r2.enemies[1].max_hp == run.enemies[1].max_hp and r2.enemies[0] == r2.enemy, "保存しても編成と強さが同じ")
	run.begin_battle(g)
	_check(g.battle.units.size() == run.enemies.size(), "戦闘に全員が出る")
	var base := _def(run.enemies[0].id)
	_check(g.set_target(1) and g.battle.target == 1 and run.enemies[0] != base, "レバーを引く前に狙いを替えられる。元の定義は書き換えない")

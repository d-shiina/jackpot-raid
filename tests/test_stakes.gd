extends SceneTree
## 賭け札・深度・懸ける札と作戦札・幕の主の候補と固有能力のテスト（D-089〜D-097）。
## godot --headless --path . -s tests/test_stakes.gd

var _failed := 0
var _count := 0


func _initialize() -> void:
	_test_wager()
	_test_depth()
	_test_collection_depth()
	_test_lean_tactic()
	_test_combo_strike()
	_test_boss_pick()
	_test_locks()
	_test_scales()
	_test_masks()
	print("stakes: %d checks, %d failed" % [_count, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, text: String) -> void:
	_count += 1
	if not ok:
		_failed += 1
		print("NG  ", text)


func _game(s: int) -> SlotGame:
	var m := SlotMachine.new(load("res://data/slot_config.tres"))
	var g := SlotGame.new(m, load("res://data/game_rules.tres"), RngService.new(s), load("res://data/rush_rules.tres"),
		load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	return g


func _run(s: int, depth: int = 0) -> RunState:
	var run := RunState.new()
	run.collection = Collection.new()
	run.depth = depth
	run.start(s, _game(s))
	return run


## ふつうの戦闘に入ったところ。
func _in_battle(run: RunState) -> void:
	run.screen = RunState.Screen.BATTLE
	run.enemy = run._pick_enemy(&"battle")
	while run.rare_encounter:
		run.enemy = run._pick_enemy(&"battle")


func _finish(run: RunState, turns: int, taken: int, win: bool = true) -> void:
	run.begin_battle(run.game)
	run.game.battle.outcome = Battle.Outcome.WIN if win else Battle.Outcome.LOSE
	run.game.battle.turn = turns
	run.game.battle_log["taken"] = taken
	run.finish_battle(run.game)


func _test_wager() -> void:
	var run := _run(7)
	_check(run.wagers_left == run.rules.wagers_per_act and run.wager_options().is_empty(), "マップでは張れない")
	_in_battle(run)
	_check(run.wager_options().size() == 2 and run.wager_open(), "ふつうの戦闘では 2 種から選べる")
	_check(not run.set_wager(&"unknown") and run.set_wager(&"swift") and run.set_wager(&""), "取り消せる")
	run.set_wager(&"swift")
	_finish(run, 2, 30)
	_check(run.last_battle.wager.won and run.rewards().size() == 1 + run.rules.wager_win_boosts, "2 ターンで倒すと強化を %d 回選べる" % (1 + run.rules.wager_win_boosts))
	for i in run.rewards().size():
		_check(run.rewards()[i].choices.size() == run.rules.boost_choices and run.take_reward(i, 0).ok, "強化 %d つ目を受け取れる" % (i + 1))
	_check(run.screen == RunState.Screen.MAP, "受け取り終わるとマップへ")
	_check(run.wagers_left == run.rules.wagers_per_act - 1, "1 枚減る")
	_check(run.wager == &"" or run.screen == RunState.Screen.REWARD, "報酬の画面")
	run = _run(8)
	_in_battle(run)
	run.set_wager(&"swift")
	_finish(run, 3, 0)
	_check(not run.last_battle.wager.won and run.rewards().filter(func(r: Dictionary) -> bool: return r.kind == &"boost").is_empty(), "3 ターンかかると強化なし")
	run = _run(9)
	_in_battle(run)
	run.set_wager(&"clean")
	run.begin_battle(run.game)
	_check(run.wager_view().state == &"alive", "まだ生きている")
	run.game.battle_log["taken"] = 1
	_check(run.wager_view().state == &"broken", "1 でも受けると破れる")
	run = _run(10)
	_in_battle(run)
	_finish(run, 5, 9)
	_check(not run.last_battle.has("wager") and run.rewards().size() == 1 and run.wagers_left == run.rules.wagers_per_act, "張らなければ、いままでどおり 1 回")
	run.wagers_left = 0
	_in_battle(run)
	_check(run.wager_options().is_empty() and not run.set_wager(&"swift"), "残りが無ければ張れない")
	run = _run(11)
	_in_battle(run)
	run.begin_battle(run.game)
	_check(run.set_wager(&"swift"), "戦闘が始まっても、最初の 1 回転までは張れる")
	run.game.battle_log["spins"] = 1
	_check(not run.wager_open() and not run.set_wager(&""), "回したあとは変えられない")
	run.screen = RunState.Screen.BATTLE
	run.enemy = run._pick_enemy(&"elite")
	_check(run.wager_options().is_empty(), "強敵には張れない")


func _test_depth() -> void:
	var a := _run(21)
	var b := _run(21, 10)
	var x := a._pick_enemy(&"boss")
	var y := b._pick_enemy(&"boss")
	_check(x.id == y.id and y.max_hp >= x.max_hp * 175 / 100, "深度 10 の主は HP が 1.8 倍（%d → %d）" % [x.max_hp, y.max_hp])
	_check(x.mutations.is_empty() and y.mutations.size() == 1, "深度 8 からは主も変異する")
	_check(b.max_hp < a.max_hp and b.game.player_max_hp() == b.max_hp, "深度 10 は最大 HP が下がる（%d → %d）" % [a.max_hp, b.max_hp])
	for d in [0, 1, 2, 4, 6, 8, 10]:
		_check(RunState.depth_laws_text(a.rules, d).size() == a.rules.depth_laws.values().filter(func(v: int) -> bool: return v <= d).size(), "深度 %d の決まりの数" % d)
	var over := _run(22, 99)
	_check(over.depth == over.rules.depth_max, "上限を超えない")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(b.to_dict()))
	var back := RunState.from_dict(saved, _game(21))
	_check(back.depth == 10 and back.boss_id == b.boss_id and back.wagers_left == b.wagers_left and back.max_hp == b.max_hp and back.game.player_max_hp() == b.max_hp, "セーブから戻る（最大 HP %d / %d）" % [back.max_hp, b.max_hp])


func _test_collection_depth() -> void:
	var c := Collection.new()
	_check(c.open_depth(10) == 0, "はじめは深度を選べない")
	_check(c.clear_depth(&"explorer", 0, 10) == 1 and c.open_depth(10) == 1, "踏破すると次が開く")
	_check(c.clear_depth(&"explorer", 0, 10) == 0, "同じ深度をもう一度踏破しても開かない")
	c.clear_depth(&"mage", 1, 10)
	_check(c.open_depth(10) == 2 and c.best_depth(&"mage") == 1 and c.best_depth(&"explorer") == 0, "段階はどちらの主人公でも共通、記録は別")
	var d := Collection.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	_check(d.open_depth(10) == 2 and d.best_depth(&"mage") == 1, "記録がセーブから戻る")


func _boost(run: RunState, kind: StringName) -> Dictionary:
	for i in 200:
		var o := BattleBoost._offer(run, kind, {})
		if not o.is_empty():
			return o
	return {}


func _test_lean_tactic() -> void:
	var run := _run(31)
	run.game.build_rules = run.game.build_rules.duplicate()
	run.game.build_rules.check_kick_on_commit = false
	var o := _boost(run, &"lean")
	_check(not o.is_empty() and o.role != o.arg, "懸ける札が出る: %s" % o.get("description", ""))
	var before := _levels(run, o.role)
	var power := run.game.role_power_total()
	var r := BattleBoost.apply(run, o)
	_check(r.ok and _levels(run, o.role) - before == r.cells.size() and r.cells.size() > run.rules.boost_upgrade_cells, "ふつうの強化より多くのコマが上がる（%d）" % r.cells.size())
	_check(int(run.game.role_power_total().get(o.arg, 0)) == int(power.get(o.arg, 0)) - run.rules.lean_cut_percent, "代わりの役が下がる")
	for i in 60:
		var x := BattleBoost._offer(run, &"lean", {})
		_check(x.is_empty() or (x.role != o.role and x.arg != o.role), "懸けた役は、もう出ないし下がらない")
	var t := _boost(run, &"tactic")
	_check(BattleBoost.apply(run, t).ok and int(run.game.battle_mods.combo_strike_bonus.get(t.arg, 0)) == run.rules.tactic_percent, "作戦札が効く: %s" % t.label)
	_check(run.relics().filter(func(x: Dictionary) -> bool: return x.kind == &"vow").size() == 2, "一覧に出る")
	var back := RunState.from_dict(JSON.parse_string(JSON.stringify(run.to_dict())), _game(31))
	_check(back.leans == run.leans and back.tactics == run.tactics and back.game.role_power_total() == run.game.role_power_total() and back.game.battle_mods.combo_strike_bonus == run.game.battle_mods.combo_strike_bonus, "セーブから戻っても効く")
	var p := NetProfile.of(run.game, 10)
	_check(p.combo_strike_bonus == run.tactics, "オンラインで配る中身に入る")
	run.start(32, _game(32))
	_check(run.leans.is_empty() and run.tactics.is_empty() and run.game.battle_mods.combo_strike_bonus.is_empty(), "新しいランでは消える")


func _levels(run: RunState, role: StringName) -> int:
	var n := 0
	for reel in run.game.build.reels:
		for c: ReelCell in reel:
			n += c.upgrade_level if run.game.catalog.role_of(c.symbol_id) == role else 0
	return n


func _test_combo_strike() -> void:
	var rules: TurnRules = load("res://data/turn_rules.tres")
	var got := []
	for add in [0, 100]:
		var b := _battle(&"ordia")
		b.units[0].part_hp.fill(0)
		b.player_block = 40
		b.combo_strike_bonus = {&"bulwark": add}
		var ev: Array[Dictionary] = []
		BattleFinishers.settle_turn(b, [{"data": rules.combo(&"bulwark"), "role": &""}] as Array[Dictionary], ev)
		got.append(ev.filter(func(e: Dictionary) -> bool: return e.type == &"damage_enemy").reduce(func(s: int, e: Dictionary) -> int: return s + int(e.amount), 0))
	_check(got[0] > 0 and got[1] == got[0] * 2, "作戦札で一撃が 2 倍（%s）" % str(got))


func _test_boss_pick() -> void:
	var seen := {}
	for s in 40:
		var run := _run(1000 + s)
		for a in [1, 2, 3]:
			run.act = a
			run.boss_id = run._pick_boss()
			seen["%d:%s" % [a, run.boss_id]] = true
			_check(run._pick_enemy(&"boss").id == run.boss_id, "予兆と同じ主が出る")
			var o := run.boss_omen()
			_check(str(o.omen) != "" and str(o.trait_name) != "" and str(o.counter_text) != "", "予兆の文がある: %s" % o.name)
		run.act = 1
		_check(run._pick_boss() == run._pick_boss(), "同じランでは変わらない")
	_check(seen.size() == 6, "幕ごとに 2 体（%s）" % str(seen.keys()))


func _battle(id: StringName) -> Battle:
	var b := Battle.new(load("res://data/game_rules.tres"), 100, load("res://data/enemies/%s.tres" % id))
	b.player_max_hp = 100000
	b.player_hp = 100000
	return b


func _action(roles: Array) -> SpinAction:
	var a := SpinAction.new()
	for r: StringName in roles:
		a.wins.append({"symbol": r, "line": 0})
	return a


func _test_locks() -> void:
	var b := _battle(&"vault_colossus")
	var u := b.units[0]
	_check(EnemyTraits.damage_percent(b, u) == 70, "施錠中は −30%")
	b.on_action(_action([&"sword"]), false)
	b.on_action(_action([&"sword"]), false)
	_check(EnemyTraits.keys_open(u) == 1, "同じ役では 1 つしか開かない")
	b.on_action(_action([&"shield"]), false)
	b.on_action(_action([&"bolt"]), false)
	_check(EnemyTraits.damage_percent(b, u) == 150, "3 種で開く")
	b.resolve_enemy()
	_check(EnemyTraits.damage_percent(b, u) == 150, "次のターンも開いている")
	b.resolve_enemy()
	_check(EnemyTraits.damage_percent(b, u) == 70 and EnemyTraits.keys_open(u) == 0, "2 ターンで閉じる")
	b.add_break(9999, [] as Array[Dictionary], u)
	_check(EnemyTraits.damage_percent(b, u) == 150, "ブレイクで一度に開く")
	b.head_count = 4
	_check(EnemyTraits.locks(b, u) == 5, "4 人では錠が 5 つ")


func _test_scales() -> void:
	var b := _battle(&"scale_inquisitor")
	var u := b.units[0]
	b.resolve_enemy()
	_check(EnemyTraits.damage_percent(b, u) == 100, "何もしないターンは釣り合いと数えない")
	b.on_action(_action([&"sword"]), false)
	b.on_action(_action([&"bolt"]), false)
	_check(EnemyTraits.attack_add(b, u) == 24, "攻めに 2 つ傾くと攻撃 +24%")
	b.on_action(_action([&"shield"]), false)
	b.on_action(_action([&"heart"]), false)
	b.resolve_enemy()
	_check(EnemyTraits.attack_add(b, u) == 0 and EnemyTraits.damage_percent(b, u) == 150, "釣り合わせると次のターンは無防備")
	for i in 9:
		b.on_action(_action([&"shield"]), false)
	_check(u.note(&"tilt") == -4, "傾きは 4 まで")
	b.resolve_enemy()
	_check(EnemyTraits.damage_percent(b, u) == 100, "無防備は 1 ターンだけ")


func _test_masks() -> void:
	var b := _battle(&"moth_masked_lord")
	var u := b.units[0]
	_check(EnemyTraits.damage_percent(b, u, &"sword") == 100, "はじめは素顔")
	b._attack_unit(u, 50, &"sword", 0, [] as Array[Dictionary])
	b._attack_unit(u, 20, &"skull", 0, [] as Array[Dictionary])
	b.resolve_enemy()
	_check(EnemyTraits.damage_percent(b, u, &"sword") == 50 and EnemyTraits.damage_percent(b, u, &"skull") == 100, "いちばん痛かった剣だけ −50%")
	b.resolve_enemy()
	_check(EnemyTraits.damage_percent(b, u, &"sword") == 50, "攻めなければ仮面はそのまま")
	u.block = 0
	b._attack_unit(u, 50, &"bolt", 0, [] as Array[Dictionary])
	b.resolve_enemy()
	_check(EnemyTraits.damage_percent(b, u, &"sword") == 100 and EnemyTraits.damage_percent(b, u, &"bolt") == 50, "次に痛かった役へ替わる")
	b.add_break(9999, [] as Array[Dictionary], u)
	_check(EnemyTraits.damage_percent(b, u, &"bolt") == 100, "ブレイクで外れる")

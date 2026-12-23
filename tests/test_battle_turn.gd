extends SceneTree
## 3 スピン → 3D 戦闘 → 敵の行動、の 1 ターンの決まりごとの自動テスト（描画なし。docs/BATTLE_PHASE.md）。
## 使い方: godot --headless --path . -s tests/test_battle_turn.gd

const P := SlotGame.Phase

var _fail := 0
var _count := 0


func _initialize() -> void:
	_test_three_spins_then_battle()
	_test_lever_only_when_ready()
	_test_double_finish()
	_test_presentation_does_not_change_result()
	_test_preview_matches()
	_test_combos()
	_test_support_before_attack()
	_test_no_attack_role()
	_test_dead_enemy_does_not_act()
	_test_intent_matches_action()
	_test_pass_turn()
	_test_rush_keeps_stock_and_spins()
	_test_rush_is_finite()
	_test_reward_once()
	print("%d checks, %d failed" % [_count, _fail])
	quit(1 if _fail > 0 else 0)


func _check(cond: bool, what: String) -> void:
	_count += 1
	if not cond:
		_fail += 1
		printerr("FAIL: ", what)


func _game(seed_value: int = 1) -> SlotGame:
	var m := SlotMachine.new(load("res://data/slot_config.tres"))
	var g := SlotGame.new(m, load("res://data/game_rules.tres"), RngService.new(seed_value), load("res://data/rush_rules.tres"),
		load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	return g


## 1 回転。レバーが通らなければ false。
func _spin(g: SlotGame, clock: Array, v: int = 0) -> bool:
	if not g.can_play() or not g.machine.lever_on(clock[0]):
		return false
	clock[0] += 800000 + (v * 37123) % 400000
	for reel in 3:
		g.machine.stop_reel(reel, clock[0])
		clock[0] += 150000 + (v * 7919 + reel * 1237) % 90000
	clock[0] += 600000
	g.machine.advance(clock[0])
	return true


## 役が 1 本そろった行動を作る。
func _action(role: StringName, number: int) -> SpinAction:
	var a := SpinAction.new()
	a.number = number
	if role != &"":
		a.wins = [{"line": 0, "symbol": role, "count": 3}]
		a.line_mods = [{}]
	a.line_multipliers = PackedInt32Array([100, 100, 100, 100, 100])
	return a


## 表示側の代わりに、いまの段階を 1 つだけ進める。
func _step(g: SlotGame) -> void:
	match g.phase:
		P.SPIN_RESULT: g.finish_player_presentation()
		P.SLOT_TO_BATTLE: g.begin_player_battle()
		P.PLAYER_BATTLE: g.finish_player_battle()
		P.ENEMY_PREPARING: g.begin_enemy_attack()
		P.ENEMY_ATTACK: g.begin_enemy_resolving()
		P.ENEMY_RESOLVING: g.begin_return_to_slot()
		P.BATTLE_TO_SLOT: g.finish_enemy_turn()


func _test_three_spins_then_battle() -> void:
	var g := _game(5)
	g.auto_advance = false
	g.battle.enemy_hp = 100000
	var plans := []
	var enemy := [0]
	g.player_battle_resolved.connect(func(p: Dictionary) -> void: plans.append(p))
	g.enemy_turn_resolved.connect(func(_e: Array) -> void: enemy[0] += 1)
	var t := [0]
	for i in 3:
		_check(g.phase == P.PLAYER_READY and g.spins_left == 3 - i, "%d 回転目の前は操作待ち" % (i + 1))
		_spin(g, t, i)
		_check(g.phase == P.SPIN_RESULT and g.stock.actions.size() == i + 1, "%d 回転目の結果がストックに残る" % (i + 1))
		_check(plans.is_empty() and enemy[0] == 0 and g.battle.enemy_hp == 100000, "%d 回転目では戦闘も敵の行動も起きない" % (i + 1))
		g.finish_player_presentation()
	_check(g.phase == P.SLOT_TO_BATTLE and plans.size() == 1, "3 回転目のあとに 1 回だけ戦闘へ移る")
	_check((plans[0].actions as Array).size() == 3, "戦闘は 3 回転ぶんの結果を使う")
	_check(100000 - g.battle.enemy_hp == int(plans[0].damage), "敵の HP は計画のダメージと同じだけ減る")
	var seen := []
	while g.phase != P.PLAYER_READY:
		seen.append(P.keys()[g.phase])
		_step(g)
	_check(seen == ["SLOT_TO_BATTLE", "PLAYER_BATTLE", "ENEMY_PREPARING", "ENEMY_ATTACK", "ENEMY_RESOLVING", "BATTLE_TO_SLOT"], "段階の順番（%s）" % str(seen))
	_check(enemy[0] == 1 and g.battle.turn == 2 and g.spins_left == 3 and g.stock.actions.is_empty(), "次のターンは 3 回転・空のストックから")


func _test_lever_only_when_ready() -> void:
	var g := _game(5)
	g.auto_advance = false
	g.battle.enemy_hp = 100000
	var t := [0]
	var refused := {}
	for i in 60:
		if g.phase == P.PLAYER_READY:
			if g.battle.turn > 1:
				break
			_spin(g, t, i)
			continue
		var n := g.battle.spin_count
		_check(not g.can_play() and not _spin(g, t, i) and g.battle.spin_count == n, "%s の間はレバーが通らない" % P.keys()[g.phase])
		_check(not SlotGame.allowed_inputs(g.phase).lever, "%s で許可する入力にレバーがない" % P.keys()[g.phase])
		refused[g.phase] = true
		_step(g)
	_check(refused.size() == 7, "操作待ち以外の 7 段階すべてで確かめた（%d）" % refused.size())


func _test_double_finish() -> void:
	var g := _game(9)
	g.auto_advance = false
	g.battle.enemy_hp = 100000
	g.battle.player_max_hp = 100000
	g.battle.player_hp = 100000
	var enemy := [0]
	g.enemy_turn_resolved.connect(func(_e: Array) -> void: enemy[0] += 1)
	var t := [0]
	for i in 3:
		_spin(g, t, i)
		g.finish_player_presentation()
		g.finish_player_presentation()
	var hp := g.battle.enemy_hp
	g.finish_player_presentation()
	g.finish_player_battle()
	g.finish_player_battle()
	g.begin_player_battle()
	_check(enemy[0] == 1 and g.battle.enemy_hp == hp, "見せ終わりを二重に知らせても、攻撃も敵の行動も 1 回だけ")
	g.finish_enemy_turn()
	g.finish_enemy_turn()
	_check(enemy[0] == 1 and g.battle.turn == 2 and g.phase == P.PLAYER_READY, "敵の行動の見せ終わりも 1 回だけ効く")


## 演出を全部見る／全部飛ばす（自動で進める）で、同じシードなら結果が同じ。
func _test_presentation_does_not_change_result() -> void:
	for s in [1, 2, 3, 4, 5, 6]:
		var logs := []
		for auto: bool in [true, false]:
			var g := _game(s)
			g.auto_advance = auto
			g.battle.enemy_hp = 100000
			g.battle.player_max_hp = 100000
			g.battle.player_hp = 100000
			var log := PackedStringArray()
			g.turn_resolved.connect(func(r: Dictionary) -> void: log.append(str(r.action if r.stocked else r.player_events)))
			g.player_battle_resolved.connect(func(p: Dictionary) -> void: log.append(str(p.events)))
			g.enemy_turn_resolved.connect(func(e: Array) -> void: log.append(str(e)))
			var t := [0]
			for i in 45:
				_spin(g, t, i)
				var guard := 0
				while g.phase != P.PLAYER_READY and guard < 20:
					_step(g)
					guard += 1
			log.append("%d/%d/%d" % [g.battle.enemy_hp, g.battle.player_hp, g.battle.turn])
			logs.append("\n".join(log))
		_check(logs[0] == logs[1] and (logs[0] as String).length() > 1000, "シード %d: 演出を見ても飛ばしても結果が同じ" % s)


func _test_preview_matches() -> void:
	var same := true
	var turns := 0
	var g := _game(21)
	g.auto_advance = false
	g.battle.enemy_hp = 100000
	g.battle.player_max_hp = 100000
	g.battle.player_hp = 100000
	var t := [0]
	var plan := [{}]
	g.player_battle_resolved.connect(func(p: Dictionary) -> void: plan[0] = p)
	for i in 90:
		if not _spin(g, t, i):
			break
		var before := g.battle.enemy_hp
		var pv := g.stock.preview(g.battle, true)
		if i < 3:
			_check(g.battle.enemy_hp == before, "見込みの計算は戦闘の状態を変えない")
		var last := g.spins_left == 0 and not g.rush.is_active()
		g.finish_player_presentation()
		if g.phase == P.SLOT_TO_BATTLE and last:
			turns += 1
			same = same and int(pv.damage) == int(plan[0].damage)
		for k in 20:
			if g.phase != P.PLAYER_READY:
				_step(g)
	_check(same and turns >= 15, "画面の見込みと実際のダメージが一致する（%d ターン）" % turns)


func _combo_ids(roles: Array) -> Array:
	var g := _game()
	for i in roles.size():
		g.stock.add(_action(roles[i], i + 1))
	return g.stock.combos().map(func(c: Dictionary) -> StringName: return c.data.id)


func _damage(roles: Array) -> int:
	var g := _game()
	g.battle.enemy_hp = 100000
	for i in roles.size():
		g.stock.add(_action(roles[i], i + 1))
	return int(g.stock.resolve(g.battle).damage)


func _test_combos() -> void:
	for c: Array in [
		[[&"sword", &"sword", &"sword"], [&"triple", &"barrage"]],
		[[&"sword", &"sword", &"heart"], [&"twin"]],
		[[&"bolt", &"gem", &""], [&"thunder_edge"]],
		[[&"shield", &"shield", &"sword"], [&"twin", &"counter", &"bulwark"]],
		[[&"shield", &"heart", &""], [&"sanctuary"]],
		[[&"sword", &"", &""], []],
		[[&"", &"", &""], []],
	]:
		var got := _combo_ids(c[0])
		var ok: bool = got.size() == (c[1] as Array).size()
		for id: StringName in c[1]:
			ok = ok and got.has(id)
		_check(ok, "組み合わせ %s → %s（実際 %s）" % [str(c[0]), str(c[1]), str(got)])
	var one := _damage([&"sword", &"", &""])
	_check(one > 0 and _damage([&"sword", &"sword", &""]) > one * 2, "同じ役 2 回は、1 回の 2 倍より強い")
	# カウンター態勢: 防いだぶんの半分を返す
	var g := _game()
	g.battle.enemy_hp = 100000
	for r: Array in [[&"shield", 1], [&"shield", 2], [&"sword", 3]]:
		g.stock.add(_action(r[0], r[1]))
	g.stock.resolve(g.battle)
	_check(g.battle.reflect_percent == 50, "カウンター態勢で反撃 50% が入る")


## 宝石と盾は攻撃より先。最後に引いた宝石も、そのターンの攻撃に乗る。
func _test_support_before_attack() -> void:
	_check(_damage([&"sword", &"gem", &""]) == _damage([&"gem", &"sword", &""]), "宝石は引いた順番によらず攻撃に乗る")
	var g := _game()
	g.battle.enemy_hp = 100000
	g.stock.add(_action(&"sword", 1))
	g.stock.add(_action(&"shield", 2))
	var steps := []
	for e: Dictionary in g.stock.resolve(g.battle).events:
		if e.has("step"):
			steps.append(e.step)
	_check(steps.find(&"attack") > steps.rfind(&"support"), "支援 → 攻撃の順に並ぶ（%s）" % str(steps))


func _test_no_attack_role() -> void:
	var g := _game()
	g.battle.enemy_hp = 100000
	for i in 3:
		g.stock.add(_action(&"", i + 1))
	var plan := g.stock.resolve(g.battle)
	_check(plan.basic and int(plan.damage) > 0, "攻撃役がないターンも基本攻撃はする（%d）" % plan.damage)


func _test_dead_enemy_does_not_act() -> void:
	var g := _game(5)
	g.auto_advance = false
	g.battle.enemy_hp = 1
	var enemy := [0]
	g.enemy_turn_resolved.connect(func(_e: Array) -> void: enemy[0] += 1)
	var t := [0]
	for i in 3:
		_spin(g, t, i)
		g.finish_player_presentation()
	var hp := g.battle.player_hp
	g.finish_player_battle()
	_check(g.phase == P.VICTORY and enemy[0] == 0 and g.battle.player_hp == hp, "倒した敵は行動しない")
	_check(not _spin(g, t), "勝ったあとはレバーが通らない")


func _test_intent_matches_action() -> void:
	var dir := DirAccess.open("res://data/enemies")
	var checked := 0
	for f in dir.get_files():
		if not f.ends_with(".tres"):
			continue
		var b := Battle.new(load("res://data/game_rules.tres"), 100, load("res://data/enemies/" + f))
		for i in 8:
			if b.outcome != Battle.Outcome.ONGOING:
				_check(b.units[0].fled, "%s が途中でいなくなるのは逃げたときだけ" % f)
				break
			b.player_hp = 100000
			b.enemy_hp = b.enemy_max_hp
			var intent := b.enemy_intent()
			var events := b.resolve_enemy()
			var act: Dictionary = {}
			for e: Dictionary in events:
				if e.type == &"enemy_action":
					act = e
			_check(not act.is_empty() and act.get("label", "") == intent.label, "%s の %d 手目: 予告 %s と行動 %s" % [f, i + 1, intent.label, act.get("label", "?")])
			checked += 1
	_check(checked >= 100, "全敵の行動を確かめた（%d 手）" % checked)


func _test_pass_turn() -> void:
	var g := _game(5)
	g.auto_advance = false
	g.battle.enemy_hp = 100000
	var t := [0]
	_spin(g, t)
	g.finish_player_presentation()
	_check(g.pass_turn() and g.phase == P.SLOT_TO_BATTLE, "途中でターンを終えると、貯めた役で戦う")
	_check(not g.pass_turn(), "続けて 2 回は終えられない")


func _test_rush_keeps_stock_and_spins() -> void:
	var g := _game(3)
	g.battle.enemy_hp = 1000000
	g.battle.player_max_hp = 100000
	g.battle.player_hp = 100000
	var t := [0]
	_spin(g, t)
	var left := g.spins_left
	var stocked := g.stock.actions.size()
	g.rush_phase.begin([0])
	g.rush.enter(0, &"debug")
	var enemy := [0]
	g.enemy_turn_resolved.connect(func(_e: Array) -> void: enemy[0] += 1)
	var spins := 0
	var kept := true
	while g.rush_spin_available() and spins < 500:
		var hp := g.battle.enemy_hp
		var res := [{}]
		var cb := func(r: Dictionary) -> void: res[0] = r
		g.turn_resolved.connect(cb)
		_spin(g, t, spins)
		g.turn_resolved.disconnect(cb)
		spins += 1
		var dealt := 0
		for e: Dictionary in res[0].player_events:
			if e.type == &"damage_enemy":
				dealt += int(e.amount)
		kept = kept and not res[0].stocked and hp - g.battle.enemy_hp == dealt and (enemy[0] > 0 or g.stock.actions.size() == stocked)
		if enemy[0] > 0:
			break
	_check(spins > 0 and kept, "RUSH の回転はその場で 1 回だけ反映し、貯めた役は残る（%d 回転）" % spins)
	_check(enemy[0] == 1 or g.spins_left == left, "RUSH の回転は通常の回転を減らさない（残り %d → %d）" % [left, g.spins_left])


## どのランクで入っても RUSH は必ず終わる（打ち切りの上限に届かない）。
func _test_rush_is_finite() -> void:
	var longest := 0
	var all_end := true
	for rank in 3:
		for s in 40:
			var g := _game(1000 + s)
			g.battle.enemy_hp = 1 << 40
			g.battle.player_max_hp = 1 << 40
			g.battle.player_hp = 1 << 40
			g.rush_phase.begin([0])
			g.rush.enter(rank, &"debug")
			var t := [0]
			var n := 0
			while g.rush.is_active() and n < 3000:
				if not _spin(g, t, n):
					break
				n += 1
			all_end = all_end and not g.rush.is_active()
			longest = maxi(longest, n)
	_check(all_end, "120 回の RUSH がすべて終わる（最長 %d 回転）" % longest)
	print("     RUSH の最長: %d 回転（120 回、上限 3000）" % longest)


func _test_reward_once() -> void:
	var g := _game(5)
	var run := RunState.new()
	run.start(77, g)
	run.choose_node(run.next_nodes()[0].id)
	run.begin_battle(g)
	g.battle.strike(999999, &"test")
	_check(run.finish_battle(g).ok, "勝つと報酬へ")
	var n := run.rewards().size()
	_check(not run.finish_battle(g).ok and run.rewards().size() == n and run.stats.battles == 1, "決着を二重に知らせても報酬は増えない")
	var first := run.take_reward(0, 0)
	var after := [run.gold, g.build.display_symbols(0), run.loadout.upgrades.duplicate()]
	var again := run.take_reward(0, 0)
	_check(first.ok and not again.ok and after == [run.gold, g.build.display_symbols(0), run.loadout.upgrades], "同じ報酬は 1 回だけ受け取れる")

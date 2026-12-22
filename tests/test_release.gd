extends SceneTree
## 魔力ゲージ・運命解放・目押しのずれの説明の自動テスト（描画なし）。
## 使い方: godot --headless --path . -s tests/test_release.gd
## 仕様: docs/FATE_RELEASE.md

var _fail := 0
var _count := 0


func _initialize() -> void:
	_test_gauge_math()
	_test_manual_only()
	_test_release_timing()
	_test_release_effect()
	_test_speed_overlap()
	_test_no_regain()
	_test_battle_reset()
	_test_results_unchanged()
	_test_bases()
	_test_feedback()
	_test_circle()
	_test_independent()
	print("%d checks, %d failed" % [_count, _fail])
	quit(1 if _fail > 0 else 0)


func _check(cond: bool, what: String) -> void:
	_count += 1
	if not cond:
		_fail += 1
		printerr("FAIL: ", what)


func _rules() -> FateReleaseRules:
	return (load("res://data/fate_release.tres") as FateReleaseRules).duplicate()


func _game(seed_value: int = 1) -> SlotGame:
	var m := SlotMachine.new(load("res://data/slot_config.tres"))
	var g := SlotGame.new(m, load("res://data/game_rules.tres"), RngService.new(seed_value), load("res://data/rush_rules.tres"),
		load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	g.gauge.rules = _rules()
	g.gauge.rules.perfect_basis = &"grade"
	g.gauge.rules.profile = &"three_spins"
	_heal(g)
	return g


func _heal(g: SlotGame) -> void:
	g.battle.player_max_hp = 1000000
	g.battle.player_hp = 1000000
	g.battle.enemy_hp = 1000000


## 1 回転。early_mk: コマの中心の何 mk 手前で押すか。滑りは slip に固定する（-1 なら本番のリール制御）。
func _spin(g: SlotGame, t: Array, early_mk: int, slip: int = 0, manual: Array = [true, true, true]) -> Dictionary:
	var got := [{}]
	var cb := func(res: Dictionary) -> void: got[0] = res
	g.turn_resolved.connect(cb)
	var keep := g.machine.slip_provider
	if slip >= 0:
		g.machine.slip_provider = func(_r: int, _p: int, _b: int) -> int: return slip
	_check(g.machine.lever_on(t[0]), "レバーオン")
	t[0] += 1500000
	for r in 3:
		var model := g.machine.reels[r]
		var wait := posmod(-early_mk - model.pos_mk_at(t[0]), 1000)
		t[0] += wait * 1000000 / model.cruise_speed() + 100
		g.machine.stop_reel(r, t[0], manual[r])
		t[0] += 100000
	t[0] += 2000000
	g.machine.advance(t[0])
	t[0] += 1000000
	g.machine.slip_provider = keep
	g.turn_resolved.disconnect(cb)
	return got[0]


func _test_gauge_math() -> void:
	var g := FateGauge.new(_rules())
	var expected := [1, 3, 6, 9, 10]
	for i in 5:
		var r := g.on_spin_end(true, false)
		_check(g.mana == expected[i], "ALL PERFECT %d 回目で %d" % [i + 1, expected[i]])
		_check(r.became_full == (i == 4), "最大になった合図は 5 回目だけ")
	var again := g.on_spin_end(true, false)
	_check(g.mana == 10 and not again.became_full and again.gained == 0, "最大を超えない")
	var h := FateGauge.new(_rules())
	h.on_spin_end(true, false)
	h.on_spin_end(true, false)
	h.on_spin_end(false, false)
	_check(h.mana == 3 and h.streak == 0, "失敗しても魔力は残り、連続だけ切れる")
	h.on_spin_end(true, false)
	_check(h.mana == 4, "連続が切れたあとは +1 から")


func _test_manual_only() -> void:
	var g := _game()
	var t := [0]
	var res := _spin(g, t, 200)
	_check(res.all_perfect and res.reel_grades == [0, 0, 0] and g.gauge.mana == 1, "3 本とも PERFECT で +1（役の成立は問わない）")
	_heal(g)
	res = _spin(g, t, 200, 0, [true, false, true])
	_check(res.reel_grades == [0, 0, 0] and not res.all_perfect and g.gauge.mana == 1, "自動停止が混ざると魔力は増えない（判定は PERFECT のまま）")
	_check(g.gauge.streak == 0, "自動停止は連続も切る")
	_heal(g)
	res = _spin(g, t, 700)
	_check(res.reel_grades == [1, 1, 1] and not res.all_perfect, "手前 700mk は GREAT で、対象外")


func _test_release_timing() -> void:
	var g := _game()
	var t := [0]
	_check(not g.release_fate(), "魔力が足りないと発動できない")
	g.gauge.mana = 10
	_check(g.can_release_fate(), "最大なら発動できる")
	g.machine.lever_on(t[0])
	_check(not g.release_fate() and g.gauge.mana == 10, "レバーオンのあとは発動できない")
	g.machine.advance(1500000)
	for r in 3:
		g.machine.stop_reel(r, 1500000 + r * 1000)
	g.machine.advance(4000000)
	t[0] = 5000000
	_heal(g)
	_check(not g.gauge.is_active() and g.gauge.mana == 10, "自動では発動しない")
	g.auto_advance = false
	_spin(g, t, 200)
	_check(g.phase == SlotGame.Phase.SPIN_RESULT and not g.release_fate(), "結果の演出中は発動できない")
	g.finish_player_presentation()
	_heal(g)
	_spin(g, t, 200)
	g.finish_player_presentation()
	_check(not g.release_fate(), "戦闘画面の間は発動できない")
	g.finish_player_battle()
	_check(g.phase == SlotGame.Phase.ENEMY_PREPARING and not g.release_fate(), "敵のターンは発動できない")
	g.finish_enemy_turn()
	_check(g.gauge.mana == 10, "ターンが変わっても魔力は減らない")
	_check(g.release_fate() and g.gauge.mana == 0 and g.gauge.release_left == 3, "発動で魔力をすべて使い、3 回転つづく")
	_check(not g.release_fate(), "発動中は重ねて発動できない")


func _test_release_effect() -> void:
	var rules: GameRules = load("res://data/game_rules.tres")
	var mult := PackedInt32Array([1, 1, 1, 1, 1])
	var fx := {"attack": 150, "guard": 150, "heal": 150, "add": false}
	var cases := [[&"sword", &"damage_enemy", 6, 9, 13, 12], [&"shield", &"block", 6, 9, 13, 12], [&"heart", &"heal", 5, 7, 10, 10]]
	for c: Array in cases:
		var out := []
		for v: Array in [[100, {}], [100, fx], [150, fx], [150, {"attack": 150, "guard": 150, "heal": 150, "add": true}]]:
			var b := Battle.new(rules)
			b.player_hp = 1
			b.release_effect = v[1]
			var ev := b.resolve_player([{"line": 0, "symbol": c[0]}] as Array[Dictionary], v[0], 1, mult, 0)
			_check(ev[0].type == c[1], "%s の出来事の種類" % c[0])
			out.append(int(ev[0].amount))
		_check(out == [c[2], c[3], c[4], c[5]], "%s: 通常・解放・PERFECT×解放（掛け算）・（足し算） = %s" % [c[0], out])
	for s: StringName in [&"seven", &"bar", &"rainbow_seven"]:
		var b := Battle.new(rules)
		b.release_effect = fx
		var ev := b.resolve_player([{"line": 0, "symbol": s}] as Array[Dictionary], 150, 1, mult, 0)
		_check(int(ev[0].amount) == int(rules.role_power[s]), "ボーナス役 %s には掛からない" % s)
	var sk := Battle.new(rules)
	sk.release_effect = fx
	var ev := sk.resolve_player([{"line": 0, "symbol": &"skull"}] as Array[Dictionary], 100, 1, mult, 0)
	_check(int(ev[0].amount) == 21 and int(ev[1].amount) == rules.skull_self_damage, "ドクロは攻撃だけ増え、自傷は増えない")


func _test_speed_overlap() -> void:
	# 発動 → 次の 3 回転だけ 70%
	var g := _game()
	var t := [0]
	g.gauge.mana = 10
	g.release_fate()
	for i in 4:
		_heal(g)
		g.machine.lever_on(t[0])
		_check(g.machine.reel_speed_percent(0) == (70 if i < 3 else 100), "解放 %d 回転目の速度" % (i + 1))
		t[0] += 2500000
		g.machine.advance(t[0])
		for r in 3:
			g.machine.stop_reel(r, t[0] + r * 1000)
		t[0] += 3000000
		g.machine.advance(t[0])
		t[0] += 1000000
	# ASSIST_SLOW と重なったら遅いほうだけ（掛け合わせない）
	for c: Array in [[80, 70], [60, 60], [40, 40]]:
		var h := _game()
		h.debug_enabled = true
		h.debug = {"assist_percent": c[0]}
		h._prepare_next_spin()
		h.gauge.mana = 10
		h.release_fate()
		h.machine.lever_on(0)
		_check(h.machine.reel_speed_percent(1) == c[1], "ASSIST %d%% と解放 70%% → %d%%" % c)
	# 解放だけの減速は ASSIST_SLOW として通知しない
	var k := _game()
	var seen := [0]
	k.assist_slow.connect(func(_i: Dictionary) -> void: seen[0] += 1)
	k.gauge.mana = 10
	k.release_fate()
	k.machine.lever_on(0)
	_check(seen[0] == 0 and k._slowed.is_empty(), "解放だけの減速は ASSIST_SLOW に数えない")
	# 1 回転・50% の組
	var o := _game()
	o.gauge.rules.profile = &"one_spin"
	o.gauge.mana = 10
	o.release_fate()
	o.machine.lever_on(0)
	_check(o.machine.reel_speed_percent(2) == 50 and o.gauge.release_left == 1, "データで 1 回転・50% に切り替わる")


func _test_no_regain() -> void:
	var g := _game()
	var t := [0]
	var ended := [0]
	g.release_ended.connect(func() -> void: ended[0] += 1)
	g.gauge.mana = 10
	g.release_fate()
	for i in 3:
		_heal(g)
		var res := _spin(g, t, 200)
		_check(res.released and res.all_perfect and g.gauge.mana == 0 and g.gauge.streak == 0, "解放中は ALL PERFECT でも魔力が増えない")
	_check(ended[0] == 1 and not g.gauge.is_active(), "3 回転で終わる")
	_heal(g)
	var after := _spin(g, t, 200)
	_check(not after.released and g.gauge.mana == 1, "終わったあとは +1 から貯まる")


func _test_battle_reset() -> void:
	var g := _game()
	g.gauge.mana = 7
	g.gauge.streak = 2
	g.start_battle()
	_check(g.gauge.mana == 0 and g.gauge.streak == 0, "戦闘開始で 0")
	g.gauge.mana = 10
	g.release_fate()
	g.battle.outcome = Battle.Outcome.WIN
	g.auto_advance = false
	g.phase = SlotGame.Phase.SPIN_RESULT
	g.finish_player_presentation()
	_check(g.phase == SlotGame.Phase.VICTORY and g.gauge.mana == 0 and not g.gauge.is_active(), "戦闘終了でリセット")
	var h := _game()
	h.gauge.mana = 5
	h.battle.player_hp = 1000
	h.pass_turn()
	_check(h.battle.player_hp < 1000 and h.gauge.mana == 5, "被ダメージ・ターン経過で減らない")


## 魔力ゲージがあっても、発動しない限り、同じ入力の結果は変わらない（抽選・停止位置・判定・ダメージ・RUSH）。
func _test_results_unchanged() -> void:
	var logs := []
	for on in [false, true]:
		var g := _game(77)
		g.gauge.rules.gauge_max = 10 if on else 1000000
		g.gauge.rules.perfect_basis = &"target" if on else &"grade"
		g.aim_target = &"sword" if on else &""
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		var t := [0]
		var lines := PackedStringArray()
		for i in 600:
			_heal(g)
			if i % 40 == 0:
				g.force_jackpot = true
			var res := _spin(g, t, rng.randi_range(0, 999), -1)
			lines.append("%s %s %s %s %s" % [g.machine.result_indices(), res.reel_grades, res.bonus, res.player_events, res.rush])
		logs.append("\n".join(lines))
	_check(logs[0] == logs[1], "発動しなければ 600 回転の結果が完全に一致する")
	# 発動しても、乱数の消費（内部抽選の列）は変わらない
	var draws := []
	for release in [false, true]:
		var g := _game(78)
		var seq := []
		g.bonus_drawn.connect(func(f: StringName, n: bool) -> void: seq.append([f, n]))
		var t := [0]
		for i in 200:
			_heal(g)
			g.bonus_flag = &""
			if g.rush.is_active():
				g.rush.force_end(&"test")
			if release:
				g.gauge.mana = 10
				g.release_fate()
			_spin(g, t, 200, 0)
		draws.append(seq)
	_check(draws[0] == draws[1] and draws[0].size() == 200, "解放中も内部抽選の結果の列は同じ")


func _test_bases() -> void:
	# press: 滑りを除いて見る
	var g := _game()
	var t := [0]
	g.gauge.rules.perfect_basis = &"press"
	var res := _spin(g, t, 200, 2)
	_check(res.reel_grades == [3, 3, 3] and res.all_perfect and g.gauge.mana == 1, "press: 2 コマ滑って MISS でも、押した位置が合っていれば貯まる")
	# target: 狙った絵柄との差だけ。早い側・遅い側の両方
	for c: Array in [[400, true], [-400, true], [600, false], [-600, false]]:
		var h := _game()
		h.gauge.rules.perfect_basis = &"target"
		h.aim_target = &"sword"
		_check(_aim_all(h, &"sword", c[0]) == c[1], "target: 剣の中心から %d mk → %s" % c)
	var n := _game()
	n.gauge.rules.perfect_basis = &"target"
	_check(not _aim_all(n, &"sword", 0), "target: 狙いを決めていなければ貯まらない")


## 3 リールとも symbol の中心の early_mk 手前（負なら通過後）で押す。ALL PERFECT 扱いになったか。
func _aim_all(g: SlotGame, symbol: StringName, early_mk: int) -> bool:
	g.machine.lever_on(0)
	var t := 1500000
	for r in 3:
		var model := g.machine.reels[r]
		var strip: ReelStrip = g.machine.config.strips[r]
		var span := strip.length() * 1000
		var wait := span
		for i in strip.length():
			if strip.symbols[i] == symbol:
				wait = mini(wait, posmod(i * 1000 - early_mk - model.pos_mk_at(t), span))
		t += wait * 1000000 / model.cruise_speed() + 100
		g.machine.stop_reel(r, t)
		t += 50000
	g.machine.advance(t + 2000000)
	return g.gauge.mana == 1


func _test_feedback() -> void:
	var rules: GameRules = load("res://data/game_rules.tres")
	var strip := ReelStrip.new()
	strip.symbols = [&"sword", &"blank", &"heart", &"blank", &"blank", &"bolt", &"blank", &"blank", &"blank", &"gem"] as Array[StringName]
	var aim := func(press: int, slip: int, grade: int) -> Dictionary:
		return {"grade": grade, "grade_name": rules.aim_grade_name(grade), "slip": slip, "press_pos_mk": posmod(press, 10000), "cruise_speed": 28000}
	var f: Dictionary = AimFeedback.describe(aim.call(1300, 0, 1), strip, &"heart", rules)
	_check(f.direction == &"early" and f.error_mk == 700 and f.error_usec == 25000, "700mk 手前 = EARLY 25ms")
	f = AimFeedback.describe(aim.call(2100, 0, 1), strip, &"heart", rules)
	_check(f.direction == &"late" and f.error_mk == -100, "通り過ぎてから 100mk = LATE（止まるのは次のコマ）")
	f = AimFeedback.describe(aim.call(1800, 1, 2), strip, &"heart", rules)
	_check(f.direction == &"" and f.slipped and f.known, "入力は合っていて滑っただけなら、早い・遅いを出さない")
	f = AimFeedback.describe(aim.call(1800, 0, 0), strip, &"heart", rules)
	_check(f.direction == &"" and not f.slipped, "PERFECT には向きを出さない")
	f = AimFeedback.describe(aim.call(1300, 0, 1), strip, &"", rules)
	_check(not f.known and f.direction == &"", "狙いが分からなければ出さない")
	f = AimFeedback.describe(aim.call(5000, 0, 1), strip, &"heart", rules)
	_check(not f.known, "狙った絵柄から遠すぎれば出さない")
	f = AimFeedback.describe(aim.call(9400, 0, 1), strip, &"sword", rules)
	_check(f.direction == &"early" and f.error_mk == 600, "配列の継ぎ目をまたいでも正しい")
	var slow: Dictionary = aim.call(1300, 0, 1)
	slow.cruise_speed = 14000
	_check(AimFeedback.describe(slow, strip, &"heart", rules).error_usec == 50000, "減速中は同じ距離でも時間は 2 倍")


func _test_circle() -> void:
	var g := _game()
	g.gauge.rules.perfect_basis = &"target"
	var seen := []
	g.reel_aimed.connect(func(a: Dictionary) -> void: seen.append([a.grade, a.mana_perfect, a.circle_perfect]))
	var t := [0]
	_spin(g, t, 200)
	_check(seen == [[0, false, true], [0, false, true], [0, false, true]] and g.gauge.mana == 0, "刻印なしの PERFECT は魔法陣だけ進み、魔力は増えない")
	_check((load("res://data/fate_release.tres") as FateReleaseRules).perfect_basis == &"target", "既定は人間が選んだ「刻印した絵柄」")


func _test_independent() -> void:
	var a := _game(1)
	var b := _game(2)
	a.gauge.mana = 10
	a.release_fate()
	_check(b.gauge.mana == 0 and not b.gauge.is_active(), "プレイヤーごとに独立")
	b.machine.lever_on(0)
	_check(b.machine.reel_speed_percent(0) == 100, "他人の解放でリールは遅くならない")

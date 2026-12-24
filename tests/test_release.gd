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
	_test_release_cost()
	_test_release_effect()
	_test_speed_overlap()
	_test_no_regain()
	_test_battle_reset()
	_test_results_unchanged()
	_test_symmetric()
	_test_slip_independent()
	_test_all_perfect_matches()
	_test_free_window()
	_test_window_data()
	_test_frame_rate()
	_test_retarget()
	_test_mark_keeps_results()
	_test_feedback()
	_test_independent()
	_test_snipe()
	_test_snipe_effect()
	print("%d checks, %d failed" % [_count, _fail])
	quit(1 if _fail > 0 else 0)


func _check(cond: bool, what: String) -> void:
	_count += 1
	if not cond:
		_fail += 1
		printerr("FAIL: ", what)


## 狙い撃ちが出る条件: 刻印あり・自分で停止・狙った役が揃わなかった・PERFECT 2 本以上。盤面と抽選は変えない。
func _test_snipe() -> void:
	var g := _game(77)
	# いまの滑り（D-111）では、正確に狙えばほぼ必ず揃い、外れる場面がほとんど出ない。引き込みを切って、揃わない回を作る
	g.rules = g.rules.duplicate()
	g.rules.assist_slip = 0
	g.rules.follow_slip = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var got := [{}]
	g.turn_resolved.connect(func(r: Dictionary) -> void: got[0] = r)
	var t := 0
	var seen := {"full": 0, "half": 0, "none": 0, "formed": 0}
	for n in 400:
		if g.battle.outcome != Battle.Outcome.ONGOING:
			g.start_battle()
		g.battle.player_hp = g.battle.player_max_hp
		var mark: StringName = [&"sword", &"shield", &"gem", &""][n % 4]
		g.aim_target = mark
		t += 1000000
		if not g.machine.lever_on(t):
			continue
		t += 800000
		var manual := n % 9 != 0
		for reel in 3:
			var m := g.machine.reels[reel]
			var strip := g.machine.config.strips[reel]
			var want: StringName = mark if mark != &"" else &"sword"
			var off := rng.randi_range(-700, 700)
			var wait := strip.length() * 1000
			for i in strip.length():
				if strip.symbols[i] == want:
					wait = mini(wait, posmod(i * 1000 + off - m.pos_mk_at(t), strip.length() * 1000))
			t += wait * 1000000 / m.velocity_at(t) + 1
			g.machine.stop_reel(reel, t, manual)
		t += 3000000
		g.machine.advance(t)
		var r: Dictionary = got[0]
		var s: Dictionary = r.snipe
		var a: SpinAction = r.action
		var formed: bool = (r.wins as Array).any(func(w: Dictionary) -> bool: return w.symbol == mark)
		var perfect: int = (r.reel_grades as Array).count(0)
		var expect: bool = manual and mark != &"" and not formed and r.bonus == &"" and perfect >= (3 if mark == &"gem" else 2)
		_check(s.is_empty() != expect, "狙い撃ちの条件 %d" % n)
		_check(a.snipe == s, "行動へ入る")
		seen.formed += 1 if formed and perfect >= 2 else 0
		if s.is_empty():
			seen.none += 1
			continue
		_check(s.symbol == mark and s.full == (perfect == 3) and int(s.percent) == g.rules.snipe_percent[perfect], "中身")
		_check(not a.is_miss() and a.roles().has(mark) == bool(s.full) and a.shown().has(mark), "3 本 PERFECT だけが、成立した役に数えられる")
		_check(ActionCodec.decode(ActionCodec.encode(a)).snipe == s, "ほかの端末へ送られる")
		seen["full" if s.full else "half"] += 1
	_check(seen.full > 5 and seen.half > 5 and seen.none > 5 and seen.formed > 5, "どの場合も試した %s" % seen)


## 効果は、その役が中段に 1 ラインだけ揃ったのと同じ。PERFECT 2 本なら半分。封印には勝てない。
func _test_snipe_effect() -> void:
	for sym: StringName in [&"sword", &"bolt", &"shield", &"heart"]:
		var sums := []
		for kind: String in ["line", "full", "half", "sealed"]:
			var g := _game(3)
			g.battle.player_hp = 10
			var a := SpinAction.new()
			a.grade_percent = 150
			a.line_multipliers = PackedInt32Array([1, 1, 1, 1, 1])
			if kind == "line":
				a.wins.assign([{"symbol": sym, "line": 0}])
				a.line_mods = [{"power_percent": 130, "hits": 1}]
			else:
				a.snipe = {"symbol": sym, "percent": 50 if kind == "half" else 100, "full": kind != "half", "perfect": 3, "multiplier": 1, "mods": {"power_percent": 130, "hits": 1}}
			if kind == "sealed":
				g.battle.sealed = {"role": sym, "turns": 1}
			var ev := BattleResolver.resolve_now(g.battle, a)
			_check(kind == "line" or ev.all(func(e: Dictionary) -> bool: return int(e.get("line", -1)) == -1), "ラインには紐づかない")
			var s := TurnActionBuffer.summarize(ev)
			sums.append(int(s.damage) + int(s.block) + int(s.heal))
		_check(sums[0] > 0 and sums[1] == sums[0], "%s: 1 ラインぶん %s" % [sym, sums])
		_check(sums[2] > 0 and absi(sums[2] * 2 - sums[1]) <= 3, "%s: 半分 %s" % [sym, sums])
		_check(sums[3] == 0, "%s: 封印された役は出ない" % sym)


func _rules() -> FateReleaseRules:
	var rr: FateReleaseRules = (load("res://data/fate_release.tres") as FateReleaseRules).duplicate()
	rr.release_cost = 10
	rr.gauge_max = 10   # 計算の確認用に固定する（データを調整してもテストが変わらないように）
	return rr


func _game(seed_value: int = 1) -> SlotGame:
	var m := SlotMachine.new(load("res://data/slot_config.tres"))
	var g := SlotGame.new(m, load("res://data/game_rules.tres"), RngService.new(seed_value), load("res://data/rush_rules.tres"),
		load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	g.gauge.rules = _rules()
	g.gauge.rules.profile = &"three_spins"
	g.aim_target = &"sword"
	_heal(g)
	return g


func _heal(g: SlotGame) -> void:
	g.battle.player_max_hp = 1000000
	g.battle.player_hp = 1000000
	g.battle.enemy_hp = 1000000


## 1 回転。early_mk: symbol（&"" ならどのコマでも）の中心の何 mk 手前で押すか（負なら通過後）。滑りは slip に固定する（-1 なら本番のリール制御）。
func _spin(g: SlotGame, t: Array, early_mk: int, slip: int = 0, manual: Array = [true, true, true], symbol: StringName = &"sword") -> Dictionary:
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
		t[0] += _wait_mk(g, r, t[0], early_mk, symbol) * 1000000 / model.cruise_speed() + 100
		g.machine.stop_reel(r, t[0], manual[r])
		t[0] += 100000
	t[0] += 2000000
	g.machine.advance(t[0])
	t[0] += 1000000
	g.machine.slip_provider = keep
	g.turn_resolved.disconnect(cb)
	return got[0]


## symbol の中心の early_mk 手前まで、あと何 mk 回るか。
func _wait_mk(g: SlotGame, reel: int, t: int, early_mk: int, symbol: StringName) -> int:
	var pos := g.machine.reels[reel].pos_mk_at(t)
	if symbol == &"":
		return posmod(-early_mk - pos, 1000)
	var strip: ReelStrip = g.machine.config.strips[reel]
	var wait := strip.length() * 1000
	for i in strip.length():
		if strip.symbols[i] == symbol:
			wait = mini(wait, posmod(i * 1000 - early_mk - pos, strip.length() * 1000))
	return wait


func _test_gauge_math() -> void:
	var g := FateGauge.new(_rules())
	var expected := [1, 3, 6, 9, 10]
	for i in 5:
		var r := g.on_spin_end(true, false)
		_check(g.mana == expected[i], "ALL PERFECT %d 回目で %d" % [i + 1, expected[i]])
		_check(r.became_ready == (i == 4), "最大になった合図は 5 回目だけ")
	var again := g.on_spin_end(true, false)
	_check(g.mana == 10 and not again.became_ready and again.gained == 0, "最大を超えない")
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
	_check(res.reel_grades == [0, 0, 0] and res.all_perfect and g.gauge.mana == 1, "自動停止が混ざると魔力は増えない（評価は ALL PERFECT のまま）")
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


## 必要量に届けば最大でなくても発動でき、余った魔力は残る。
func _test_release_cost() -> void:
	var rr := _rules()
	rr.release_cost = 6
	var g := FateGauge.new(rr)
	var ready_at := []
	for i in 4:
		if g.on_spin_end(true, false).became_ready:
			ready_at.append(g.mana)
	_check(ready_at == [6], "必要量に届いたときに 1 回だけ合図する %s" % [ready_at])
	_check(g.release() and g.mana == 3 and g.is_active(), "必要量だけ使い、余りは残る")
	g.gain(10)
	_check(not g.can_release(), "解放中は、魔力があっても重ねて発動できない")
	g = FateGauge.new(rr)
	g.gain(5)
	_check(not g.release() and g.mana == 5, "必要量に届かなければ発動できない")
	var data: FateReleaseRules = load("res://data/fate_release.tres")
	_check(data.release_cost <= data.gauge_max, "本番の必要量は、ゲージの最大を超えない")
	var s := FateGauge.new(data).snapshot()
	_check(int(s.cost) == data.release_cost and int(s.power_percent) == data.attack_percent, "画面に出す値は、データと同じ")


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


## 中心の前後で対称。通過した直後でも幅の中なら PERFECT。
func _test_symmetric() -> void:
	for c: Array in [[0, 0], [100, 0], [480, 0], [520, 1], [980, 1], [1020, 2], [1480, 2], [1520, 3]]:
		for side: int in [1, -1]:
			var g := _game()
			var seen := []
			g.reel_aimed.connect(func(a: Dictionary) -> void: seen.append([a.grade, signi(a.error_mk) == side or c[0] == 0]))
			# 剣が 1 枚だけの配列で測る（隣の剣のほうが近くならないように）
			g.machine.config = _single_sword(g.machine.config)
			g.machine.rebuild_reels()
			_spin(g, [0], c[0] * side)
			_check(seen == [[c[1], true], [c[1], true], [c[1], true]], "中心から %+d mk → %d（%s）" % [c[0] * side, c[1], seen])


func _single_sword(cfg: SlotConfig) -> SlotConfig:
	var out: SlotConfig = cfg.duplicate()
	var strips: Array[ReelStrip] = []
	for i in 3:
		var st := ReelStrip.new()
		st.symbols = [&"sword", &"blank", &"blank", &"heart", &"blank", &"shield", &"blank", &"gem", &"blank", &"blank"] as Array[StringName]
		strips.append(st)
	out.strips = strips
	return out


## 同じ時刻に押せば、何コマ滑っても評価は同じ。内部成立の引き込みでも変わらない。
func _test_slip_independent() -> void:
	for early: int in [400, -400, 700, -700]:
		var logs := []
		for slip in 5:
			var g := _game()
			var res := _spin(g, [0], early, slip)
			logs.append(res.reel_grades)
		_check(logs.count(logs[0]) == 5, "中心から %+d mk: 滑り 0〜4 コマで評価が同じ %s" % [early, logs[0]])
	var pulled := []
	var stops := []
	for bonus: StringName in [&"", &"seven", &"bar"]:
		var grades := []
		var at := []
		for i in 30:
			var g := _game(4)
			g.force_bonus = bonus
			for r in 3:
				g.machine.reels[r].set_rest_index(i * 5 + r * 3)   # いろいろな場所で押す
			var res := _spin(g, [i * 77777], i * 33, -1, [true, true, true], &"")
			grades.append(res.reel_grades)
			at.append(g.machine.result_indices())
		pulled.append(grades)
		stops.append(at)
	_check(pulled[0] == pulled[1] and pulled[0] == pulled[2], "ボーナスが成立していても評価は同じ（成立の手がかりにもならない）")
	_check(stops[0] != stops[1] and stops[0] != stops[2], "引き込みで停止位置は変わっている（比較が成り立っている）")


## 各リールの評価・ALL PERFECT・魔力が食い違わない。
func _test_all_perfect_matches() -> void:
	var g := _game(9)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var shown := []
	g.reel_graded.connect(func(_r: int, _s: int, name: String) -> void: shown.append(name))
	var t := [0]
	var same := true
	var hits := 0
	for i in 400:
		_heal(g)
		g.gauge.reset()
		g.aim_target = [&"sword", &"seven", &""][i % 3]
		shown.clear()
		var res := _spin(g, t, rng.randi_range(-600, 600), -1, [true, true, true], g.aim_target)
		var three: bool = shown.count("PERFECT") == 3
		hits += 1 if three else 0
		same = same and res.all_perfect == three and (res.reel_grades.count(0) == 3) == three
		same = same and g.gauge.mana == (1 if three and g.aim_target != &"" else 0)
	_check(same and hits > 50 and hits < 350, "表示が 3 つとも PERFECT のときだけ ALL PERFECT。刻印があれば必ず魔力 +1（%d / 400）" % hits)


## 狙いなし: いちばん近いコマの中心との距離。幅は別の値。適当に押したときの割合は修正前（27%）と同じくらい。
func _test_free_window() -> void:
	var rules: GameRules = load("res://data/game_rules.tres")
	for c: Array in [[130, 0], [-130, 0], [200, 1], [-200, 1], [350, 2], [-350, 2], [450, 3], [-450, 3]]:
		var g := _game()
		g.aim_target = &""
		var res := _spin(g, [0], c[0], 0, [true, true, true], &"")
		_check(res.reel_grades == [c[1], c[1], c[1]], "狙いなし: 中心から %+d mk → %d" % c)
	var g := _game()
	g.aim_target = &""
	var count := [0, 0, 0, 0]
	var effect := 0
	for i in 1000:
		var a := g.judge_press(0, i * 21, &"")
		count[a.grade] += 1
		effect += rules.aim_effect(a.grade)
	_check(count[0] > 250 and count[0] < 290, "無作為の PERFECT は約 27%%（%s）" % [count])
	_check(effect / 1000 >= 118 and effect / 1000 <= 122, "無作為の平均の効果は約 120%%（%d%%）" % (effect / 1000))
	# 刻印した絵柄がそのリールに無ければ、狙いなしの幅で見る
	var none := g.judge_press(0, 300, &"no_such_symbol")
	_check(none.aim_symbol == &"" and none.grade == 2, "リールに無い絵柄は基準にしない")


## 幅はデータで変えられる。
func _test_window_data() -> void:
	var g := _game()
	g.rules = g.rules.duplicate()
	g.rules.aim_window_mk = PackedInt32Array([200, 400, 600])
	_check(_spin(g, [0], 300).reel_grades == [1, 1, 1], "PERFECT の幅を 200mk にすると、300mk は GREAT")
	var h := _game()
	h.aim_target = &""
	h.rules = h.rules.duplicate()
	h.rules.aim_window_free_mk = PackedInt32Array([300, 400, 450])
	_check(_spin(h, [0], 290, 0, [true, true, true], &"").reel_grades == [0, 0, 0], "狙いなしの幅も変えられる")


## 同じ操作時刻なら、描画の間隔（30 / 60 / 144fps・不規則）を変えても、評価・停止位置が同じ。
func _test_frame_rate() -> void:
	var logs := []
	for steps: Array in [[33333], [16667], [6944], [1000], [50000, 3000, 21000]]:
		var g := _game(21)
		var log := []
		g.reel_aimed.connect(func(a: Dictionary) -> void: log.append([a.reel, a.error_mk, a.grade, a.slip]))
		var now := 0
		var k := 0
		var t0 := 0
		for i in 12:
			_heal(g)
			g.aim_target = [&"sword", &"seven", &""][i % 3]
			var ops := [[t0, -1], [t0 + 1312345 + i * 3331, 0], [t0 + 1600001 + i * 7717, 1], [t0 + 1900777 + i * 1291, 2]]
			while now < t0 + 3500000:
				now += int(steps[k % steps.size()])
				k += 1
				# 入力は、描画のコマの始めにまとめて届く。時刻は押した瞬間のもの
				while not ops.is_empty() and int(ops[0][0]) <= now:
					var op: Array = ops.pop_front()
					if op[1] < 0:
						g.machine.lever_on(op[0])
					else:
						g.machine.stop_reel(op[1], op[0])
				g.machine.advance(now)
			t0 += 3600000
		logs.append(log)
	_check(logs[0].size() == 36 and logs.count(logs[0]) == logs.size(), "更新の間隔が違っても評価が同じ（%d 回の停止）" % logs[0].size())


## 回っているあいだは狙いを変えられる（「狙え！」を見てから刻印を替えられる）。最初の停止で固定。
func _test_retarget() -> void:
	var g := _game()
	var seen := []
	g.reel_aimed.connect(func(a: Dictionary) -> void: seen.append([a.aim_symbol, a.grade]))
	g.machine.lever_on(0)
	g.aim_target = &"seven"
	var t := 1500000
	for r in 3:
		t += _wait_mk(g, r, t, 200, &"seven") * 1000000 / g.machine.reels[r].cruise_speed() + 100
		g.machine.stop_reel(r, t)
		g.aim_target = &"sword"
		t += 100000
	_check(seen == [[&"seven", 0], [&"seven", 0], [&"seven", 0]], "最初の停止までに替えた刻印で、3 リールとも評価する %s" % [seen])


## 刻印で変わるのは、評価・通常役の倍率と、通常役の引き込み（D-111）だけ。同じ場所で押せば、ボーナスが揃うかどうかは刻印の有無で変わらない。
## （ランを通した比較はできない。通常役の止まる位置が変わると、次の回転の始まりの位置も変わるため）
func _test_mark_keeps_results() -> void:
	var g := _game(77)
	var config: SlotConfig = g.machine.config
	var orders := [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]]
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var hits := 0
	var same := true
	for i in 3000:
		var bases := []
		for strip in config.strips:
			bases.append(rng.randi_range(0, strip.length() - 1))
		var order: Array = orders[i % 6]
		for flag: StringName in [&"", &"seven", &"bar"]:
			var results := []
			for mark: StringName in [&"", &"sword", &"skull", &"seven"]:
				var stopped := {}
				for r: int in order:
					var slip := ReelControl.choose_slip(config, g.rules, stopped, r, bases[r], flag, mark)
					stopped[r] = bases[r] + slip
				var wins := LineJudge.evaluate(config, g.rules, [stopped[0], stopped[1], stopped[2]])
				results.append(wins.filter(func(w: Dictionary) -> bool: return g.rules.is_bonus(w.symbol)).size() > 0)
			same = same and results.count(results[0]) == results.size() and (flag != &"" or not results[0])
			hits += int(results[0])
	_check(same and hits > 0, "刻印の有無でボーナスの成立が同じ（成立 %d 回）" % hits)


## ダメージの数字を除いた写し（倍率が変われば、RUSH の累計ダメージの表示だけは変わる）。
func _no_damage(list: Array) -> Array:
	return list.map(func(e: Dictionary) -> Dictionary:
		var c := e.duplicate()
		c.erase("damage")
		c.erase("total_damage")
		return c)


func _test_feedback() -> void:
	var g := _game()
	g.machine.config = _single_sword(g.machine.config)
	g.machine.rebuild_reels()
	var target := [&"heart"]   # 3 番のコマ
	var f := func(press: int, speed: int = 28000) -> Dictionary:
		var a := g.judge_press(0, posmod(press, 10000), target[0])
		a["cruise_speed"] = speed
		return AimFeedback.describe(a)
	var r: Dictionary = f.call(2300)
	_check(r.direction == &"early" and r.error_mk == 700 and r.error_usec == 25000, "700mk 手前 = EARLY 25ms")
	r = f.call(3700)
	_check(r.direction == &"late" and r.error_mk == -700, "通り過ぎてから 700mk = LATE")
	r = f.call(3100)
	_check(r.direction == &"" and r.known and r.grade == 0, "通過直後の PERFECT には向きを出さない")
	r = f.call(6000)
	_check(not r.known and r.direction == &"", "狙った絵柄から遠すぎれば出さない")
	target[0] = &"sword"
	r = f.call(9400)
	_check(r.direction == &"early" and r.error_mk == 600, "配列の継ぎ目をまたいでも正しい")
	_check(absi(f.call(9400, 14000).error_usec - r.error_usec * 2) <= 1, "減速中は同じ距離でも時間は 2 倍")
	target[0] = &""
	r = f.call(2300)
	_check(not r.known, "狙いが決まっていなければ出さない")


func _test_independent() -> void:
	var a := _game(1)
	var b := _game(2)
	a.gauge.mana = 10
	a.release_fate()
	_check(b.gauge.mana == 0 and not b.gauge.is_active(), "プレイヤーごとに独立")
	b.machine.lever_on(0)
	_check(b.machine.reel_speed_percent(0) == 100, "他人の解放でリールは遅くならない")

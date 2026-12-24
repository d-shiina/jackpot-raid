extends SceneTree
## 予告・運命干渉・ASSIST_SLOW・運命逆転・神域干渉・時間系レリック・デバッグ指定の自動テスト（描画なし）。
## 使い方: godot --headless --path . -s tests/test_fate.gd
## 仕様: docs/FATE_SYSTEM.md

var _fail := 0
var _count := 0


func _initialize() -> void:
	_test_unflagged_rate()
	_test_lever_expectation()
	_test_fate_weights()
	_test_omen_independent()
	_test_reel_speed_change()
	_test_assist_in_game()
	_test_reach_slow()
	_test_reversal()
	_test_divine()
	_test_causal_board()
	_test_debug()
	print("%d checks, %d failed" % [_count, _fail])
	quit(1 if _fail > 0 else 0)


func _check(cond: bool, what: String) -> void:
	_count += 1
	if not cond:
		_fail += 1
		printerr("FAIL: ", what)


func _game(seed_value: int, announce_mode: StringName = &"normal", omen_cfg: OmenConfig = null) -> SlotGame:
	var m := SlotMachine.new(load("res://data/slot_config.tres"))
	var ac: AnnounceConfig = (load("res://data/announce_config.tres") as AnnounceConfig).duplicate()
	ac.mode = announce_mode
	var g := SlotGame.new(m, load("res://data/game_rules.tres"), RngService.new(seed_value), load("res://data/rush_rules.tres"),
		load("res://data/bonus_lottery.tres"), ac, omen_cfg)
	m.slip_provider = g.provide_slip
	g.battle.player_hp = 1000000
	g.battle.player_max_hp = 1000000
	g.battle.enemy_hp = 1000000
	return g


func _press_time(g: SlotGame, reel: int, t0: int, symbol: StringName) -> int:
	var model := g.machine.reels[reel]
	var strip: ReelStrip = g.machine.config.strips[reel]
	var span := strip.length() * ReelModel.MK
	for k in 700000:   # いちばん遅い 4.5 コマ/秒（18 × 25%）でも 1 周ぶん探す
		var t := t0 + k * 10
		var pos := model.pos_mk_at(t)
		for idx in strip.length():
			if strip.symbols[idx] == symbol and posmod(idx * ReelModel.MK - pos, span) <= 2:
				return t
	return t0


## 1 回転。targets[リール] の絵柄を中段に狙って押す（&"" なら決まった時刻）。
func _spin(g: SlotGame, t: int, targets: Array = [&"", &"", &""]) -> Array:
	var out: Array = [{}]
	var cb := func(res: Dictionary) -> void: out[0] = res
	g.turn_resolved.connect(cb)
	g.machine.lever_on(t)
	t += 800000
	for reel in [0, 1, 2]:
		var sym: StringName = targets[reel]
		var tt := _press_time(g, reel, t, sym) if sym != &"" else t
		g.machine.stop_reel(reel, tt)
		t = tt + 150000
	t += 3000000
	g.machine.advance(t)
	g.turn_resolved.disconnect(cb)
	return [out[0], t + 100000]


func _test_unflagged_rate() -> void:
	# 期待度 E = p a / (p a + (1 - p) b) になること
	var ok := true
	for p: int in [12500, 50000, 74000, 300000]:
		for e: int in [1500, 3000, 5000, 7500, 9000]:
			var a := 1500
			var b := OmenPlanner.unflagged_rate(a, p, e, 10000, 10000)
			var pf := p / 1000000.0
			var got: float = pf * a / (pf * a + (1.0 - pf) * b) if b > 0 else 1.0
			if absf(got - e / 10000.0) > 0.01:
				ok = false
				printerr("  p=%d E=%d → b=%d 期待度 %.4f" % [p, e, b, got])
	_check(ok, "非成立時の発生率の式で目標の期待度になる（誤差 1pt 以内）")
	_check(OmenPlanner.unflagged_rate(1500, 50000, 10000, 10000, 10000) == 0, "期待度 100% は非成立で出ない")
	_check(OmenPlanner.unflagged_rate(0, 50000, 3000, 10000, 10000) == 0, "成立時 0% なら非成立も 0%")


## レバーの予告: 実際の内部抽選で各設定 30 万回、期待度の実測が目標 ±2pt に入る。
func _test_lever_expectation() -> void:
	var cfg: OmenConfig = load("res://data/omen_config.tres")
	var planner := OmenPlanner.new(cfg)
	var lot := BonusLottery.new(load("res://data/bonus_lottery.tres"))
	var game_rng := RandomNumberGenerator.new()
	game_rng.seed = 11
	var fx_rng := RandomNumberGenerator.new()
	fx_rng.seed = 12
	var ok := true
	for setting in [1, 6]:
		var table := lot.table(setting)
		var ppm := {}
		for i in table.size():
			ppm[lot.rules.roles[i]] = table[i]
		var shown := {}
		var hit := {}
		for i in 300000:
			var flag := lot.draw(game_rng, table)
			for c in planner.plan_lever(flag, true, ppm, &"normal", fx_rng):
				shown[c.tier] = int(shown.get(c.tier, 0)) + 1
				if flag != &"":
					hit[c.tier] = int(hit.get(c.tier, 0)) + 1
		for tier in OmenConfig.LEVER_TIERS:
			var n := int(shown.get(tier, 0))
			var e := int(cfg.expect_bp[tier]) / 100.0
			var got := 100.0 * int(hit.get(tier, 0)) / maxi(n, 1)
			var sigma := 100.0 * sqrt(e / 100.0 * (1.0 - e / 100.0) / maxi(n, 1))
			if n < 300 or absf(got - e) > maxf(4.0 * sigma, 1.0):
				ok = false
				printerr("  設定%d %s: %d 回 期待度 %.1f%%（目標 %.0f%%）" % [setting, tier, n, got, e])
	_check(ok, "レバーの予告の期待度が目標どおり（設定 1・6、各 30 万回、±4σ）")
	_check(planner.plan_lever(&"seven", false, {&"seven": 12500}, &"normal", fx_rng).is_empty(), "持ち越し中の回転では予告を抽選しない")


func _test_fate_weights() -> void:
	var planner := OmenPlanner.new(load("res://data/omen_config.tres"))
	var ppm := {&"bar": 33333, &"seven": 12500, &"rainbow_seven": 2000}
	var wf := planner.fate_weights(&"seven", &"seven", ppm, &"normal")
	var wn := planner.fate_weights(&"", &"seven", ppm, &"normal")
	_check(wf[0] == 2500 and wf[1] == 1500, "運命干渉: 成立時の発生率はデータどおり")
	# 非成立時のリーチはまれなので、非成立時の発生率は成立時より高くなることがある（リーチ自体が強い示唆。期待度は式で決まる）
	_check(wn[0] > 0 and wn[1] < wn[0], "非成立時も出る。超スローは時間停止より出にくい（%s）" % str(wn))
	# 期待度の式（R1・R0 込み）: P(成立|リーチ) を q として a q / (a q + b (1 - q)) が目標
	var reach: PackedInt32Array = planner.config.reach_bp[&"seven"]
	var p := 12500 / 1000000.0
	var q := p * reach[0] / (p * reach[0] + (1.0 - p) * reach[1])
	var e_ts := q * wf[0] / (q * wf[0] + (1.0 - q) * wn[0])
	var e_ss := q * wf[1] / (q * wf[1] + (1.0 - q) * wn[1])
	_check(absf(e_ts - 0.75) < 0.01 and absf(e_ss - 0.90) < 0.01, "運命干渉の期待度の式: 時間停止 %.3f・超スロー %.3f" % [e_ts, e_ss])
	planner.fate_rate_percent = 150
	var wf2 := planner.fate_weights(&"seven", &"seven", ppm, &"normal")
	var wn2 := planner.fate_weights(&"", &"seven", ppm, &"normal")
	_check(wf2[0] == 3750 and absf(float(wn2[0]) / wf2[0] - float(wn[0]) / wf[0]) < 0.01, "時空シリーズの倍率は成立・非成立の両方に掛かる（期待度は不変）")
	var rng := RandomNumberGenerator.new()
	_check(planner.plan_fate(&"seven", true, [], ppm, &"normal", rng).is_empty(), "リーチが無ければ運命干渉は出ない")


## 予告・告知の設定を変えても、内部抽選・リール・戦闘の結果は同じ。
func _test_omen_independent() -> void:
	var off: OmenConfig = (load("res://data/omen_config.tres") as OmenConfig).duplicate()
	off.flagged_bp = {&"oddity": 0, &"weak": 0, &"strong": 0, &"hot": 0, &"time_stop": 0, &"super_slow": 0}
	off.flagged_bp_by_mode = {}
	var hot: OmenConfig = (load("res://data/omen_config.tres") as OmenConfig).duplicate()
	hot.flagged_bp = {&"oddity": 3000, &"weak": 3000, &"strong": 2000, &"hot": 2000, &"time_stop": 6000, &"super_slow": 4000}
	var logs := []
	var omens_seen := 0
	for cfg in [null, off, hot]:
		for mode in [&"normal", &"oddity", &"simple"]:
			var g := _game(31, mode, cfg)
			var log := PackedStringArray()
			var t := 0
			for i in 150:
				var out := _spin(g, t)
				t = out[1]
				omens_seen += (out[0].omens as Array).size()
				log.append("%s|%s|%s|%d" % [str(out[0].wins), g.bonus_flag, out[0].bonus, g.battle.enemy_hp])
			logs.append("\n".join(log))
	var same := true
	for l in logs:
		same = same and l == logs[0]
	_check(same, "予告の設定（3 種）× 告知カスタム（3 種）で結果が変わらない")
	_check(omens_seen > 0, "予告が実際に出ている（%d 回）" % omens_seen)


func _test_reel_speed_change() -> void:
	var m := ReelModel.new(21, 0)
	m.start(0, 28000, 380000)
	var t := 1000000
	var before := m.pos_mk_at(t)
	_check(m.change_speed(t, 28000 * 40 / 100), "定速中は速度を変えられる")
	_check(m.pos_mk_at(t) == before, "速度を変えた瞬間の位置が連続")
	var p1 := m.pos_mk_at(t + 100000)
	_check(posmod(p1 - before, 21000) == 1120, "変更後は新しい速度で進む（0.1 秒で %d mk）" % posmod(p1 - before, 21000))
	_check(m.velocity_at(t + 1) == 11200, "速度の読み取りも新しい値")
	# 停止は新しい速度で: 押した位置の次のコマ境界に止まる
	var info := m.request_stop(t + 500000, 0)
	var press: int = info.press_pos_mk
	_check(info.target_index == posmod((press + 999) / 1000, 21), "減速中の停止位置は押した位置から決まる（表示と判定が一致）")
	_check(not m.change_speed(t + 600000, 28000), "停止操作のあとは速度を変えない")
	# フレームの刻みが違っても同じ結果
	var res := []
	for step in [1000, 16667, 33333]:
		var mc := SlotMachine.new(load("res://data/slot_config.tres"))
		mc.next_speed_percent = PackedInt32Array([60, 60, 60])
		mc.lever_on(0)
		var tt := 0
		while tt < 1200000:
			tt += step
			mc.advance(tt)
		mc.set_reel_speed_percent(2, 1200000, 25)
		for r in 3:
			mc.stop_reel(r, 1500000 + r * 210000)
		while tt < 6000000:
			tt += step
			mc.advance(tt)
		res.append(str(mc.result_indices()))
	_check(res[0] == res[1] and res[1] == res[2], "減速があってもフレームの刻みで結果が変わらない")


func _test_assist_in_game() -> void:
	# 時の砂時計（+25%）を 4 つで確実に: フラグを持ち越した回転でリールが減速する
	var g := _game(41)
	for i in 4:
		g.add_time_relic(load("res://data/relics/time/hourglass.tres"))
	var events := []
	g.assist_slow.connect(func(info: Dictionary) -> void: events.append(info))
	g.force_bonus = &"seven"
	var out := _spin(g, 0, [&"sword", &"sword", &"sword"])
	_check(g.bonus_flag == &"seven" and out[0].bonus == &"", "外してフラグを持ち越す")
	_check(g.machine.next_speed_percent == PackedInt32Array([60, 60, 60]), "次の回転は 0.6 倍速（%s）" % str(g.machine.next_speed_percent))
	var aims := []
	g.reel_aimed.connect(func(a: Dictionary) -> void: aims.append(a))
	out = _spin(g, out[1], [&"seven", &"seven", &"seven"])
	_check(events.size() >= 1 and events[0].trigger == &"prompt" and events[0].percent == 60, "レバーオンで ASSIST_SLOW の通知")
	_check(aims.size() == 3 and aims[0].slowed and aims[0].speed_percent == 60, "目押し判定に減速の情報が載る")
	_check(out[0].bonus == &"seven" and out[0].bonus_grade == 0, "減速中でも判定は押した位置どおり（PERFECT）")
	_check(g.machine.next_speed_percent == PackedInt32Array([100, 100, 100]), "揃ったら速度は元に戻る")
	# 告知カスタム（演出設定）で ASSIST_SLOW の発動が変わらない
	var speeds := []
	for mode in [&"normal", &"simple", &"complete", &"oddity"]:
		var g2 := _game(43, mode)
		g2.add_time_relic(load("res://data/relics/time/hourglass.tres"))
		var log := PackedStringArray()
		var t := 0
		for i in 80:
			if i % 10 == 0:
				g2.force_bonus = &"bar"
			var o := _spin(g2, t, [&"skull", &"skull", &"skull"])
			t = o[1]
			log.append(str(g2.machine.next_speed_percent))
		speeds.append("\n".join(log))
	_check(speeds[0] == speeds[1] and speeds[1] == speeds[2] and speeds[2] == speeds[3], "告知カスタムで ASSIST_SLOW の発動が変わらない")
	# 時空のレバー: 減速が 1 回転長く、代償で通常時は 1.05 倍速
	var g3 := _game(44)
	for i in 4:
		g3.add_time_relic(load("res://data/relics/time/hourglass.tres"))
	g3.add_time_relic(load("res://data/relics/time/chrono_lever.tres"))
	_check(g3.machine.next_speed_percent == PackedInt32Array([105, 105, 105]), "時空のレバー: 通常時は 105%")
	g3.force_bonus = &"bar"
	var o3 := _spin(g3, 0, [&"skull", &"skull", &"skull"])
	var slowed := 0
	for i in 3:
		if g3.bonus_flag == &"":
			break
		if g3.machine.next_speed_percent[0] < 100:
			slowed += 1
		o3 = _spin(g3, o3[1], [&"skull", &"skull", &"skull"])
	_check(slowed >= 2, "時空のレバー: 減速が 2 回転続く（%d）" % slowed)


func _test_reach_slow() -> void:
	# 時詠みのリール: 赤 7 のリーチで残りのリールが減速（フラグの有無は見ない）
	for flagged in [true, false]:
		var checked := false
		for seed_value in range(51, 71):
			var g := _game(seed_value)
			g.add_time_relic(load("res://data/relics/time/time_reading_reel.tres"))
			var events := []
			g.assist_slow.connect(func(info: Dictionary) -> void: events.append(info))
			if flagged:
				g.force_bonus = &"seven"
			var aims := []
			g.reel_aimed.connect(func(a: Dictionary) -> void: aims.append(a))
			var out := _spin(g, 0, [&"seven", &"seven", &"seven"])
			var idx := g.machine.result_indices()
			var had_reach := FateLogic.reach_symbols(g.machine.config, g.rules, {0: idx[0], 1: idx[1]}).has(&"seven")
			if not had_reach:
				continue
			var reach := false
			for e in events:
				reach = reach or (e.trigger == &"reach" and e.reels == PackedInt32Array([2]))
			_check(reach, "時詠みのリール: リーチで第 3 リールが減速（フラグ%s）" % ("あり" if flagged else "なし"))
			_check(aims.size() == 3 and aims[2].slowed and not aims[0].slowed, "減速は残りのリールだけ")
			if flagged:
				_check(out[0].bonus == &"seven", "減速中に狙って揃う")
			else:
				_check(out[0].bonus == &"" and out[0].voided.is_empty(), "成立していなければ減速しても揃わない（蹴飛ばし）")
			checked = true
			break
		if flagged:
			_check(checked, "赤 7 のリーチを作れた")
		# フラグなしのリーチは押し方しだいで作れないことがある（滑り制御が通常役を優先するため）。作れたときだけ確かめる。


func _test_reversal() -> void:
	var cfg: SlotConfig = load("res://data/slot_config.tres")
	var rules: GameRules = load("res://data/game_rules.tres")
	var idx := FateLogic.reversal_index(cfg, rules, PackedInt32Array([0, 0, 10]), 2, &"seven", 21)
	_check(idx >= 0 and idx < 10, "逆転先: 第 3 リールを戻して赤 7 が揃う位置（%d）" % idx)
	var syms := FateLogic.reach_symbols(cfg, rules, {0: 0, 1: 0})
	_check(syms.has(&"seven"), "赤 7 のリーチを見つける")
	# モルの懐中時計: リーチで外したら 1 戦闘 1 回だけ戻す
	var g := _game(61)
	g.add_time_relic(load("res://data/relics/time/mol_watch.tres"))
	var revs := []
	var order := []
	g.fate_reversal.connect(func(info: Dictionary) -> void: revs.append(info); order.append(&"reversal"))
	g.turn_resolved.connect(func(_r: Dictionary) -> void: order.append(&"turn"))
	g.force_bonus = &"seven"
	var out := _spin(g, 0, [&"seven", &"seven", &"skull"])
	_check(revs.size() == 1 and out[0].bonus == &"seven", "懐中時計: 外した赤 7 を逆転で揃える")
	_check(order == [&"reversal", &"turn"], "fate_reversal は turn_resolved より先")
	_check(not out[0].reversal.is_empty() and out[0].reversal.to_index == g.machine.reels[2].stopped_index(), "最後のリールの位置が逆転先に変わっている")
	_check(out[0].bonus_grade == 3, "逆転しても目押しの判定は MISS のまま（目押しの恩恵は無し、基本報酬だけ）")
	g.force_bonus = &"seven"
	out = _spin(g, out[1], [&"seven", &"seven", &"skull"])
	_check(revs.size() == 1 and out[0].bonus == &"" and g.bonus_flag == &"seven", "2 回目は回数切れでフラグ持ち越し")
	# 装備が無ければ逆転しない（既定の基本確率は 0）
	var g2 := _game(62)
	g2.force_bonus = &"seven"
	var out2 := _spin(g2, 0, [&"seven", &"seven", &"skull"])
	_check(out2[0].bonus == &"" and out2[0].reversal.is_empty(), "効果が無ければ演出だけで揃うことはない")
	# フラグが無ければ逆転しない
	var g3 := _game(63)
	g3.add_time_relic(load("res://data/relics/time/mol_watch.tres"))
	var out3 := _spin(g3, 0, [&"seven", &"seven", &"skull"])
	_check(out3[0].reversal.is_empty() or g3.bonus_flag != &"", "フラグが無い回転では逆転しない")


func _test_divine() -> void:
	var rules: TimeRules = (load("res://data/time_rules.tres") as TimeRules).duplicate()
	rules.divine_ppm = 1000000 - 500000   # 外れの区間をすべて神域干渉にして必ず起こす
	var m := SlotMachine.new(load("res://data/slot_config.tres"))
	var g := SlotGame.new(m, load("res://data/game_rules.tres"), RngService.new(71), load("res://data/rush_rules.tres"),
		load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"), null, rules)
	m.slip_provider = g.provide_slip
	g.battle.enemy_hp = 1000000
	var div := []
	var cues := []
	g.divine_intervention.connect(func(info: Dictionary) -> void: div.append(info))
	g.announce_cue.connect(func(c: Dictionary) -> void: cues.append(c))
	var out := [{}, 0]
	var hit := false
	for i in 20:
		var before_flag := g.bonus_flag
		cues.clear()
		out = _spin(g, out[1])
		if out[0].divine:
			hit = true
			_check(before_flag == &"" and out[0].spin_mode == RushState.Mode.NONE, "神域干渉は通常時・フラグなしの回転だけ")
			_check(g.rush.is_active() and g.rush.state.rank == 1, "神域干渉で HEAVEN'S GATE に突入")
			_check(cues.is_empty(), "神域干渉は予告なしで起こる")
			break
	_check(hit and div.size() == 1, "神域干渉が起こる")
	# ボーナスの確率は変わらない（同じ乱数の外れの末尾を使う）
	var lot := BonusLottery.new(load("res://data/bonus_lottery.tres"))
	var t := lot.table(1)
	_check(lot.pick(1000000 - 1, t) == &"" and lot.pick(1000000 - 15, t) == &"", "神域干渉の区間はボーナスと重ならない")


func _test_causal_board() -> void:
	var g := _game(81)
	for i in 4:
		g.add_time_relic(load("res://data/relics/time/hourglass.tres"))
	g.add_time_relic(load("res://data/relics/time/causal_board.tres"))
	g.add_time_relic(load("res://data/relics/time/chrono_set_3.tres"))
	g.force_bonus = &"bar"
	var out := _spin(g, 0, [&"skull", &"skull", &"skull"])
	out = _spin(g, out[1], [&"bar", &"bar", &"bar"])
	var causal := 0
	var mana := 0
	for e in out[0].player_events:
		if e.type == &"damage_enemy" and e.get("source", &"") == &"causal":
			causal += 1
		if e.type == &"mana_gain":
			mana += 1
	_check(causal >= 1 and mana == causal, "因果の魔導基板: 減速中の目押し成功で追加攻撃（%d 回）、時空 3 部位で魔力" % causal)


func _test_debug() -> void:
	var g := _game(91)
	var cues := []
	var fates := []
	g.announce_cue.connect(func(c: Dictionary) -> void: cues.append(c))
	g.fate_intervention.connect(func(f: Dictionary) -> void: fates.append(f))
	g.debug = {&"omen": &"hot", &"fate": &"super_slow"}
	var out := _spin(g, 0, [&"seven", &"seven", &"seven"])
	_check(cues.is_empty() and fates.is_empty(), "debug_enabled でなければデバッグ指定は効かない（本番）")
	g.debug_enabled = true
	g.debug = {&"omen": &"hot", &"fate": &"super_slow", &"assist_percent": 25}
	cues.clear()
	g.force_bonus = &"seven"
	out = _spin(g, out[1], [&"seven", &"seven", &"seven"])
	var has_hot := false
	for c in cues:
		has_hot = has_hot or c.get("tier", &"") == &"hot"
	_check(has_hot, "予告の段階を指定できる")
	_check(fates.size() == 1 and fates[0].tier == &"super_slow", "運命干渉を指定できる")
	_check(g.machine.next_speed_percent == PackedInt32Array([25, 25, 25]), "減速倍率を指定できる")
	g.debug = {&"reversal": &"mol_strike"}
	g.force_bonus = &"seven"
	var revs := []
	g.fate_reversal.connect(func(info: Dictionary) -> void: revs.append(info))
	out = _spin(g, out[1], [&"seven", &"seven", &"skull"])
	_check(revs.size() == 1 and revs[0].pattern == &"mol_strike" and revs[0].source == &"debug", "運命逆転を見せ方つきで指定できる")

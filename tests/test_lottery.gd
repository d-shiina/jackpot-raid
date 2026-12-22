extends SceneTree
## ボーナスの内部抽選・フラグ持ち越し・滑り制御・目押し判定・告知の自動テスト（描画なし）。
## 使い方: godot --headless --path . -s tests/test_lottery.gd

const BONUS: Array[StringName] = [&"bar", &"seven", &"rainbow_seven"]

var _fail := 0
var _count := 0


func _initialize() -> void:
	_test_lottery_table()
	_test_lottery_measured()
	_test_wild()
	_test_kick_and_pull()
	_test_flag_carry()
	_test_aim_grade()
	_test_bonus_reward()
	_test_line_consistency()
	_test_reel_mod()
	_test_frame_rate()
	_test_announce()
	_test_replay()
	print("%d checks, %d failed" % [_count, _fail])
	quit(1 if _fail > 0 else 0)


func _check(cond: bool, what: String) -> void:
	_count += 1
	if not cond:
		_fail += 1
		printerr("FAIL: ", what)


func _config() -> SlotConfig:
	return load("res://data/slot_config.tres")


func _rules() -> GameRules:
	return load("res://data/game_rules.tres")


func _lot_rules() -> BonusLotteryRules:
	return load("res://data/bonus_lottery.tres")


func _game(seed_value: int, cfg: SlotConfig = null, announce: AnnounceConfig = null) -> SlotGame:
	var m := SlotMachine.new(cfg if cfg != null else _config())
	var g := SlotGame.new(m, _rules(), RngService.new(seed_value), load("res://data/rush_rules.tres"), _lot_rules(),
		announce if announce != null else load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	g.battle.player_hp = 1000000
	g.battle.player_max_hp = 1000000
	g.battle.enemy_hp = 1000000
	return g


func _test_lottery_table() -> void:
	var lot := BonusLottery.new(_lot_rules())
	var t1 := lot.table(1)
	_check(t1 == PackedInt32Array([33333, 12500, 2000]), "設定 1: 1/30・1/80・1/500（ppm）")
	_check(lot.table(6) == PackedInt32Array([50000, 20000, 4000]), "設定 6: 1/20・1/50・1/250")
	_check(lot.table(3) == PackedInt32Array([38462, 14286, 2500]), "設定 3: 1/26・1/70・1/400")
	# 排他: 区間が重ならない
	_check(lot.pick(0, t1) == &"bar" and lot.pick(33332, t1) == &"bar" and lot.pick(33333, t1) == &"seven"
		and lot.pick(45832, t1) == &"seven" and lot.pick(45833, t1) == &"rainbow_seven" and lot.pick(47833, t1) == &"", "排他の区間（1 回転に最大 1 種類）")
	# 補正（装備・レリック・RUSH 状態など）
	var t := lot.table(1, -1, [{"source": &"lever", "role": &"bar", "percent": 200}])
	_check(t[0] == 66666 and t[1] == 12500, "レバー: BAR 2 倍")
	t = lot.table(1, -1, [{"source": &"relic", "role": &"all", "percent": 150}, {"source": &"board", "role": &"rainbow_seven", "add_ppm": 1000}])
	_check(t == PackedInt32Array([49999, 18750, 4000]), "倍率を掛けてから加算")
	t = lot.table(1, -1, [{"source": &"event", "role": &"all", "add_ppm": 1000000}])
	var total := t[0] + t[1] + t[2]
	_check(total <= _lot_rules().total_cap_ppm and t[0] > 0 and t[1] > 0 and t[2] > 0, "合計の上限で縮める（%d ppm）" % total)
	t = lot.table(1, -1, [{"source": &"cabinet", "role": &"seven", "percent": 0}])
	_check(t[1] == 0, "倍率 0 で成立しない")
	var r := _lot_rules().duplicate()
	r.rush_percent = PackedInt32Array([100, 200, 300, 400])
	var lot2 := BonusLottery.new(r)
	_check(lot2.table(1, 0)[0] == 66666 and lot2.table(1, -1)[0] == 33333, "RUSH 状態の補正")
	# SlotGame 経由の補正の入口
	var g := _game(1)
	g.lottery_mods.append({"source": &"set_bonus", "role": &"seven", "percent": 300})
	_check(g.lottery_table()[1] == 37500, "SlotGame.lottery_mods で補正できる")
	g.change_setting(5, &"shop")
	_check(g.lottery_table()[1] == 60000, "設定 6 × 3 倍")


## 各設定 20 万回の抽選で、実測が理論値の ±4σ に入ること（100 万回の比較は tools/sim/lottery_sim.gd）。
func _test_lottery_measured() -> void:
	var lot := BonusLottery.new(_lot_rules())
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var n := 200000
	var ok := true
	for s in range(1, 7):
		var t := lot.table(s)
		var hits := [0, 0, 0, 0]
		for i in n:
			var d := lot.draw(rng, t)
			var k := BONUS.find(d)
			hits[k if k >= 0 else 3] += 1
		for k in 3:
			var p := t[k] / 1000000.0
			var sigma := sqrt(n * p * (1.0 - p))
			if absf(hits[k] - n * p) > 4.0 * sigma:
				ok = false
				printerr("  設定%d %s: 実測 %d / 理論 %.0f" % [s, BONUS[k], hits[k], n * p])
	_check(ok, "設定 1〜6 の実測が理論値に一致（各 20 万回）")


func _test_wild() -> void:
	var r := _rules()
	for b in BONUS:
		_check(LineJudge.match_symbol([b, &"wild", b], r) == &"" and LineJudge.match_symbol([&"wild", &"wild", b], r) == &""
			and LineJudge.match_symbol([b, b, b], r) == b, "ワイルドは %s の代わりにならない" % b)
	_check(LineJudge.match_symbol([&"bar", &"seven", &"rainbow_seven"], r) == &"", "異なるボーナス絵柄の混在は不成立")


func _test_kick_and_pull() -> void:
	var cfg := _config()
	var r := _rules()
	var started := Time.get_ticks_msec()
	_check(ReelValidator.count_leaks(cfg, r, &"") == 0, "未成立のボーナスは全押し位置・全押し順で揃わない")
	for f in BONUS:
		_check(ReelValidator.count_leaks(cfg, r, f) == 0, "%s 成立中でも、ほかのボーナスは全押し位置・全押し順で揃わない" % f)
	print("     全押し順の検査 %d ms" % (Time.get_ticks_msec() - started))
	_check(ReelValidator.problems(cfg, r, false).is_empty(), "標準の配列は全ボーナスを揃えられる")
	# 引き込み: 各リールで絵柄の 0〜4 コマ手前を押せば揃う（全押し順）
	var orders := [[0, 1, 2], [2, 1, 0], [1, 0, 2]]
	for f in BONUS:
		var pos := []
		for strip in cfg.strips:
			pos.append(strip.symbols.find(f))
		var all_ok := true
		for a in 5:
			for b in 5:
				for c in 5:
					for order: Array in orders:
						var stopped := {}
						var bases := [pos[0] - a, pos[1] - b, pos[2] - c]
						for reel: int in order:
							var slip := ReelControl.choose_slip(cfg, r, stopped, reel, bases[reel], f)
							stopped[reel] = posmod(bases[reel] + slip, 21)
						var got := false
						for w in LineJudge.evaluate(cfg, r, PackedInt32Array([stopped[0], stopped[1], stopped[2]])):
							got = got or w.symbol == f
						all_ok = all_ok and got
		_check(all_ok, "%s 成立中: 4 コマ手前までなら引き込んで揃う" % f)


## 押し位置を探す: reel の位置が「symbol が中段に来る位置の offset_mk 手前」になる最初の時刻。
func _press_time(g: SlotGame, reel: int, t0: int, symbol: StringName, offset_mk: int) -> int:
	var model := g.machine.reels[reel]
	var strip: ReelStrip = g.machine.config.strips[reel]
	var span := strip.length() * ReelModel.MK
	for k in 400000:
		var t := t0 + k * 10
		var pos := model.pos_mk_at(t)
		for idx in strip.length():
			if strip.symbols[idx] != symbol:
				continue
			var d := posmod(idx * ReelModel.MK - pos, span)
			if d <= offset_mk and d >= offset_mk - 2:
				return t
	return t0


## 1 回転: 中段に symbol を狙って、offset_mk 手前で押す。symbol が &"" なら aim_t の決まった時刻で押す。
func _spin(g: SlotGame, t: int, symbol: StringName = &"", offset_mk: int = 0, offsets: Array = []) -> Array:
	var out: Array = [{}]
	var cb := func(res: Dictionary) -> void: out[0] = res
	g.turn_resolved.connect(cb)
	g.machine.lever_on(t)
	t += 800000
	for reel in [0, 1, 2]:
		var off: int = offsets[reel] if not offsets.is_empty() else offset_mk
		var tt := _press_time(g, reel, t, symbol, off) if symbol != &"" else t
		g.machine.stop_reel(reel, tt)
		t = tt + 150000
	t += 500000
	g.machine.advance(t)
	g.turn_resolved.disconnect(cb)
	return [out[0], t + 100000]


func _test_flag_carry() -> void:
	var g := _game(5)
	g.force_bonus = &"bar"
	var drawn: Array = []
	g.bonus_drawn.connect(func(f: StringName, n: bool) -> void: drawn.append([f, n]))
	var out := _spin(g, 0, &"sword")   # BAR を狙わない
	_check(g.bonus_flag == &"bar" and out[0].bonus == &"", "目押しに失敗してもフラグは残る")
	_check(not out[0].wins.is_empty() or true, "通常役は成立してよい")
	g.lottery_mods.append({"source": &"event", "role": &"all", "add_ppm": 1000000})
	var t: int = out[1]
	var dup := false
	var held := 0
	for i in 8:
		if g.bonus_flag != &"bar":
			break
		drawn.clear()
		g.force_bonus = &"seven"
		out = _spin(g, t, &"skull")
		t = out[1]
		# 揃わなかった回転では BAR のまま。新しい成立は起きない（揃った回転でも、その回転の抽選は BAR 保持中に引いたので無効）
		dup = dup or drawn[0][1] or drawn[0][0] != &"bar"
		if out[0].bonus == &"":
			held += 1
			dup = dup or g.bonus_flag != &"bar"
	_check(not dup and held >= 1, "フラグ保持中は新しいボーナスを抽選しない（重複しない。持ち越し %d 回転）" % held)
	g.bonus_flag = &"bar"
	g.start_battle()
	_check(g.bonus_flag == &"bar", "次の戦闘へ持ち越す")
	g.lottery_mods.clear()
	out = _spin(g, t, &"bar")
	t = out[1]
	_check(out[0].bonus == &"bar" and g.bonus_flag == &"", "揃えたら発動してフラグを解除")
	g.force_bonus = &"seven"
	_spin(g, t, &"sword")
	g.start_run()
	_check(g.bonus_flag == &"", "ラン開始でリセット")


func _test_aim_grade() -> void:
	var r := _rules()
	_check(r.aim_grade(0) == 0 and r.aim_grade(500) == 0 and r.aim_grade(501) == 1 and r.aim_grade(1000) == 1
		and r.aim_grade(1500) == 2 and r.aim_grade(1501) == 3 and r.aim_grade(4000) == 3, "判定幅 ±500 / ±1000 / ±1500mk（U-501）")
	_check(r.aim_effect(0) == 150 and r.aim_effect(1) == 125 and r.aim_effect(2) == 100 and r.aim_effect(3) == 100, "通常役の効果 150 / 125 / 100 / 100%")
	var g := _game(9)
	var aims: Array = []
	g.reel_aimed.connect(func(a: Dictionary) -> void: aims.append(a))
	var out := _spin(g, 0, &"sword", 20)
	_check(aims.size() == 3, "目押し判定は全リールで毎回行う")
	var all_perfect := true
	for a: Dictionary in aims:
		all_perfect = all_perfect and a.grade == 0 and a.distance_mk <= 50
	_check(all_perfect and out[0].grade_percent == 150, "中心の 0.02 コマ手前で押せば 3 リールとも PERFECT、通常役 150%")
	aims.clear()
	g.aim_target = &"sword"
	out = _spin(g, out[1], &"sword", 0, [200, 800, 1300])
	_check(aims.size() == 3 and aims[0].grade == 0 and aims[1].grade == 1 and aims[2].grade == 2 and out[0].grade_percent == (150 + 125 + 100) / 3,
		"リールごとの判定の平均が通常役の効果（PERFECT・GREAT・GOOD → %d%%）" % out[0].grade_percent)


func _test_bonus_reward() -> void:
	# PERFECT: 突入 + ストック 1 + 昇格抽選
	var g := _game(11)
	g.force_bonus = &"seven"
	var out := _spin(g, 0, &"seven", 20)
	var types := []
	for e: Dictionary in out[0].rush_events:
		types.append(e.type)
	_check(out[0].bonus == &"seven" and out[0].bonus_grade == 0 and g.rush.is_active(), "PERFECT で赤 7 → RUSH 突入")
	_check(types.has(&"promote_roll") and g.rush.state.stock >= 1, "PERFECT: 昇格抽選 + ストック 1")
	# GREAT: ストック 1
	var g2 := _game(12)
	g2.force_bonus = &"seven"
	out = _spin(g2, 0, &"seven", 800)
	_check(out[0].bonus_grade == 1 and g2.rush.state.stock == 1 and g2.rush.state.rank == 0, "GREAT: ストック 1")
	# MISS でも揃えば基本報酬（突入）を保証
	var g3 := _game(13)
	g3.force_bonus = &"seven"
	out = _spin(g3, 0, &"seven", 2500)   # 2.5 コマ手前 → 滑りで引き込む
	_check(out[0].bonus == &"seven" and out[0].bonus_grade == 3 and g3.rush.is_active() and g3.rush.state.stock == 0, "MISS でも揃えば突入を保証（恩恵なし）")
	# 虹 7 は HEAVEN'S GATE へ
	var g4 := _game(14)
	g4.force_bonus = &"rainbow_seven"
	out = _spin(g4, 0, &"rainbow_seven", 250)
	_check(out[0].bonus == &"rainbow_seven" and g4.rush.state.rank >= 1, "虹 7 で HEAVEN'S GATE 以上に突入")
	# RUSH 中の BAR はストック +1（目押し GOOD）
	var t: int = out[1]
	var before := g4.rush.state.stock
	if g4.rush.mode() == RushState.Mode.RUSH:
		g4.force_bonus = &"bar"
		var frac_before := g4.rush.state.stock_fraction
		var pct := g4.rush_rules.stock_gain_percent(g4.rush.state.rank)
		var o2 := _spin(g4, t, &"bar", 1300)   # GOOD（目押しの恩恵なし）
		var gain := 0
		for e: Dictionary in o2[0].rush_events:
			if e.type == &"stock_gain":
				gain += e.amount + e.overflow
		_check(o2[0].bonus == &"bar" and gain == (frac_before + pct) / 100, "RUSH 中の BAR でストック +1 × ランクの倍率 %d%%（%d → %d）" % [pct, before, g4.rush.state.stock])


## 揃った役と内部成立の整合: 無作為な押し位置で 3000 回転しても、成立していないボーナスは発動しない。
func _test_line_consistency() -> void:
	var g := _game(21)
	var t := 0
	var bad := 0
	var bonuses := 0
	var flags_seen := 0
	var flag_before: StringName = &""
	for i in 3000:
		var out: Array = [{}]
		var cb := func(res: Dictionary) -> void: out[0] = res
		g.turn_resolved.connect(cb)
		g.machine.lever_on(t)
		flag_before = g.bonus_flag
		if flag_before != &"":
			flags_seen += 1
		t += 800000 + (i * 37123) % 400000
		for reel in [0, 1, 2]:
			g.machine.stop_reel(reel, t)
			t += 150000 + (i * 7919 + reel * 1237) % 90000
		t += 500000
		g.machine.advance(t)
		g.turn_resolved.disconnect(cb)
		var res: Dictionary = out[0]
		if not res.voided.is_empty():
			bad += 1
		for w: Dictionary in res.wins:
			if g.rules.is_bonus(w.symbol) and w.symbol != flag_before:
				bad += 1
		if res.bonus != &"":
			bonuses += 1
			if res.bonus != flag_before:
				bad += 1
	_check(bad == 0, "役判定・内部成立・発動が常に一致（3000 回転、発動 %d 回、フラグ保持の回転 %d）" % [bonuses, flags_seen])
	_check(bonuses > 0, "適当に押してもいつかはボーナスが揃う")


func _test_reel_mod() -> void:
	var r := _rules()
	# 虹 7 を 1 本のリールから取り除いた配列（リール改造の失敗例）
	var cfg := _config().duplicate()
	cfg.strips = cfg.strips.duplicate()
	var s2: ReelStrip = cfg.strips[2].duplicate()
	s2.symbols = s2.symbols.duplicate()
	s2.symbols[s2.symbols.find(&"rainbow_seven")] = &"blank"
	cfg.strips[2] = s2
	_check(not ReelValidator.formable(cfg, &"rainbow_seven") and ReelValidator.problems(cfg, r, false).size() == 1, "揃えられない配列を検出する")
	# 代替処理: 全停止で自動発動
	var g := _game(31, cfg)
	g.force_bonus = &"rainbow_seven"
	var out := _spin(g, 0, &"sword")
	_check(out[0].bonus == &"rainbow_seven" and out[0].bonus_auto and g.bonus_flag == &"", "揃えられない配列では全停止で自動発動")
	# 蹴飛ばし不能な配列（全部 BAR）: 揃っても無効
	var cfg2 := _config().duplicate()
	var all_bar := ReelStrip.new()
	var arr: Array[StringName] = []
	for i in 21:
		arr.append(&"bar")
	all_bar.symbols = arr
	cfg2.strips = [all_bar, all_bar, all_bar] as Array[ReelStrip]
	_check(ReelValidator.count_leaks(cfg2, r, &"") > 0, "蹴飛ばせない配列を検出する")
	var g2 := _game(32, cfg2)
	var o2 := _spin(g2, 0)
	_check(o2[0].bonus == &"" and o2[0].voided.size() == 5 and o2[0].wins.is_empty() and not g2.rush.is_active(), "成立していない BAR は揃っても無効（代替処理）")


## 同じ操作時刻を、異なる更新間隔で進めても目押し判定が同じ。
func _test_frame_rate() -> void:
	var ref := ""
	var same := true
	for step in [16667, 4167, 1000, 33333, 7]:
		var g := _game(41)
		var log := PackedStringArray()
		g.reel_aimed.connect(func(a: Dictionary) -> void: log.append("%d:%d:%d" % [a.reel, a.distance_mk, a.grade]))
		var t := 0
		var presses := [[0, &"lever"], [912345, 0], [1203457, 2], [1501011, 1], [2400000, &"lever"], [3212345, 1], [3300001, 0], [3700003, 2]]
		var next := 0
		while t < 4500000:
			while next < presses.size() and presses[next][0] <= t + step:
				var p: Array = presses[next]
				g.machine.advance(p[0])
				if p[1] is StringName:
					g.machine.lever_on(p[0])
				else:
					g.machine.stop_reel(p[1], p[0])
				next += 1
			t += step
			g.machine.advance(t)
		var s := "|".join(log)
		if ref == "":
			ref = s
		same = same and s == ref and log.size() == 6
	_check(same, "フレームレートによって目押し判定が変わらない")


func _test_announce() -> void:
	# 告知カスタムを変えても、内部抽選と結果は同じ
	var logs := []
	for mode: StringName in AnnounceConfig.MODES:
		var ac: AnnounceConfig = load("res://data/announce_config.tres").duplicate()
		ac.mode = mode
		var g := _game(51, null, ac)
		var log := PackedStringArray()
		var t := 0
		for i in 300:
			var out := _spin_fixed(g, t, i)
			t = out[1]
			log.append("%s|%s|%s|%d" % [str(out[0].wins), g.bonus_flag, out[0].bonus, g.battle.enemy_hp])
		logs.append("\n".join(log))
	var same := true
	for l in logs:
		same = same and l == logs[0]
	_check(same, "告知カスタム（6 種）で内部抽選・結果が変わらない")
	# 確定演出は内部成立と必ず一致する
	var cfg: AnnounceConfig = load("res://data/announce_config.tres")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var false_confirm := 0
	var expect_without := 0
	for mode: StringName in AnnounceConfig.MODES:
		var ac := cfg.duplicate()
		ac.mode = mode
		var p := AnnouncePlanner.new(ac)
		for i in 20000:
			for c in p.plan(&"", false, rng):
				if c.kind == &"confirm":
					false_confirm += 1
				else:
					expect_without += 1
	_check(false_confirm == 0, "非成立では確定演出が出ない（12 万回）")
	_check(expect_without == 0, "旧来の期待演出は既定で出ない（予告は OmenPlanner に置き換え。tests/test_fate.gd）")
	# 1 つのフラグに確定告知は 1 回だけ、タイミングはどこかで必ず出る
	var once := true
	for mode: StringName in AnnounceConfig.MODES:
		var ac := cfg.duplicate()
		ac.mode = mode
		for k in 2000:
			var p := AnnouncePlanner.new(ac)
			var confirms := 0
			confirms += _confirms(p.plan(&"bar", true, rng))
			for j in 3:
				confirms += _confirms(p.plan(&"bar", false, rng))
			# 告知しないフラグもある（confirm_bp）。必ず告知するモードでは必ず 1 回
			var always := int(ac.confirm_bp.get(mode, 10000)) >= 10000
			once = once and (confirms == 1 if always else confirms <= 1)
	_check(once, "確定告知はフラグ 1 つに 1 回まで（完全告知・シンプルは必ず 1 回。次回転開始時の告知を含む）")
	# 告知の抽選は内部抽選の乱数を使わない
	var g := _game(61)
	var before := g.rng.game.state
	g.announcer.plan(&"seven", true, g.rng.announce)
	_check(g.rng.game.state == before, "告知の抽選は内部抽選の乱数を消費しない")
	# 狙え演出: 告知済みのフラグを持ち越している回転で出る
	var ac2: AnnounceConfig = cfg.duplicate()
	ac2.mode = &"complete"
	var g2 := _game(62, null, ac2)
	var prompts := []
	var cues := []
	g2.aim_prompt.connect(func(info: Dictionary) -> void: prompts.append(info.symbol))
	g2.announce_cue.connect(func(c: Dictionary) -> void: cues.append(c))
	g2.force_bonus = &"seven"
	var o := _spin(g2, 0, &"sword")
	o = _spin(g2, o[1], &"sword")
	_check(cues.size() >= 1 and cues[0].kind == &"confirm" and cues[0].timing == &"lever", "完全告知: レバーオンで確定告知")
	_check(prompts == [&"seven"], "持ち越した回転で「狙え！」（%s）" % str(prompts))


func _confirms(plan: Array[Dictionary]) -> int:
	var n := 0
	for c in plan:
		if c.kind == &"confirm":
			n += 1
	return n


func _spin_fixed(g: SlotGame, t: int, i: int) -> Array:
	var out: Array = [{}]
	var cb := func(res: Dictionary) -> void: out[0] = res
	g.turn_resolved.connect(cb)
	g.machine.lever_on(t)
	t += 800000 + (i * 37123) % 400000
	for reel in [0, 1, 2]:
		g.machine.stop_reel(reel, t)
		t += 150000 + (i * 7919 + reel * 1237) % 90000
	t += 500000
	g.machine.advance(t)
	g.turn_resolved.disconnect(cb)
	return [out[0], t + 100000]


func _test_replay() -> void:
	var runs := []
	for k in 2:
		var g := _game(71)
		var log := PackedStringArray()
		g.reel_aimed.connect(func(a: Dictionary) -> void: log.append(str(a.distance_mk)))
		var t := 0
		for i in 200:
			var out := _spin_fixed(g, t, i)
			t = out[1]
			log.append("%s|%s|%s|%d|%s" % [str(out[0].wins), g.bonus_flag, out[0].bonus, out[0].grade_percent, str(out[0].rush.chain)])
		runs.append("\n".join(log))
	_check(runs[0] == runs[1], "同じシード・同じ操作で抽選・判定・RUSH まで完全に一致")

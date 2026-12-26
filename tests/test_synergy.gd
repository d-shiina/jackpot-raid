extends SceneTree
## 隣接シナジー・配置の評価・成立率の試算・試し打ちの自動テスト（描画なし）。docs/REEL_CUSTOMIZATION.md
## 使い方: godot --headless --path . -s tests/test_synergy.gd

var _fail := 0
var _count := 0


func _initialize() -> void:
	_test_definitions()
	_test_detector()
	_test_nearest()
	_test_stacks_and_caps()
	_test_battle_effects()
	_test_rejudge()
	_test_hit_rate()
	_test_compare()
	_test_session()
	_test_advisor()
	_test_trial_isolated()
	_test_progress()
	_test_step_scan()
	_test_enchant_advice()
	print("%d checks, %d failed" % [_count, _fail])
	quit(1 if _fail > 0 else 0)


func _check(cond: bool, what: String) -> void:
	_count += 1
	if not cond:
		_fail += 1
		printerr("FAIL: ", what)


func _cat() -> SynergyCatalog:
	return SynergyCatalog.load_default()


func _roles(text: String) -> Array[StringName]:
	var names := {"B": &"bolt", "S": &"sword", "D": &"shield", "H": &"heart", "G": &"gem", "W": &"wild", "-": &"blank", "7": &"seven", "K": &"skull"}
	var out: Array[StringName] = []
	for ch in text:
		out.append(names[ch])
	return out


func _game(seed_value: int = 1, kick: bool = false) -> SlotGame:
	var m := SlotMachine.new(load("res://data/slot_config.tres"))
	var g := SlotGame.new(m, load("res://data/game_rules.tres"), RngService.new(seed_value), load("res://data/rush_rules.tres"),
		load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	g.build_rules = g.build_rules.duplicate()
	g.build_rules.check_kick_on_commit = kick
	g.outside_battle = true
	return g


## 配列を直接差し替えたゲーム（効果のテスト用）。
func _set_reels(g: SlotGame, texts: Array) -> void:
	var strips: Array[ReelStrip] = []
	for t: String in texts:
		var s := ReelStrip.new()
		s.symbols = _roles(t)
		strips.append(s)
	g.build.assign(ReelBuild.from_strips(strips, g.catalog))
	var c: SlotConfig = g.base_config.duplicate()
	c.strips = g.build.role_strips()
	g.machine.config = c
	g.machine.rebuild_reels()
	g.reel_build_changed.emit(g.build)


func _spin(g: SlotGame, t: int = 0) -> Dictionary:
	var out := [{}]
	var cb := func(r: Dictionary) -> void: out[0] = r
	g.turn_resolved.connect(cb)
	g.machine.lever_on(t)
	for reel in 3:
		g.machine.stop_reel(reel, t + 900000 + reel * 150000)
	g.machine.advance(t + 3000000)
	g.turn_resolved.disconnect(cb)
	return out[0]


func _test_definitions() -> void:
	var c := _cat()
	_check(c.list.size() == 9, "シナジー 9 種を読み込む（%d）" % c.list.size())
	var ids := {}
	for s in c.list:
		ids[s.id] = true
		_check(s.pattern.size() == 3 and s.display_name != "" and s.max_stacks >= 1, "%s の定義" % s.id)
		_check(not s.effect_text().contains("{") and s.effect_text() != "", "%s の説明の数値がすべて埋まる: %s" % [s.id, s.effect_text()])
	_check(ids.size() == 9, "ID が重複しない")
	_check(c.get_synergy(&"thunder_chain").effect_text(2) == "雷属性ダメージ +60%", "重なった数で説明の数値が変わる")
	# 最初の配列はどのシナジーも成立していない（組む楽しみを残す）
	var g := _game()
	_check((g.synergy_state.counts as Dictionary).is_empty(), "初期配列ではシナジーなし %s" % g.synergy_state.counts)


func _test_detector() -> void:
	var c := _cat()
	_check(SynergyDetector.detect_reel(_roles("SBBBD"), c).has(&"thunder_chain"), "雷・雷・雷")
	_check(not SynergyDetector.detect_reel(_roles("BBSBD"), c).has(&"thunder_chain"), "間が空くと不成立")
	var wrap := SynergyDetector.detect_reel(_roles("BB-SDB"), c)
	_check(wrap.has(&"thunder_chain") and wrap[&"thunder_chain"].cells == PackedInt32Array([5, 0, 1]), "末尾と先頭がつながる %s" % wrap)
	var two := SynergyDetector.detect_reel(_roles("BBB-BBBS"), c)
	_check(two.size() == 1, "同じシナジーは 1 リール 1 回")
	var share := SynergyDetector.detect_reel(_roles("DHDSD--"), c)
	_check(share.has(&"guardian_prayer") and share.has(&"counter_stance"), "同じ盾を 2 つのシナジーで共有")
	# 逆順
	var s := SynergyData.new()
	s.id = &"x"
	s.pattern = _roles("SDH")
	_check(SynergyDetector.find(_roles("-HDS-"), s).reversed, "逆順を許すと成立")
	s.allow_reverse = false
	_check(SynergyDetector.find(_roles("-HDS-"), s).is_empty(), "逆順を許さないと不成立")
	_check(not SynergyDetector.find(_roles("-SDH-"), s).is_empty(), "正順は成立")
	# ワイルド
	var tc := c.get_synergy(&"thunder_chain")
	_check(SynergyDetector.find(_roles("BWB-S"), tc).is_empty() and not SynergyDetector.find(_roles("BWB-S"), tc, true).is_empty(), "ワイルドは設定で切り替え（既定は数えない）")
	# 定義を足すだけで判定に乗る
	var c2 := SynergyCatalog.new()
	c2.rules = c.rules
	c2.list = [s]
	_check(SynergyDetector.detect_reel(_roles("SDHKK"), c2).has(&"x"), "新しい定義はコードを変えずに判定される")
	_check(SynergyDetector.find(_roles("BB"), tc).is_empty(), "並びより短い配列で壊れない")


func _test_nearest() -> void:
	var c := _cat()
	var tc := c.get_synergy(&"thunder_chain")
	var n := SynergyDetector.nearest(_roles("S-BBDK"), tc)
	_check(n.missing == [&"bolt"] and n.inserts.size() == 1, "雷があと 1 枚 %s" % n)
	var cap := c.get_synergy(&"capacitor")
	_check(SynergyDetector.nearest(_roles("SBBD"), cap).missing == [&"gem"], "蓄電回路は宝石があと 1 枚")
	_check(SynergyDetector.nearest(_roles("SGBD"), cap).missing == [&"bolt"], "蓄電回路は雷があと 1 枚")
	_check(SynergyDetector.nearest(_roles("S-DK"), tc).missing.size() == 3, "1 枚も無ければ 3 枚")
	_check(SynergyDetector.nearest(_roles("BBBS"), tc).missing.is_empty(), "成立済みは不足なし")
	# nearest の挿入位置に足すと本当に成立する（全シナジー × 実際の配列）
	var g := _game()
	for strip in g.build.role_strips():
		for s in c.list:
			var near := SynergyDetector.nearest(strip.symbols, s)
			var arr := strip.symbols.duplicate()
			var ins: Array = near.inserts
			var order := range(ins.size())
			order.sort_custom(func(a: int, b: int) -> bool: return ins[a].at > ins[b].at or (ins[a].at == ins[b].at and a > b))
			for i: int in order:
				arr.insert(ins[i].at, ins[i].symbol)
			if not ins.is_empty():
				_check(not SynergyDetector.find(arr, s).is_empty(), "%s: 示した位置に足すと成立" % s.id)
	var one := SynergyDetector.one_away(_roles("S-BBDK"), tc)
	_check(one.size() == 3, "雷 2 連なら、前・間・後ろの 3 か所であと 1 枚 %s" % [one])


func _test_stacks_and_caps() -> void:
	var g := _game()
	_set_reels(g, ["BBBS7D", "BBBS7D", "BBBS7D"])
	_check(g.synergy_state.counts[&"thunder_chain"] == 3 and g.synergy_state.stacks[&"thunder_chain"] == 2, "3 リール成立でも重複は上限 2")
	_check(g.synergy_mods.role_power[&"bolt"] == 60, "雷 +60%% %s" % g.synergy_mods.role_power)
	_check(g.battle.role_power_bonus[&"bolt"] == 60, "戦闘へ反映")
	_set_reels(g, ["GGGS7D", "-B-S7D", "GGGS7D"])
	_check(g.gold_bonus_percent() == 50, "強欲 2 リールでゴールド +50%")


func _test_battle_effects() -> void:
	# 雷だけのリール: 雷鳴連鎖の有無でダメージが 1.6 倍（上限 2 つ）
	var g := _game()
	_set_reels(g, ["BBBBBB", "BBBBBB", "BBBBBB"])
	g.battle.enemy_hp = 1000000
	var with_syn: Dictionary = _spin(g)
	var line_dmg := 0
	for e: Dictionary in with_syn.player_events:
		if e.type == &"damage_enemy" and not e.has("synergy"):
			line_dmg += e.amount
	var g0 := _game()
	g0.synergies = SynergyCatalog.new()
	g0.synergies.rules = SynergyRules.new()
	_set_reels(g0, ["BBBBBB", "BBBBBB", "BBBBBB"])
	g0.battle.enemy_hp = 1000000
	var base := 0
	for e: Dictionary in _spin(g0).player_events:
		if e.type == &"damage_enemy":
			base += e.amount
	_check(base > 0 and absi(line_dmg * 100 / base - 160) <= 1, "雷鳴連鎖 2 つで雷のダメージ 160%%（%d → %d）" % [base, line_dmg])
	# 魔剣: 剣のダメージの 20% × 2 の雷の追加ダメージ
	g = _game()
	_set_reels(g, ["SBSSSS", "SBSSSS", "SSSSSS"])
	g.battle.enemy_hp = 1000000
	var seen := 0
	for i in 30:
		var r := _spin(g, i * 5000000)
		var sword := 0
		var extra := 0
		for e: Dictionary in r.player_events:
			if e.type == &"damage_enemy" and e.symbol == &"sword" and e.get("source", &"") != &"resonance":
				sword += e.amount + e.blocked
			if e.get("synergy", &"") == &"magic_sword":
				extra += e.amount + e.blocked
				_check(e.symbol == &"bolt", "魔剣の追加ダメージは雷")
		if sword > 0:
			seen += 1
			_check(extra == sword * 40 / 100, "魔剣の追加ダメージ %d / 剣 %d" % [extra, sword])
	_check(seen > 5, "魔剣のテストで剣が揃う")
	# 蓄電回路: 確率（2 つで 40%）
	g = _game()
	_set_reels(g, ["BGBBBB", "BGBBBB", "BBBBBB"])
	g.battle.enemy_hp = 100000000
	var bolt_spins := 0
	var procs := 0
	for i in 600:
		g.battle.player_hp = 60
		var r := _spin(g, i * 5000000)
		if (r.wins as Array).any(func(w: Dictionary) -> bool: return w.symbol == &"bolt"):
			bolt_spins += 1
		procs += (r.player_events as Array).filter(func(e: Dictionary) -> bool: return e.get("synergy", &"") == &"capacitor").size()
	_check(bolt_spins > 300 and absi(procs * 100 / bolt_spins - 40) <= 7, "蓄電回路の発動率 %d / %d" % [procs, bolt_spins])
	# 守護の祈り: 実際に回復した量の 50%
	g = _game()
	_set_reels(g, ["DHDHHH", "HHHHHH", "HHHHHH"])
	g.battle.enemy_hp = 1000000
	g.battle.player_max_hp = 100000
	g.battle.player_hp = 1
	var r2 := _spin(g)
	var heal := 0
	var block := 0
	for e: Dictionary in r2.player_events:
		if e.type == &"heal":
			heal += e.amount
		if e.type == &"block" and e.get("source", &"") == &"synergy":
			block += e.amount
	_check(heal > 0 and block == heal / 2, "守護の祈り: 回復 %d → ブロック %d" % [heal, block])
	# 反撃の構え
	var b := Battle.new(load("res://data/game_rules.tres"))
	b.counter_percent = 50
	b.player_block = 10
	var hp0 := b.enemy_hp
	b.resolve_enemy()
	_check(hp0 - b.enemy_hp == 5 and b.counter_percent == 50, "反撃の構え: 防いだ 10 の 50% を反撃し、次のターンも残る")


func _test_rejudge() -> void:
	var g := _game()
	# 中リールは末尾が「宝石・雷」。その手前に雷を足すと蓄電回路
	var ed := g.begin_reel_edit(&"debug")
	var i := 19
	_check(g.build.cell_at(1, i).symbol_id == &"gem", "前提: 中リール 19 番は宝石")
	ed.add(1, i, &"charged_bolt")
	_check(g.synergy_state.counts.is_empty(), "確定前は変わらない")
	_check(g.commit_reel_edit(ed).ok and g.synergy_state.counts.has(&"capacitor"), "追加で成立（特殊絵柄も元の絵柄で数える）")
	ed = g.begin_reel_edit(&"debug")
	ed.swap(1, i, 1, 3)
	g.commit_reel_edit(ed)
	_check(g.synergy_state.counts.is_empty(), "交換で消える")
	ed = g.begin_reel_edit(&"debug")
	ed.swap(1, i, 1, 3)
	g.commit_reel_edit(ed)
	_check(g.synergy_state.counts.has(&"capacitor"), "戻すと成立")
	# セーブとロード
	var run := RunState.new()
	run.start(5, _game())
	run.game.outside_battle = true
	ed = run.game.begin_reel_edit(&"debug")
	ed.add(1, i, &"bolt")
	run.game.commit_reel_edit(ed)
	var g2 := _game()
	RunState.from_dict(JSON.parse_string(JSON.stringify(run.to_dict())), g2)
	_check(g2.synergy_state.counts.has(&"capacitor"), "ロード後もシナジーが戻る")
	ed = g.begin_reel_edit(&"debug")
	ed.remove(1, i)
	g.commit_reel_edit(ed)
	_check(g.synergy_state.counts.is_empty(), "削除で消える")


func _ctx(g: SlotGame) -> Dictionary:
	return PlacementAdvisor.make_context(g)


## 成立率の試算: 全押し位置を本番の ReelControl・LineJudge で数えた値と一致し、SlotGame を実際に回した頻度にも合う。
func _test_hit_rate() -> void:
	var g := _game()
	var cases := [[], ["compromise"], ["demon"]]
	for ci in cases.size():
		if ci == 1:
			g.battle_mods.min_match = 2
			g.battle_mods.extra_wild_symbols = [&"skull"]
		elif ci == 2:
			g.battle_mods.min_match = 3
			g.battle_mods.extra_wild_symbols = []
			g.battle_mods.center_wild = true
			g.battle_mods.copy_left_to_right = true
		_set_reels(g, ["SBDHGW7-SBDHK", "BGBSDHW-7SDDH", "SSDBHG-7WHKBS"])
		var r := HitRateSim.run(HitRateSim.make_input(g.build, _ctx(g)), HitRateSim.profile())
		var mods := g.battle_mods.judge_mods()
		var cfg := g.machine.config
		var lines := {}
		var any := 0
		var total := 0
		for a in 13:
			for b in 13:
				for c in 13:
					# 刻印なしの滑りは、中心から 0.5 コマより手前か先かでも変わる（ReelControl.near_bonus）
					for half in 8:
						var st := {}
						for reel in 3:
							var base: int = [a, b, c][reel]
							var near := ReelControl.near_bonus(cfg.strips[reel], g.rules, base * 1000 - (750 if (half >> reel) & 1 else 250))
							st[reel] = posmod(base + ReelControl.choose_slip(cfg, g.rules, st, reel, base, &"", &"", near), 13)
						var n := 0
						for w in LineJudge.evaluate_with(cfg, g.rules, PackedInt32Array([st[0], st[1], st[2]]), mods):
							if not g.rules.is_bonus(w.symbol):
								lines[w.symbol] = int(lines.get(w.symbol, 0)) + 1
								n += 1
						any += 1 if n > 0 else 0
						total += 1
		var ok: bool = absf(r.any - float(any) / total) < 0.0001
		for s in lines:
			ok = ok and absf(float(r.lines.get(s, 0.0)) - float(lines[s]) / total) < 0.0001
		_check(ok, "試算が全押し位置の総当たりと一致（条件 %d）%s %s" % [ci, r.any, float(any) / total])
	# 狙って押す: 実際の SlotGame で押した頻度・ダメージと比べる
	g = _game(3)
	_set_reels(g, ["SBDHGW7-SBDHK", "BGBSDHW-7SDDH", "SSDBHG-7WHKBS"])
	g.battle_mods.role_power_bonus = {&"bolt": 20}
	g.build.reels[0][0].upgrade_level = 2
	g.reel_build_changed.emit(g.build)
	var want := HitRateSim.run(HitRateSim.make_input(g.build, _ctx(g)), HitRateSim.profile(&"sword", 1000))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var t := 0
	var hit := 0
	var dmg := 0
	var block := 0
	var spins := 16000   # ブロックは出方のばらつきが大きいので多めに回す
	var res := [{}]
	g.turn_resolved.connect(func(r: Dictionary) -> void: res[0] = r)
	g.lottery = BonusLottery.new(g.lottery.rules.duplicate())
	g.lottery.rules.total_cap_ppm = 0
	g.aim_target = &"sword"   # 試算は、狙う役に刻印も付けている想定
	for i in spins:
		g.battle.enemy_hp = 1000000
		g.battle.enemy_block = 0
		g.battle.player_hp = 30
		g.battle.gem_stacks = 0
		g.battle.resonance_healed = 0
		g._next_role_percent = 0
		g._full_boards = 0
		g.bonus_flag = &""
		g.machine.lever_on(t)
		t += 900000 + rng.randi_range(0, 900000)
		for reel in 3:
			var model := g.machine.reels[reel]
			var pos := model.pos_mk_at(t)
			var best := 1 << 30
			for idx in 13:
				if g.machine.config.strips[reel].symbols[idx] in [&"sword", &"wild"]:   # ワイルドも狙う（D-128）
					best = mini(best, posmod(idx * 1000 - pos, 13000))
			# 次に来る剣の中心を基準に、0〜2000mk 手前で押す（足りなければ 1 周待つ）
			var d := best - rng.randi_range(0, 1999)
			if d < 0:
				d += 13000
			var v := model.cruise_speed()
			t += (d * 1000000 + v - 1) / v
			g.machine.stop_reel(reel, t)
			t += 100000 + rng.randi_range(0, 500000)
		t += 1000000
		g.machine.advance(t)
		t += 100000
		var r: Dictionary = res[0]
		if (r.wins as Array).any(func(w: Dictionary) -> bool: return w.symbol == &"sword"):
			hit += 1
		for e: Dictionary in r.player_events:
			if e.type == &"damage_enemy":
				dmg += e.amount
			if e.type == &"block":
				block += e.amount
	var p := float(hit) / spins
	_check(absf(p - want.roles[&"sword"]) < 0.03, "狙ったときの剣の成立率: 試算 %.3f / 実測 %.3f" % [want.roles[&"sword"], p])
	_check(absf(float(dmg) / spins / want.damage - 1.0) < 0.06, "1 回転のダメージ: 試算 %.2f / 実測 %.2f" % [want.damage, float(dmg) / spins])
	_check(absf(float(block) / spins / want.block - 1.0) < 0.12, "1 回転のブロック: 試算 %.2f / 実測 %.2f" % [want.block, float(block) / spins])


func _test_compare() -> void:
	var m := ReelCompare.reel_metrics(_roles("BB-S-B"), &"bolt", 28.0)
	_check(m.count == 3 and m.max_run == 3 and m.max_gap == 4 and m.percent_x10 == 500, "円環での連続と間隔 %s" % m)
	m = ReelCompare.reel_metrics(_roles("B----"), &"bolt", 28.0)
	_check(m.max_run == 1 and m.max_gap == 5, "1 枚なら間隔は 1 周")
	m = ReelCompare.reel_metrics(_roles("-----"), &"bolt", 28.0)
	_check(m.count == 0 and m.max_run == 0 and m.max_gap == 0, "0 枚")
	m = ReelCompare.reel_metrics(_roles("BBB"), &"bolt", 28.0)
	_check(m.max_run == 3 and m.max_gap == 1, "全部同じ")


func _test_session() -> void:
	var run := RunState.new()
	var g := _game(2, true)
	run.start(3, g)
	g.outside_battle = true
	run._pending_edit = {"op": &"add", "arg": &"bolt", "source": &"battle_reward", "label": "雷を足す"}
	var before := JSON.stringify(g.build.to_dict())
	var s := ReelEditSession.open(g, run.pending_reel_edit(), run)
	_check(s.remaining() == 1 and not s.is_changed(), "残り 1 回から始まる")
	_check(s.place({"reel": 1, "at": 19}).ok and s.remaining() == 0 and not s.place({"reel": 0, "at": 0}).ok, "1 か所置いたら使い切り")
	_check(JSON.stringify(g.build.to_dict()) == before, "確定するまで本物は変わらない")
	_check(s.undo() and s.remaining() == 1 and s.redo() and s.draft().length(1) == 22, "元に戻す・やり直す")
	s.undo()
	_check(s.place({"reel": 0, "at": 3}).ok and not s.can_redo(), "別の場所に置くと、やり直しは消える")
	_check(not s.commit().ok, "検査が済むまで確定できない")
	var t0 := Time.get_ticks_msec()
	while s.check_state() == &"checking" and Time.get_ticks_msec() - t0 < 60000:
		OS.delay_msec(20)
	_check(s.check_state() == &"ok" and s.commit().ok, "検査のあと確定できる")
	_check(g.build.length(0) == 22 and run.pending_reel_edit().is_empty(), "本物に反映し、改造待ちが消える")
	s.close()
	# 品と違う操作は受け付けない
	run._pending_edit = {"op": &"add", "arg": &"bolt", "source": &"event"}
	var ed := g.begin_reel_edit(&"event")
	ed.add(0, 0, &"wild")
	_check(not run.commit_reel_editor(g, ed).ok, "選んだ品と違う絵柄は確定できない")
	run._pending_edit = {"op": &"add", "arg": &"gem", "source": &"event"}
	ed = g.begin_reel_edit(&"event")
	ed.spread = false
	var twice: bool = ed.add(0, 0, &"gem").ok and ed.add(1, 0, &"gem").ok
	_check(twice and not run.commit_reel_editor(g, ed).ok, "2 回は確定できない")
	# 不正な配列（ボーナスが揃えられない）は検査で止まる
	var g2 := _game(2, true)
	g2.build_rules.bonus_editable = true
	var s2 := ReelEditSession.open(g2, {"op": &"free", "source": &"debug"})
	s2.place({"reel": 0, "index": 0}, &"remove")
	_check(g2.build.cell_at(0, 0).symbol_id == &"seven", "前提: 左 1 番は赤 7")
	s2.check_state()
	while s2.check_state() == &"checking":
		OS.delay_msec(20)
	_check(s2.check_state() == &"bad" and not s2.commit().ok and g2.build.length(0) == 21, "赤 7 が揃わなくなる配列は確定前に拒否 %s" % s2.problems())
	s2.close()


func _test_advisor() -> void:
	var g := _game()
	var s := ReelEditSession.open(g, {"op": &"add", "arg": &"bolt", "source": &"debug"})
	var svc := HitRateService.new()
	var a := PlacementAdvisor.new(s, svc)
	a.scan()
	_check(a.candidates.size() == 63, "全リールの全位置を調べる（%d）" % a.candidates.size())
	var t0 := Time.get_ticks_msec()
	while not a.simulate():
		svc.poll()
		OS.delay_msec(2)
	print("  別スレッドでの試算 63 か所: %d ms" % (Time.get_ticks_msec() - t0))
	var best := a.suggest(&"best")
	_check(best.size() == 3, "おすすめ 3 件")
	_check(best[0].diff.gained == [&"capacitor"], "いちばんのおすすめは蓄電回路の成立 %s" % [best.map(func(c: Dictionary) -> String: return a.place_text(c))])
	for c in best:
		_check(not (c.reasons as Array).is_empty(), "理由がある: " + a.place_text(c))
		print("  ", a.place_text(c), " ", int(c.score), " ", c.reasons.map(func(x: Dictionary) -> String: return x.text))
	var cl := a.suggest(&"cluster")
	_check(cl.size() == 3 and cl[0].after.max_run == 2, "集中配置は雷を隣り合わせる")
	var ev := a.suggest(&"even")
	var min_gap := 99
	for c in a.candidates:
		min_gap = mini(min_gap, c.after.max_gap)
	_check(ev[0].after.max_gap == min_gap, "均等配置は最大出現間隔が最小の場所")
	_check(a.find(1, 19).status == &"new", "金: 新規成立")
	_check(a.find(0, 2).status == &"plain", "白: 通常")
	# 成立済みの並びの間に入れると赤。成立と消失が同時なら両方
	_set_reels(g, ["SSSD-H7GBKWSBD-", "SBDHG-7K-SBDHG-", "SBDHG-7K-SBDHG-"])
	s = ReelEditSession.open(g, {"op": &"add", "arg": &"bolt", "source": &"debug"})
	a = PlacementAdvisor.new(s, svc)
	a.scan()
	var c1 := a.find(0, 1)
	_check(c1.status == &"new" and c1.status2 == &"lost" and c1.diff.gained == [&"magic_sword"] and c1.diff.lost == [&"sword_dance"], "剣の舞が消えて魔剣が成立（両方を表示） %s" % c1.diff)
	s = ReelEditSession.open(g, {"op": &"add", "arg": &"heart", "source": &"debug"})
	a = PlacementAdvisor.new(s, svc)
	a.scan()
	_check(a.find(0, 1).status == &"lost", "赤: 消失")
	g.build_rules.max_same_symbol = 1
	_check(a.evaluate({"reel": 0, "at": 0}).status == &"blocked", "灰: 上限で追加できない")
	svc.finish()


func _test_trial_isolated() -> void:
	var run := RunState.new()
	var g := _game(9)
	run.start(9, g)
	run._gain_relic(&"greed_crown")
	run._gain_relic(&"setting_key")
	g.outside_battle = true
	g.bonus_flag = &"bar"
	var snap := func() -> String:
		return JSON.stringify([run.to_dict(), g.rng.game.state, g.rng.effect.state, g.rng.announce.state, g.rng.fx.state, g.battle.player_hp, g.battle.enemy_hp,
			g.battle.player_block, g.battle.gem_stacks, g.battle.turn, g.bonus_flag, g.pity_count, g.after_bonus_left, g.free_spins, g.spins_left, g.phase,
			g.battle_log, g.rush.hud_snapshot(), g.machine.state, g.machine.result_indices(), g.machine.input_log.size(), g.machine.config.strips.map(func(x: ReelStrip) -> Array: return x.symbols),
			g.synergy_state.counts, g.battle_mods.role_power_bonus, g.setting.value()])
	var before: String = snap.call()
	var b := g.build.copy()
	b.reels[1].insert(19, b.new_cell(&"bolt"))
	var t := TrialPlay.create(g, b, 77)
	_check(t.game.bonus_flag == &"" and t.game.synergy_state.counts.has(&"capacitor"), "仮の配列で始まり、本番のフラグは写さない")
	_check(t.game.battle_mods.role_power_bonus == g.battle_mods.role_power_bonus and t.game.setting.value() == g.setting.value(), "レリックと設定は同じ条件")
	var now := 0
	for i in 400:
		if not t.lever(now):
			_check(false, "試し打ちが止まる（%d 回転目 phase %d）" % [i, t.game.phase])
			break
		for reel in 3:
			t.stop(reel, now + 900000 + reel * 137000 + i * 911)
		t.advance(now + 4000000)
		now += 5000000
	_check(t.totals.spins == 400 and t.totals.damage > 0 and t.totals.stops == 1200, "400 回転できる %s" % t.totals)
	_check(snap.call() == before, "試し打ちで、本番のラン・乱数・フラグ・リールが 1 つも変わらない")


func _test_progress() -> void:
	var g := _game(3)
	_set_reels(g, ["SB-SHDG7KSBDHG-", "SBDHG-7K-SBDHG-", "SBDHG-7K-SBDHG-"])
	var strips := g.build.role_strips()
	var rows := SynergyProgress.list(strips, g.synergies, g.synergy_state)
	_check(rows.size() == g.synergies.list.size(), "図鑑に全シナジーが並ぶ")
	var phase := 0   # 0 = あと 1 枚、1 = 発動中、2 = 残り。戻らないこと
	var ordered := true
	for r in rows:
		var p := 0 if r.missing.size() == 1 else (1 if r.stacks > 0 else 2)
		ordered = ordered and p >= phase
		phase = p
	_check(ordered and rows[0].missing.size() == 1, "「あと 1 枚」が先に並ぶ")
	# 案内した場所に実際に足すと、そのとおり成立する
	var tried := 0
	for r in rows:
		if r.missing.size() != 1:
			continue
		for place in SynergyProgress.goal_places(strips, r.data):
			if not place.completes:
				continue
			var syms: Array[StringName] = strips[place.reel].symbols.duplicate()
			syms.insert(place.at, place.symbol)
			tried += 1
			if SynergyDetector.find(syms, r.data).is_empty():
				_check(false, "%s は案内した場所で成立しない %s" % [r.data.id, place])
				return
	_check(tried > 0, "案内した %d か所すべてで成立する" % tried)


func _test_step_scan() -> void:
	var g := _game(3)
	var svc := HitRateService.new()
	var s := ReelEditSession.open(g, {"op": &"add", "arg": &"bolt", "source": &"debug"})
	var whole := PlacementAdvisor.new(s, svc)
	whole.scan()
	whole.simulate(true)
	var parts := PlacementAdvisor.new(s, svc)
	parts.begin_scan()
	while parts.scanning():
		parts.step_scan(5)
	parts.simulate(true)
	var key := func(a: PlacementAdvisor) -> Array:
		return a.suggest().map(func(c: Dictionary) -> String: return a.place_text(c))
	_check(key.call(whole) == key.call(parts) and key.call(whole).size() == 3, "分けて数えても、おすすめは同じ %s" % [key.call(parts)])
	svc.finish()


func _test_enchant_advice() -> void:
	var g := _game(3)
	var svc := HitRateService.new()
	var a := PlacementAdvisor.new(ReelEditSession.open(g, {"op": &"enchant", "arg": &"blood", "source": &"debug"}), svc)
	a.scan()
	a.simulate(true)
	var idle := a.candidates.filter(func(c: Dictionary) -> bool: return c.role in [&"blank", &"shield", &"heart"] and c.status == &"boost")
	_check(idle.is_empty(), "攻撃しない絵柄への血の刻印は「強まる」にしない")
	var roles := a.suggest().map(func(c: Dictionary) -> StringName: return c.role)
	_check(roles.all(func(r: StringName) -> bool: return r in PlacementAdvisor.ATTACK_ROLES or r == &"wild") and roles.size() == 3, "おすすめは効果の出る絵柄だけ %s" % [roles])
	svc.finish()

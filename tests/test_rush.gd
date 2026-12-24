extends SceneTree
## RUSH・設定・SECOND WIND の自動テスト（描画なし）。
## 使い方: godot --headless --path . -s tests/test_rush.gd

var _fail := 0
var _count := 0


func _initialize() -> void:
	_test_data()
	_test_setting()
	_test_entry_and_continue()
	_test_stock_and_rank()
	_test_second_wind()
	_test_relics()
	_test_safety()
	_test_phase()
	_test_slot_game()
	_test_termination()
	print("%d checks, %d failed" % [_count, _fail])
	quit(1 if _fail > 0 else 0)


func _check(cond: bool, what: String) -> void:
	_count += 1
	if not cond:
		_fail += 1
		printerr("FAIL: ", what)


## 継続率をすべて bp にした規則（ストック・SECOND WIND は既定のまま）。
func _rules(bp: int = 7000) -> RushRules:
	var r := RushRules.new()
	r.continue_bp_table = [PackedInt32Array([bp, bp, bp, bp, bp, bp]), PackedInt32Array([bp, bp, bp, bp, bp, bp]), PackedInt32Array([bp, bp, bp, bp, bp, bp])]
	r.continue_bp_cap = 10000
	return r


func _ctrl(r: RushRules, relics: Array = []) -> RushController:
	var mods := RushModifiers.new()
	for id: String in relics:
		mods.add_relic(load("res://data/relics/rush/%s.tres" % id))
	return RushController.new(r, MachineSetting.new(r), mods)


func _types(events: Array[Dictionary]) -> Array:
	var out := []
	for e in events:
		out.append(e.type)
	return out


func _rng() -> RandomNumberGenerator:
	var g := RandomNumberGenerator.new()
	g.seed = 42
	return g


func _test_data() -> void:
	var r: RushRules = load("res://data/rush_rules.tres")
	_check(r != null and r.rank_count() == 3, "RUSH の規則を外部データから読める（3 ランク）")
	_check(r.rank_attack_percent == PackedInt32Array([200, 300, 500]), "攻撃倍率 2 / 3 / 5 倍")
	var ok := true
	for s in range(1, 7):
		ok = ok and r.continue_bp(0, s) == 6900 + s * 100 and r.continue_bp(1, s) == 8400 + s * 100 and r.continue_bp(2, s) == 8900 + s * 100
	_check(ok, "設定 1〜6 の継続率が仕様の表どおり")
	_check(r.continue_bp(0, 99) == 7500 and r.continue_bp(9, 1) == 9000, "範囲外の設定・ランクは端に寄せる")
	_check(r.stock_max == 5 and r.second_wind_spins == 3 and r.second_wind_return_bp == 1000, "ストック上限 5、SECOND WIND 3 回転 10%")
	var names := ["setting_key", "golden_board", "ura_mode", "heaven_door", "embers", "indomitable", "rebirth_feather", "miracle_wind", "endless_festival", "thunder_blessing"]
	var loaded := 0
	for n: String in names:
		var relic: RushRelicData = load("res://data/relics/rush/%s.tres" % n)
		if relic != null and relic.id == StringName(n) and relic.display_name != "":
			loaded += 1
	_check(loaded == 10, "専用レリック 10 種を外部データから読める")


func _test_setting() -> void:
	var r := RushRules.new()
	var s := MachineSetting.new(r)
	_check(s.value() == 1, "ラン開始時は設定 1")
	var ev := s.change(1, &"relic")
	_check(s.value() == 2 and ev.size() == 1 and ev[0].type == &"setting_changed" and ev[0].source == &"relic", "設定 +1（出どころ付き）")
	ev = s.change(10, &"shop")
	_check(s.value() == 6 and _types(ev) == [&"setting_changed", &"setting_max_reached"], "上限 6 で止まり、初到達を知らせる")
	s.change(-1, &"event")
	ev = s.change(1, &"boss_reward")
	_check(not _types(ev).has(&"setting_max_reached"), "最大への到達は初回だけ知らせる")
	s.change(-10, &"board")
	_check(s.value() == 1, "下限 1 で止まる")
	s.set_fixed(1, &"relic")
	s.change(3, &"relic")
	_check(s.value() == 1, "固定中は増減しても変わらない")
	s.set_fixed(0, &"relic")
	_check(s.value() == 4, "固定を外すと積み上げた値に戻る")
	s.reset()
	_check(s.value() == 1 and not s.reached_max and s.history.is_empty(), "ラン終了でリセット")


func _test_entry_and_continue() -> void:
	var r := _rules(10000)
	var c := _ctrl(r)
	_check(c.entry_rank_for([&"sword", &"seven"]) == 0 and c.entry_rank_for([&"sword"]) == -1, "赤 7 で JACKPOT RUSH に突入する")
	var ev := c.enter(0, &"symbol")
	_check(c.is_active() and ev[0].type == &"rush_enter" and c.spin_attack_percent() == 200, "突入すると攻撃倍率 2 倍")
	c.state.stock = 2
	var rng := _rng()
	for i in 20:
		c.on_spin_end([], 10, rng)
	_check(c.state.chain == 20 and c.state.stock == 2 and c.state.total_damage == 200, "継続抽選に成功したらストックを使わない")
	# 継続率 0%: 最低保証 1 回転 → 1 回転目の終わりに抽選 → ストックで復活
	var r0 := _rules(0)
	var c0 := _ctrl(r0)
	c0.enter(0, &"symbol")
	c0.state.stock = 1
	ev = c0.on_spin_end([], 0, rng)
	_check(_types(ev) == [&"rush_spin_end", &"continue_roll", &"stock_consume"] and c0.state.stock == 0 and c0.is_active(), "失敗したらストックを 1 個使って続行")
	ev = c0.on_spin_end([], 0, rng)
	_check(_types(ev).has(&"second_wind_start") and c0.mode() == RushState.Mode.SECOND_WIND, "ストックが無ければ SECOND WIND")
	# 最低保証 2 回転: 1 回転目は抽選せず続行
	var r2 := _rules(0)
	r2.min_guaranteed_spins = 2
	var c2 := _ctrl(r2)
	c2.enter(0, &"symbol")
	ev = c2.on_spin_end([], 0, rng)
	_check(c2.mode() == RushState.Mode.RUSH and ev[1].guaranteed, "最低保証の回転は継続抽選に負けない")
	# 継続率は設定とランクで変わる
	var real: RushRules = load("res://data/rush_rules.tres")
	var c3 := _ctrl(real)
	c3.enter(1, &"test")
	_check(c3.continue_bp() == 8500, "HEAVEN'S GATE・設定 1 は 85%")
	c3.setting.change(5, &"debug")
	_check(c3.continue_bp() == 9000 and c3.hud_snapshot().continue_bp == 9000, "設定 6 で 90%（HUD にも出る）")


func _test_stock_and_rank() -> void:
	var r := _rules(10000)
	var c := _ctrl(r)
	var rng := _rng()
	c.enter(0, &"symbol")
	c.on_spin_end([&"bar"], 0, rng)
	_check(c.state.stock == 1, "BAR でストック +1")
	c.on_spin_end([&"seven"], 0, rng)
	_check(c.state.stock == 3, "赤 777 でストック +2")
	var ev := c.on_spin_end([&"seven", &"bar"], 0, rng)
	var overflow := 0
	for e in ev:
		if e.type == &"stock_gain":
			overflow += e.overflow
	_check(c.state.stock == 5 and overflow == 1 and c.state.stock_lost_to_cap == 1, "ストック上限 5、超えたぶんは捨てて記録")
	c.on_spin_end([&"rainbow_seven"], 0, rng)
	_check(c.state.rank == 1 and c.spin_attack_percent() == 300, "虹 777 で HEAVEN'S GATE に昇格（3 倍）")
	c.on_spin_end([&"rainbow_seven"], 0, rng)
	_check(c.state.rank == 2 and c.spin_attack_percent() == 500 and c.state.max_rank == 2, "さらに GOD'S DOMAIN（5 倍）")
	c.state.stock = 0
	ev = c.on_spin_end([&"rainbow_seven"], 0, rng)
	_check(c.state.rank == 2 and c.state.stock == 0 and c.state.stock_fraction == 45, "最上位での虹 777 はストック +3 × 15%（端数 0.45 を積み立て）")
	# U-411・U-415: ランク別のストック倍率（100% / 35% / 15%）。端数は積み立てて期待値どおり
	for rank in 3:
		var cr := _ctrl(_rules(10000))
		cr.enter(rank, &"debug")
		for i in 4:
			cr.on_spin_end([&"seven"], 0, rng)   # 赤 7 = ストック 2
		var want: int = [5, 2, 1][rank]   # 8 × 100% は上限 5、8 × 35% = 2.8、8 × 15% = 1.2（端数は積み立て）
		_check(cr.state.stock == want, "ランク %d: 赤 7 を 4 回でストック %d（%d）" % [rank, want, cr.state.stock])
	var rc := _rules(10000)
	rc.stock_cut_attack_percent = 10
	var cc := _ctrl(rc)
	cc.enter(2, &"debug")
	cc.on_spin_end([&"seven"], 0, rng)   # 2 × 85% = 1.7 個ぶんを減らす → 攻撃 +17%
	_check(cc.state.cut_attack_percent == 17 and cc.spin_attack_percent() == 517, "減らしたストックを攻撃倍率へ振り替え（%d）" % cc.spin_attack_percent())
	# 処理順: ストック獲得 → 継続抽選
	var r0 := _rules(0)
	r0.second_wind_enabled = false
	var c0 := _ctrl(r0)
	c0.enter(0, &"symbol")
	ev = c0.on_spin_end([&"bar"], 0, rng)
	_check(_types(ev) == [&"rush_spin_end", &"stock_gain", &"continue_roll", &"stock_consume"] and c0.is_active(), "その回転で得たストックで、その回転の失敗を救える")
	ev = c0.on_spin_end([], 0, rng)
	_check(_types(ev).back() == &"rush_end" and ev.back().reason == &"lost", "ストックも SECOND WIND も無ければ終了")


func _test_second_wind() -> void:
	var rng := _rng()
	var r := _rules(0)
	r.second_wind_return_bp = 0
	var c := _ctrl(r)
	c.enter(1, &"symbol")
	c.on_spin_end([], 0, rng)
	_check(c.mode() == RushState.Mode.SECOND_WIND and c.state.second_wind_left == 3 and c.spin_attack_percent() == 100, "SECOND WIND は 3 回転、攻撃倍率は通常に戻る")
	var snap := c.hud_snapshot()
	_check(snap.rush_name == "SECOND WIND" and snap.second_wind_left == 3 and not snap.second_wind_available, "HUD: 残り回転数と使用済み")
	c.on_spin_end([&"bar", &"rainbow_seven"], 5, rng)
	_check(c.state.stock == 0 and c.state.rank == 1, "SECOND WIND 中の役はストック・昇格にならない（暫定）")
	c.on_spin_end([], 5, rng)
	var ev := c.on_spin_end([], 5, rng)
	_check(not c.is_active() and ev.back().reason == &"second_wind_failed" and c.state.second_wind_spins == 3 and c.state.total_damage == 15, "3 回転とも外れたら通常戦闘へ")
	# 復帰: 直前のランクへ、使用済みは残る
	var r2 := _rules(0)
	r2.second_wind_return_bp = 10000
	var c2 := _ctrl(r2)
	c2.enter(2, &"symbol")
	c2.on_spin_end([], 0, rng)
	ev = c2.on_spin_end([], 0, rng)
	_check(c2.mode() == RushState.Mode.RUSH and c2.state.rank == 2 and _types(ev).has(&"second_wind_return"), "成功したら直前のランクへ復帰")
	_check(not c2.second_wind_available(), "復帰後も使用済み")
	ev = c2.on_spin_end([], 0, rng)
	_check(not c2.is_active() and ev.back().reason == &"lost", "2 度目の失敗では SECOND WIND は起きない")
	# 昇格しても使用済みは残る
	var c3 := _ctrl(r2)
	c3.enter(0, &"symbol")
	c3.on_spin_end([], 0, rng)
	c3.on_spin_end([], 0, rng)
	c3.on_spin_end([&"rainbow_seven"], 0, rng)
	_check(c3.state.rank == 1 and not c3.second_wind_available(), "昇格しても使用済みのまま")
	# 確率の実測（10 万回、10% × 3 回転 ≒ 27.1%）
	var real: RushRules = load("res://data/rush_rules.tres")
	var back := 0
	var n := 100000
	var g := RandomNumberGenerator.new()
	g.seed = 7
	for i in n:
		var cc := _ctrl(real)
		cc.record_events = false
		cc.state.mode = RushState.Mode.SECOND_WIND
		cc.state.second_wind_left = 3
		while cc.mode() == RushState.Mode.SECOND_WIND:
			cc.on_spin_end([], 0, g)
		if cc.is_active():
			back += 1
	_check(absi(back * 1000 / n - 271) <= 5, "3 回転での復帰率が約 27.1%%（実測 %d.%d%%）" % [back * 100 / n, back * 1000 / n % 10])


func _test_relics() -> void:
	var rng := _rng()
	var r := _rules(0)
	r.second_wind_return_bp = 0
	var c := _ctrl(r, ["embers"])
	c.enter(0, &"symbol")
	c.on_spin_end([], 0, rng)
	_check(c.state.second_wind_left == 4, "残り火: SECOND WIND 4 回転")
	var r1 := _rules(0)
	var c1 := _ctrl(r1, ["indomitable"])
	c1.enter(0, &"symbol")
	c1.on_spin_end([], 0, rng)
	var last_bp := 0
	var first_bp := 0
	while c1.mode() == RushState.Mode.SECOND_WIND:
		for e in c1.on_spin_end([], 0, rng):
			if e.type == &"second_wind_spin":
				if e.last:
					last_bp = e.bp
				elif first_bp == 0:
					first_bp = e.bp
		if c1.mode() == RushState.Mode.RUSH:
			break
	_check(first_bp == 1000 and (last_bp == 2000 or last_bp == 0), "不屈の魂: 最終回転だけ 20%")
	var r2 := _rules(0)
	r2.second_wind_return_bp = 10000
	var c2 := _ctrl(r2, ["rebirth_feather", "miracle_wind"])
	c2.enter(0, &"symbol")
	c2.on_spin_end([], 0, rng)
	c2.on_spin_end([], 0, rng)
	_check(c2.state.stock == 1 and c2.state.rank == 1, "転生の羽 +1 ストック、奇跡の風で昇格")
	var c3 := _ctrl(_rules(), ["endless_festival"])
	c3.enter(0, &"symbol")
	_check(c3.state.stock == 1, "終わらぬ祭典: 突入時ストック +1")
	var r4 := _rules(10000)
	var c4 := _ctrl(r4)
	var thunder: RushRelicData = load("res://data/relics/rush/thunder_blessing.tres")
	c4.mods.add_stock_trigger(&"bolt", 10000, 1, &"test")   # 装備・セット効果からの追加も同じ入口
	c4.mods.add_relic(thunder)
	c4.enter(0, &"symbol")
	c4.on_spin_end([&"bolt"], 0, rng)
	_check(c4.state.stock >= 1 and c4.state.stock <= 2, "雷鳴の祝福・追加条件: 雷でストック")
	var c5 := _ctrl(_rules(), ["ura_mode"])
	c5.setting.set_fixed(c5.mods.setting_fixed, &"relic")
	c5.setting.change(3, &"shop")
	c5.enter(1, &"symbol")
	_check(c5.setting.value() == 1 and c5.spin_attack_percent() == 450, "裏モード: 設定 1 固定、攻撃倍率 1.5 倍（3 倍 → 4.5 倍）")
	# SlotGame 経由: 黄金の基板・設定師の鍵・天国への扉
	var g := _game(1)
	g.add_rush_relic(load("res://data/relics/rush/golden_board.tres"))
	_check(g.setting.value() == 3 and g.battle.player_max_hp == 48 and g.battle.player_hp == 48, "黄金の基板: 設定 +2、最大 HP 20% 低下")
	g.add_rush_relic(load("res://data/relics/rush/heaven_door.tres"))
	g.add_rush_relic(load("res://data/relics/rush/setting_key.tres"))
	_check(g.setting.value() == 4 and not g.rush.is_active(), "設定師の鍵: 設定 +1")
	var ev := g.change_setting(2, &"boss_reward")
	_check(g.setting.value() == 6 and g.rush.is_active() and g.rush.state.rank == 1 and _types(ev).has(&"heaven_door"), "天国への扉: 設定 6 初到達で HEAVEN'S GATE")
	g.rush.force_end(&"test")
	g.change_setting(-1, &"event")
	g.change_setting(1, &"event")
	_check(not g.rush.is_active(), "天国への扉は初到達のときだけ")
	g.start_run()
	_check(g.setting.value() == 1 and g.battle.player_max_hp == 60 and g.rush_mods.relic_ids.is_empty(), "ラン開始で設定とレリック効果がリセット")


func _test_safety() -> void:
	var r := _rules(10000)
	r.max_spins_per_rush = 50
	var c := _ctrl(r)
	var rng := _rng()
	c.enter(0, &"symbol")
	var last: Array[Dictionary] = []
	var n := 0
	while c.is_active() and n < 1000:
		last = c.on_spin_end([], 0, rng)
		n += 1
	_check(n == 50 and last.back().reason == &"safety_cap", "継続率 100% でも 1 回の RUSH は上限回転で終わる")
	var r2 := RushRules.new()
	var c2 := _ctrl(r2)
	c2.mods.continue_bonus_bp = 5000
	c2.enter(2, &"symbol")
	c2.setting.change(5, &"debug")
	_check(c2.continue_bp() == r2.continue_bp_cap, "継続率の加算は上限 98% で止まる")


func _test_phase() -> void:
	var p := RushPhase.new(3)
	p.begin([0, 1])
	for i in 3:
		p.record_spin(0)
	_check(not p.can_spin(0, true) and p.can_spin(1, true), "1 フェーズの消化上限")
	_check(not p.can_spin(1, false), "RUSH 中でなければ回せない")
	_check(not p.finish_if_done({0: true, 1: true}), "まだ回せる人がいればフェーズは続く")
	_check(p.finish_if_done({0: true, 1: false}) and not p.is_open(), "全員が上限か終了でフェーズを閉じる")
	var u := RushPhase.new(0)
	u.begin([0])
	for i in 1000:
		u.record_spin(0)
	_check(u.can_spin(0, true), "上限 0 は無制限")


func _game(seed_value: int, r: RushRules = null) -> SlotGame:
	var m := SlotMachine.new(load("res://data/slot_config.tres"))
	var g := SlotGame.new(m, load("res://data/game_rules.tres"), RngService.new(seed_value), r if r != null else load("res://data/rush_rules.tres"))
	m.slip_provider = g.provide_slip
	return g


## 1 回転ぶん操作して、結果を返す。v で押す時刻をずらす。
func _spin(g: SlotGame, t: int, v: int = 0, aim: StringName = &"") -> Array:
	var out: Array = [{}]
	var cb := func(res: Dictionary) -> void: out[0] = res
	var enemy := func(_ev: Array) -> void: out[0]["enemy_acted"] = true
	g.turn_resolved.connect(cb)
	g.enemy_turn_resolved.connect(enemy)
	g.machine.lever_on(t)
	t += 800000 + (v * 37123) % 400000
	for reel in [0, 1, 2]:
		if aim != &"":
			t = _aim(g, reel, t, aim)
		g.machine.stop_reel(reel, t)
		t += 150000 + (v * 7919 + reel * 1237) % 90000
	t += 500000
	g.machine.advance(t)
	g.turn_resolved.disconnect(cb)
	g.enemy_turn_resolved.disconnect(enemy)
	return [out[0], t + 100000]


func _test_slot_game() -> void:
	# RUSH 中は敵が行動しない。攻撃倍率がダメージに掛かる。
	var g := _game(3, _rules(10000))
	var rushes: Array = []
	g.rush_event.connect(func(e: Dictionary) -> void: rushes.append(e.type))
	var t := 0
	g.rush_phase.begin([0])
	g.rush.enter(0, &"debug")
	var hp := g.battle.player_hp
	var acted := false
	var mode_ok := true
	for i in 6:
		var out := _spin(g, t)
		t = out[1]
		var res: Dictionary = out[0]
		acted = acted or res.enemy_acted
		mode_ok = mode_ok and res.spin_mode == RushState.Mode.RUSH and res.attack_percent == 200
	_check(not acted and g.battle.player_hp == hp and g.battle.turn == 1 and g.spins_left == g.rules.spins_per_turn,
		"RUSH 中は敵の通常行動が止まり、通常の残りスピンも減らない（ターン %d、残り %d）" % [g.battle.turn, g.spins_left])
	_check(mode_ok and g.rush.state.chain == 6 and rushes.has(&"rush_spin_end"), "RUSH 回転として数え、シグナルで出来事を流す")
	# 消化上限で区切ると、敵が動いて RUSH は次ターンへ繰り越す
	var rc := _rules(10000)
	rc.spins_per_phase_solo = 2
	var g2 := _game(3, rc)
	g2.rush_phase.begin([0])
	g2.rush.enter(0, &"debug")
	var log := []
	for i in 5:
		var out := _spin(g2, t)
		t = out[1]
		log.append(out[0].enemy_acted)
	_check(log == [false, true, false, true, false] and g2.rush.is_active(), "1 フェーズ 2 回転で区切り、敵の行動のあと繰り越す")
	# RUSH が終わった回転のあとは敵が動く
	var r0 := _rules(0)
	r0.second_wind_enabled = false
	var g3 := _game(3, r0)
	g3.rush_phase.begin([0])
	g3.rush.enter(0, &"debug")
	var out3 := _spin(g3, t)
	t = out3[1]
	var after := [out3[0].get("enemy_acted", false)]
	for i in g3.rules.spins_per_turn:
		var o := _spin(g3, t)
		t = o[1]
		after.append(o[0].get("enemy_acted", false))
	_check(not g3.rush.is_active() and out3[0].rush.active == false and after == [false, false, false, true],
		"RUSH が終わったら残りの通常スピンを使い切ってから敵が行動する（%s）" % str(after))
	# 戦闘の決着で RUSH を終える
	var g4 := _game(3, _rules(10000))
	g4.rush_phase.begin([0])
	g4.rush.enter(2, &"debug")
	g4.battle.enemy_hp = 1
	var t4 := t
	for i in 30:
		if not g4.can_play():
			break
		var out4 := _spin(g4, t4)
		t4 = out4[1]
	_check(g4.battle.outcome == Battle.Outcome.WIN and not g4.rush.is_active(), "戦闘が終わったら RUSH も終わる")
	var a := _play_log(77)
	_check(a.contains("rush_enter") and a.contains("|1|"), "赤 7 の成立で RUSH に突入し、RUSH 回転が回る")
	_check(a == _play_log(77), "RUSH を含めても同じシード・同じ操作なら完全に一致する")


## 押す時刻を 1 ミリ秒ずつ進め、リール制御のあとで絵柄 aim が窓に見える時刻を探す（目押しの代わり）。
func _aim(g: SlotGame, reel: int, t: int, aim: StringName) -> int:
	var model := g.machine.reels[reel]
	var strip: ReelStrip = g.machine.config.strips[reel]
	for k in 2000:
		var tt := t + k * 1000
		var pos := model.pos_mk_at(tt)
		var base := posmod((pos + ReelModel.MK - 1) / ReelModel.MK, model.strip_len)
		var target := base + g.provide_slip(reel, pos, base)
		for row in [-1, 0, 1]:
			if strip.symbol_at(target - row) == aim:
				return tt
	return t


## 赤 7 を毎回強制して突入させ、経過を文字列にする（再現性の確認用）。
func _play_log(seed_value: int) -> String:
	var g := _game(seed_value)
	g.battle.player_hp = 100000   # 長く回すために倒れないようにする
	g.battle.player_max_hp = 100000
	g.battle.enemy_hp = 100000
	var lines := PackedStringArray()
	var t := 0
	for i in 60:
		if not g.can_play():
			break
		g.force_jackpot = true
		var out := _spin(g, t, i, &"seven")
		t = out[1]
		var res: Dictionary = out[0]
		lines.append("%s|%d|%s|%d|%d" % [str(res.wins), res.spin_mode, str(_types(res.rush_events)), g.battle.enemy_hp, g.battle.player_hp])
	return "\n".join(lines)


## どんなレリックの組み合わせ・設定でも RUSH が必ず終わること（最悪ケースの役が毎回出ても上限で止まる）。
func _test_termination() -> void:
	var r: RushRules = load("res://data/rush_rules.tres")
	var all := ["setting_key", "golden_board", "heaven_door", "embers", "indomitable", "rebirth_feather", "miracle_wind", "endless_festival", "thunder_blessing"]
	var rng := _rng()
	var worst := 0
	for k in 200:
		var c := _ctrl(r, all)
		c.record_events = false
		c.setting.change(5, &"debug")
		c.enter(2, &"symbol")
		var n := 0
		while c.is_active() and n < 10000:
			c.on_spin_end([&"rainbow_seven", &"seven", &"bar", &"bolt"] if k % 2 == 0 else [], 0, rng)
			n += 1
		worst = maxi(worst, n)
	_check(worst <= r.max_spins_per_rush + 10, "全レリック・設定 6・毎回上乗せでも上限内で終わる（最長 %d 回転）" % worst)

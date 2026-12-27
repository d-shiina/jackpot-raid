extends SceneTree
## 回転速度の設定・入力の補正・判定の幅・ずれの表示・入力を受け取る時刻の自動テスト（描画なし）。
## 使い方: godot --headless --path . -s tests/test_aim.gd
## 仕様: docs/AIM_TUNING.md

var _fail := 0
var _count := 0


func _initialize() -> void:
	_test_modes()
	_test_next_spin_only()
	_test_modifiers()
	_test_same_reward()
	_test_offset()
	_test_wild_press()
	_test_widths()
	_test_chain()
	_test_path()
	_test_free_never_all_perfect()
	_test_texts()
	_test_passed()
	_test_frames()
	_test_practice()
	print("%d checks, %d failed" % [_count, _fail])
	quit(1 if _fail > 0 else 0)


func _check(cond: bool, what: String) -> void:
	_count += 1
	if not cond:
		_fail += 1
		printerr("FAIL: ", what)


func _game(speed: float = 0.0, seed_value: int = 1) -> SlotGame:
	var m := SlotMachine.new(load("res://data/slot_config.tres"))
	m.base_koma_per_sec = speed
	var g := SlotGame.new(m, load("res://data/game_rules.tres"), RngService.new(seed_value), load("res://data/rush_rules.tres"),
		load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	_heal(g)
	return g


func _heal(g: SlotGame) -> void:
	g.battle.player_max_hp = 1000000
	g.battle.player_hp = 1000000
	g.battle.enemy_hp = 1000000


## 時刻 t より後で、リール reel の位置が symbol の中心から err_ms（+ = 遅い）ずれる最初の時刻。
func _press_time(g: SlotGame, reel: int, t: int, symbol: StringName, err_ms: float) -> int:
	var m := g.machine.reels[reel]
	var strip: ReelStrip = g.machine.config.strips[reel]
	var span := strip.length() * ReelModel.MK
	var from := t + 150000
	var best := span
	for i in strip.length():
		if strip.symbols[i] == symbol:
			best = mini(best, posmod(i * ReelModel.MK - m.pos_mk_at(from), span))
	return from + best * 1000000 / m.cruise_speed() + roundi(err_ms * 1000.0)


## 1 回転して、3 リールの評価の情報を返す。
func _spin(g: SlotGame, t: Array, symbol: StringName, err_ms: float) -> Array:
	var aims := []
	var cb := func(a: Dictionary) -> void: aims.append(a)
	g.reel_aimed.connect(cb)
	_heal(g)
	_check(g.machine.lever_on(t[0]), "レバーオン")
	t[0] += 1000000
	for r in 3:
		t[0] = _press_time(g, r, t[0], symbol, err_ms)
		g.machine.stop_reel(r, t[0])
	t[0] += 2000000
	g.machine.advance(t[0])
	g.reel_aimed.disconnect(cb)
	return aims


func _test_modes() -> void:
	_check(SlotConfig.SPEED_MODES == ([14.0, 18.0, 22.0, 28.0] as Array[float]) and SlotConfig.SPEED_MODES[SlotConfig.SPEED_DEFAULT] == 18.0, "4 つの速さ、標準は 18")
	_check(SlotMachine.new(load("res://data/slot_config.tres")).koma_per_sec() == 18.0, "選んでいなければ 18 コマ/秒")
	for speed in SlotConfig.SPEED_MODES:
		var g := _game(speed)
		g.machine.lever_on(0)
		g.machine.advance(2000000)
		var m := g.machine.reels[0]
		var lap := 21 * 1000000.0 / speed
		_check(m.velocity_at(2000000) == int(speed * 1000), "%d コマ/秒で回る" % speed)
		# 位置の実測: 1 周の時間で同じ位置へ戻る
		_check(absi(m.pos_mk_at(2000000 + int(lap)) - m.pos_mk_at(2000000)) <= 1, "%d コマ/秒の 1 周は %.2f 秒" % [speed, lap / 1e6])


func _test_next_spin_only() -> void:
	var g := _game(18.0)
	g.machine.lever_on(0)
	g.machine.advance(1500000)
	var m := g.machine.reels[1]
	var before := m.pos_mk_at(1500000)
	g.machine.base_koma_per_sec = 28.0
	_check(m.pos_mk_at(1500000) == before and m.cruise_speed() == 18000, "回転中に変えても、位置も速度も飛ばない")
	_check(m.pos_mk_at(1600000) - before == 1800 or m.pos_mk_at(1600000) < before, "そのまま 18 コマ/秒で進む")
	for r in 3:
		g.machine.stop_reel(r, 1700000)
	g.machine.advance(4000000)
	g.machine.lever_on(4000000)
	_check(g.machine.reels[1].cruise_speed() == 28000, "次の回転から 28 コマ/秒")


## 減速・加速は、選んだ速さに対する割合で掛かる。
func _test_modifiers() -> void:
	for speed in SlotConfig.SPEED_MODES:
		var g := _game(speed)
		g.gauge.mana = g.gauge.rules.gauge_max
		_check(g.release_fate(), "運命解放")
		g.machine.lever_on(0)
		_check(g.machine.reels[0].cruise_speed() == int(speed * 1000) * 70 / 100, "%d コマ/秒 × 運命解放 70%%" % speed)
		var h := _game(speed)
		h.machine.next_speed_percent = PackedInt32Array([60, 125, 100])
		h.machine.lever_on(0)
		h.machine.advance(2000000)
		_check(h.machine.reels[0].cruise_speed() == int(speed * 1000) * 60 / 100 and h.machine.reels[1].cruise_speed() == int(speed * 1000) * 125 / 100, "減速 60%・敵の加速 125%")
		var at := h.machine.reels[2].pos_mk_at(2000000)
		h.machine.set_reel_speed_percent(2, 2000000, 25)
		_check(h.machine.reels[2].cruise_speed() == int(speed * 1000) / 4 and h.machine.reels[2].pos_mk_at(2000000) == at, "回転中の減速も基準の速さに掛かり、位置は飛ばない")


## 同じ位置で押せば、速さが違っても、抽選・停止位置・役・効果・報酬が同じ（低速の不利も有利もない）。
func _test_same_reward() -> void:
	var logs := []
	for speed in SlotConfig.SPEED_MODES:
		var g := _game(speed, 42)
		g.aim_target = &"sword"
		var rows := []
		g.turn_resolved.connect(func(res: Dictionary) -> void: rows.append([g.machine.result_indices(), res.wins, res.bonus, res.grade_percent, res.player_events]))
		var t := 0
		var rng := RandomNumberGenerator.new()
		rng.seed = 3
		for i in 200:
			_heal(g)
			if i % 25 == 0:
				g.force_jackpot = true
			g.machine.lever_on(t)
			t += 2000000
			for r in 3:
				# 目的の位置（評価の境目を避けた、中心から 300mk 過ぎ）で押す
				var m := g.machine.reels[r]
				var want := rng.randi_range(0, 20) * 1000 + 300
				t += posmod(want - m.pos_mk_at(t), 21000) * 1000000 / m.cruise_speed()
				g.machine.stop_reel(r, t)
				t += 2000000   # 滑りが終わってから次を押す
			t += 1000000
			g.machine.advance(t)
			t += 100000
		logs.append(rows)
	_check(logs[0].size() == 200 and logs.count(logs[0]) == 4, "4 つの速さで 200 回転の結果がすべて同じ")


func _test_offset() -> void:
	for speed in SlotConfig.SPEED_MODES:
		var g := _game(speed)
		g.aim_target = &"seven"
		var t := [0]
		var late := _spin(g, t, &"seven", 40.0)
		_check(late.all(func(a: Dictionary) -> bool: return absi(int(a.error_mk) + roundi(40 * speed)) <= 2), "40ms 遅い（%d コマ/秒）%s" % [speed, late.map(func(a: Dictionary) -> int: return a.error_mk)])
		g.aim_offset_usec = 40000
		var fixed := _spin(g, t, &"seven", 40.0)
		_check(fixed.all(func(a: Dictionary) -> bool: return a.grade == 0 and absi(a.error_mk) <= 2), "補正 +40ms で、40ms 遅い入力が中心になる")
		g.aim_offset_usec = -40000
		fixed = _spin(g, t, &"seven", -40.0)
		_check(fixed.all(func(a: Dictionary) -> bool: return a.grade == 0 and absi(a.error_mk) <= 2), "補正 -40ms で、40ms 早い入力が中心になる")
	# 補正は評価だけ。停止位置・ボーナスの報酬の判定は同じ
	var logs := []
	for off: int in [0, 60000, -100000]:
		var g := _game(18.0, 9)
		g.aim_target = &"seven"
		g.aim_offset_usec = off
		var t := [0]
		var rows := []
		for i in 60:
			for a: Dictionary in _spin(g, t, &"seven", (i * 7) % 120 - 60):
				rows.append([a.slip, a.stop_grade, a.stop_distance_mk])
			rows.append(g.machine.result_indices())
		logs.append(rows)
	_check(logs[0] == logs[1] and logs[0] == logs[2], "補正を変えても、停止位置と報酬の判定は同じ")


## 通常の役を狙っているときは、代わりになるワイルドを狙って押しても同じ評価（D-128）。ボーナスを狙っているときは数えない。
func _test_wild_press() -> void:
	var g := _game(18.0)
	for r in 3:
		var at := g.machine.config.strips[r].symbols.find(&"wild")
		var a := g.judge_press(r, at * 1000 + 200, &"sword")
		_check(a.grade == 0 and a.error_mk == -200 and a.aim_symbol == &"sword", "剣を狙ってワイルドを押すと PERFECT %s" % a)
		_check(g.judge_press(r, at * 1000, &"seven").distance_mk >= 1000, "赤 7 を狙っているときは、ワイルドは代わりにならない")


func _test_widths() -> void:
	var r: GameRules = load("res://data/game_rules.tres")
	_check(r.aim_windows(false) == PackedInt32Array([500, 1000, 1500]), "現行の幅")
	_check(r.aim_windows(false, 150) == PackedInt32Array([750, 1250, 1750]), "1.5 倍の幅")
	_check(r.aim_windows(false, 130) == PackedInt32Array([650, 1150, 1650]), "1.3 倍の幅")
	_check(r.aim_windows(false) == PackedInt32Array([500, 1000, 1500]), "広げても元の値は書き換わらない")
	_check(r.aim_windows(true, 150) == r.aim_window_free_mk, "刻印なしの幅は変わらない")
	# 18 コマ/秒での境目（ミリ秒）
	for c: Array in [[100, 27.0, 0], [100, 28.5, 1], [100, 55.0, 1], [100, 56.5, 2], [100, 83.0, 2], [100, 84.0, 3],
			[120, 33.0, 0], [120, 33.8, 1], [130, 35.8, 0], [130, 36.5, 1],
			[150, 41.0, 0], [150, 42.3, 1], [150, 69.0, 1], [150, 70.0, 2], [150, 97.0, 2], [150, 98.0, 3]]:
		for side: float in [-1.0, 1.0]:
			var g := _game(18.0)
			g.aim_target = &"seven"
			g.aim_window_percent = c[0]
			var a: Dictionary = _spin(g, [0], &"seven", c[1] * side)[0]
			_check(a.grade == c[2], "幅 %d%% %+.1fms → %d（%d）" % [c[0], c[1] * side, c[2], a.grade])
			_check(a.stop_grade == r.aim_grade(a.stop_distance_mk), "報酬の判定は現行の幅のまま")


## 刻印なしは、どちらの幅でも「全部 PERFECT」にならない。
func _test_free_never_all_perfect() -> void:
	for percent: int in [100, 150]:
		var g := _game(18.0)
		g.aim_window_percent = percent
		var hits := 0
		for i in 1000:
			hits += 1 if g.judge_press(0, i * 21, &"").grade == 0 else 0
		_check(hits > 240 and hits < 300, "刻印なしで適当に押した PERFECT は約 27%%（%d / 1000）" % hits)


## 連続 PERFECT で次のリールの幅が広がる設定。途切れたら戻り、次の回転には持ち越さない。中心は動かない。
func _test_chain() -> void:
	for c: Array in [[true, [0.0, 31.0, 35.0], [0, 0, 0], [100, 115, 130]], [false, [0.0, 31.0, 35.0], [0, 1, 1], [100, 100, 100]],
			[true, [31.0, 31.0, 31.0], [1, 1, 1], [100, 100, 100]], [true, [0.0, 40.0, 31.0], [0, 1, 1], [100, 115, 100]]]:
		for side: float in [-1.0, 1.0]:
			var g := _game(18.0)
			g.aim_target = &"seven"
			g.aim_chain = c[0]
			var t := [0]
			for again in 2:
				_heal(g)
				var aims := []
				var cb := func(a: Dictionary) -> void: aims.append(a)
				g.reel_aimed.connect(cb)
				g.machine.lever_on(t[0])
				t[0] += 1000000
				for r in 3:
					t[0] = _press_time(g, r, t[0], &"seven", c[1][r] * side)
					g.machine.stop_reel(r, t[0])
				t[0] += 2000000
				g.machine.advance(t[0])
				g.reel_aimed.disconnect(cb)
				_check(aims.map(func(a: Dictionary) -> int: return a.grade) == c[2] and aims.map(func(a: Dictionary) -> int: return a.window_percent) == c[3], "連続で広げる %s %s → %s" % [c[0], c[1], aims.map(func(a: Dictionary) -> Array: return [a.grade, a.window_percent])])


## 案内のコマ: 1 周に 1 つ、いちばん長いあきの次。待ち時間は、実際にそこへ来る時刻と合う。
func _test_path() -> void:
	var strip := ReelStrip.new()
	strip.symbols = [&"a", &"a", &"b", &"a", &"b", &"b", &"b", &"a"] as Array[StringName]
	_check(AimPath.guide_index(strip, [&"a"] as Array[StringName]) == 7, "いちばん長いあき（b が 3 つ）の次の a")
	_check(AimPath.guide_index(strip, [&"c"] as Array[StringName]) == -1 and AimPath.guide_index(strip, [] as Array[StringName]) == -1, "無い絵柄・刻印なしは案内しない")
	for id: StringName in [&"explorer", &"mage"]:
		for speed in SlotConfig.SPEED_MODES:
			var g := _game(speed)
			g.set_character(CharacterKit.load_id(id))
			g.start_run()
			g.machine.lever_on(0)
			g.machine.advance(2000000)
			for r in 3:
				var s: ReelStrip = g.machine.config.strips[r]
				var i := AimPath.guide_index(s, [&"sword", &"wild"] as Array[StringName])
				var m := g.machine.reels[r]
				var lead := 250000
				var wait := AimPath.wait_usec(AimPath.remain_mk(s, i, m.pos_mk_at(2000000)), lead, m.cruise_speed(), s.length())
				var off := posmod(m.pos_mk_at(2000000 + wait + lead) - i * 1000 + 8000, s.length() * 1000) - 8000
				_check(wait >= 0 and absi(off) <= 1, "%s %d コマ/秒 %d 本目: 予告の 250ms 後に中心へ来る（ずれ %dmk）" % [id, speed, r + 1, off])


func _test_texts() -> void:
	var want := {8.0: ["PERFECT", "+8ms"], -8.0: ["PERFECT", "-8ms"], -42.0: ["GREAT", "EARLY -42ms"], 76.0: ["GOOD", "LATE +76ms"], 125.0: ["MISS", "LATE +125ms"]}
	for ms: float in want:
		var g := _game(18.0)
		g.aim_target = &"seven"
		var a: Dictionary = _spin(g, [0], &"seven", ms)[0]
		var tx := AimFeedback.texts(AimFeedback.describe(a), true)
		_check(a.grade_name == want[ms][0] and tx[0] == want[ms][1], "%+dms → %s %s（%s %s）" % [ms, want[ms][0], want[ms][1], a.grade_name, tx[0]])
		_check(AimFeedback.texts(AimFeedback.describe(a), false)[0] == {8.0: "", -8.0: "", -42.0: "EARLY", 76.0: "LATE", 125.0: "LATE"}[ms], "短い表示は向きだけ（%+dms）" % ms)
	_check(AimFeedback.texts({}, true)[0] == "", "情報が無ければ何も出さない")


## 評価と、止まった場所は別に伝える。
func _test_passed() -> void:
	for c: Array in [[-10.0, 0, 0, "中段"], [10.0, 0, 1, "下段"], [-10.0, 1, 1, "下段"], [-60.0, 0, -1, "上段"], [-10.0, 3, 3, "枠の外"]]:
		var g := _game(18.0)
		g.aim_target = &"seven"
		g.machine.slip_provider = func(_r: int, _p: int, _b: int) -> int: return c[1]
		var a: Dictionary = _spin(g, [0], &"seven", c[0])[0]
		var tx := AimFeedback.texts(AimFeedback.describe(a), true)
		_check(a.passed_koma == c[2] and tx[1].contains(c[3]), "%+dms・滑り %d → 狙ったコマは %s（%d %s）" % [c[0], c[1], c[3], a.passed_koma, tx[1]])


## 入力はコマの始めにまとめて届く。最後に描いた時刻で判定すれば、描いた位置と判定の位置がどの fps でも同じ。
## 「届いた時刻」で判定すると、1 コマぶん先の、まだ描いていない位置になる。
func _test_frames() -> void:
	for fps: int in [30, 60, 120, 144]:
		var g := _game(18.0)
		var frame := 1000000 / fps
		g.machine.lever_on(0)
		var now := 0
		while now < 1500000:
			now += frame
			g.machine.advance(now)
		var m := g.machine.reels[0]
		var drawn := m.pos_mk_at(now)              # このコマで描いた位置
		var arrive := now + frame                  # 次のコマの始めに入力が届く
		var ahead := posmod(m.pos_mk_at(arrive) - drawn, 21000)
		_check(absi(ahead - 18000 / fps) <= 1, "%dfps: 届いた時刻だと %dmk 先" % [fps, ahead])
		var got := []
		g.machine.reel_stop_accepted.connect(func(_r: int, info: Dictionary) -> void: got.append(info.press_pos_mk))
		g.machine.stop_reel(0, now)
		_check(got == [drawn], "%dfps: 描いた時刻なら、判定の位置 = 描いた位置" % fps)


## 練習モードの記録: 評価は SlotGame のものを数え、ずれの平均・傾向・補正の提案は本人の記録だけから出す。
func _test_practice() -> void:
	var s := AimStats.new()
	_check(s.suggested_offset_ms(10) == 10 and AimStats.mean_abs_usec(s.records) == -1, "記録が無ければ何も勧めない")
	var g := _game(18.0)
	g.aim_target = &"seven"
	var clock := [0]
	for i in 8:
		for a: Dictionary in _spin(g, clock, &"seven", [32.0, 42.0, 60.0][i % 3]):
			s.add(a)
	_check(s.count() == 24, "3 本 × 8 回転 = 24 回（%d）" % s.count())
	_check(AimStats.grades(s.records) == PackedInt32Array([0, 18, 6, 0]), "32ms・42ms は GREAT、60ms は GOOD（%s）" % AimStats.grades(s.records))
	var wide := AimStats.grades_with(s.records, g.rules, 150)
	_check(wide == PackedInt32Array([9, 15, 0, 0]), "1.5 倍の幅なら 32ms は PERFECT、60ms は GREAT（%s）" % wide)
	_check(absi(AimStats.tendency_usec(s.records) - 42000) < 200, "傾向は遅い 42ms（%d）" % AimStats.tendency_usec(s.records))
	_check(AimStats.early_late(s.records) == PackedInt32Array([0, 24]), "すべて遅い")
	_check(s.suggested_offset_ms(0) == 40 and s.suggested_offset_ms(-20) == 20, "補正は、いまの値に傾向を足した 5ms 刻み（%d）" % s.suggested_offset_ms(0))
	# 勧めた補正を使うと、同じ押し方の傾向が 0 に近づく（向きが正しい）
	g.aim_offset_usec = 40000
	var after := AimStats.new()
	for a: Dictionary in _spin(g, clock, &"seven", 42.0):
		after.add(a)
	_check(absi(AimStats.tendency_usec(after.records) - 2000) < 200 and after.streak == 3, "補正 +40ms で、42ms の遅れが 2ms になる（%d）" % AimStats.tendency_usec(after.records))
	after.add({"grade": 3, "grade_name": "MISS", "error_mk": 9000, "aim_symbol": &"seven", "cruise_speed": 18000, "distance_mk": 9000})
	_check(after.streak == 0 and after.best_streak == 3 and AimStats.mean_abs_usec(after.records) < 2200, "遠すぎる停止は、数には入れるがずれの平均には入れない")
	var scattered := AimStats.new()
	for i in 24:
		scattered.add({"grade": 2, "grade_name": "GOOD", "error_mk": -1400 if i % 2 == 0 else 1100, "aim_symbol": &"seven", "cruise_speed": 18000, "distance_mk": 1400})
	_check(scattered.suggested_offset_ms(0) == 0, "早い遅いがばらついているだけなら、補正を勧めない（%d）" % scattered.suggested_offset_ms(0))

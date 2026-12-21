extends SceneTree
## ロジックの自動テスト（描画なし）。
## 使い方: godot --headless --path . -s tests/test_logic.gd
## 型名で参照するのはノード・autoload に依存しないロジック層だけ。

var _fail := 0
var _count := 0


func _initialize() -> void:
	_test_reel_basics()
	_test_frame_rate_independence()
	_test_slip()
	_test_stop_rules()
	_test_strips()
	_test_paylines()
	_test_line_judge()
	_test_reel_control()
	_test_battle()
	_test_slot_game()
	_test_audio()
	print("%d checks, %d failed" % [_count, _fail])
	quit(1 if _fail > 0 else 0)


func _check(cond: bool, what: String) -> void:
	_count += 1
	if not cond:
		_fail += 1
		printerr("FAIL: ", what)


func _config() -> SlotConfig:
	return load("res://data/slot_config.tres")


func _test_reel_basics() -> void:
	var r := ReelModel.new(21, 5)
	_check(r.stopped_index() == 5, "初期位置")
	r.start(1000, 28000, 380000)
	_check(r.pos_mk_at(500) == 5000, "開始前は動かない")
	_check(not r.can_stop(1000 + 379999), "加速中は停止不可")
	_check(r.can_stop(1000 + 380000), "定速で停止可")
	_check(r.velocity_at(1000 + 190000) == 14000, "加速の中間で半分の速度")
	# 位置は時刻に対して単調増加（巻き戻り除く）
	var prev := -1
	var ok := true
	for i in 2000:
		var p := r._unwrapped_at(1000 + i * 500)
		if p < prev:
			ok = false
		prev = p
	_check(ok, "位置が単調増加")
	var t := 1000 + 380000 + 123456
	var press := r.pos_mk_at(t)
	var info := r.request_stop(t, 0)
	_check(info.base_index == posmod(int(ceil(press / 1000.0)), 21), "押した次のコマ境界で止まる")
	_check(info.stop_time >= t and info.stop_time - t <= 36000, "滑り0は1コマ時間以内に停止")
	_check(not r.advance(info.stop_time - 1), "停止時刻の直前はまだ回っている")
	_check(r.advance(info.stop_time), "停止時刻ちょうどで停止")
	_check(r.stopped_index() == info.target_index, "目標コマに停止")
	_check(r.pos_mk_at(info.stop_time + 99999) == info.target_index * 1000, "停止後は動かない")


## 同じ操作列を、異なる更新間隔（= 異なるフレームレート）で進めても結果が同じになること。
func _test_frame_rate_independence() -> void:
	var inputs := [[0, &"lever", 0], [901234, &"stop", 0], [1203456, &"stop", 2], [1407890, &"stop", 1],
		[2000000, &"lever", 0], [2800000, &"stop", 1], [2800001, &"stop", 0], [3333333, &"stop", 2]]
	var reference: Array = []
	for step_usec: int in [16667, 8333, 4167, 1000, 33333, 100000, 7]:
		var m := SlotMachine.new(_config())
		var log: Array = []
		m.reel_stopped.connect(func(reel: int, index: int) -> void: log.append([reel, index]))
		m.reel_stop_accepted.connect(func(reel: int, info: Dictionary) -> void: log.append([reel, info.press_pos_mk, info.stop_time]))
		var t := 0
		var next := 0
		while t < 4500000:
			while next < inputs.size() and inputs[next][0] <= t + step_usec:
				var cmd: Array = inputs[next]
				if cmd[1] == &"lever":
					m.lever_on(cmd[0])
				else:
					m.stop_reel(cmd[2], cmd[0])
				next += 1
			t += step_usec
			m.advance(t)
		log.append(m.result_indices())
		if reference.is_empty():
			reference = log
			_check(log.size() == 13, "全操作が受け付けられた（%d）" % log.size())
		else:
			_check(log == reference, "更新間隔 %d usec でも同じ結果" % step_usec)


func _test_slip() -> void:
	for slip in 5:
		var m := SlotMachine.new(_config())
		m.slip_provider = func(_r: int, _p: int, _b: int) -> int: return slip
		m.lever_on(0)
		m.advance(700000)
		var infos: Array = []
		m.reel_stop_accepted.connect(func(_reel: int, info: Dictionary) -> void: infos.append(info))
		_check(m.stop_reel(0, 700000), "停止受付 slip=%d" % slip)
		var info: Dictionary = infos[0]
		_check(info.slip == slip, "滑りコマ数 %d" % slip)
		_check(info.target_index == posmod(info.base_index + slip, 21), "滑りぶん先のコマ")
		_check(info.stop_time - 700000 <= int((slip + 1) * 1000000.0 / 28.0) + 1, "滑り%dの停止時間が上限以内" % slip)
		m.advance(info.stop_time)
		_check(m.reels[0].stopped_index() == info.target_index, "滑り後の停止位置")
	# 上限を超える滑りは最大滑りに丸められる
	var m2 := SlotMachine.new(_config())
	m2.slip_provider = func(_r: int, _p: int, _b: int) -> int: return 99
	m2.lever_on(0)
	var got: Array = []
	m2.reel_stop_accepted.connect(func(_reel: int, info: Dictionary) -> void: got.append(info.slip))
	m2.stop_reel(1, 900000)
	_check(got == [4], "最大滑り4コマに制限")


func _test_stop_rules() -> void:
	var m := SlotMachine.new(_config())
	_check(not m.stop_reel(0, 0), "待機中は停止不可")
	_check(m.lever_on(0), "レバーオン")
	_check(not m.lever_on(1000), "回転中の再レバー不可")
	_check(not m.stop_reel(0, 100000), "加速中は停止不可")
	# 380ms 加速 + 右リール 140ms 遅延 + 60ms 待ち = 580ms
	_check(not m.stop_reel(0, 579999), "全リール定速前は停止不可")
	_check(m.stop_reel(2, 580000), "停止可能になった瞬間に受付（押し順自由）")
	_check(not m.stop_reel(2, 580001), "同じリールの二度押し不可")
	_check(m.stop_reel(0, 600000) and m.stop_reel(1, 600000), "残りを同時押し")
	m.advance(900000)
	_check(m.state == SlotMachine.State.IDLE, "全停止で待機に戻る")
	_check(m.stop_order() == [2, 0, 1], "押し順の記録")
	_check(m.lever_on(900000), "次ゲームのレバーオン")
	# 始動演出のロック
	var m3 := SlotMachine.new(_config())
	m3.lever_on(0, 2000000)
	m3.advance(1999999)
	_check(m3.reels[0].pos_mk_at(1999999) == 0, "ロック中は動かない")
	_check(not m3.stop_reel(0, 2500000), "ロック明けの加速中は停止不可")
	_check(m3.stop_reel(0, 2580000), "ロック後に停止可")


func _test_strips() -> void:
	var cfg := _config()
	_check(cfg.strips.size() == 3, "リール3本")
	var sset: SymbolSet = load("res://data/symbol_set.tres")
	for strip in cfg.strips:
		_check(strip.length() == 21, "21コマ")
		for id in strip.symbols:
			_check(sset.index_of(id) >= 0, "絵柄 %s が定義済み" % id)


func _test_paylines() -> void:
	var cfg := _config()
	_check(cfg.paylines.size() == 5, "有効ラインは標準で5本")
	var seen := {}
	for line in cfg.paylines:
		_check(line.rows.size() == cfg.strips.size(), "ライン %s はリール数ぶんの段を持つ" % line.id)
		var in_range := true
		for r in line.rows:
			if r < -1 or r > 1:
				in_range = false
		_check(in_range, "ライン %s の段は -1〜1" % line.id)
		_check(line.multiplier >= 1, "ライン %s の倍率は1以上" % line.id)
		_check(not seen.has(line.rows), "ライン %s は他と重複しない" % line.id)
		seen[line.rows] = true
	var want := [0, 1, 2, 5, 10, 25, 25]
	for n in want.size():
		_check(cfg.line_bonus(n) == want[n], "同時成立 %d ライン → %d 倍" % [n, want[n]])


func _rules() -> GameRules:
	return load("res://data/game_rules.tres")


func _test_line_judge() -> void:
	var r := _rules()
	_check(LineJudge.match_symbol([&"sword", &"sword", &"sword"], r) == &"sword", "3つ揃いで成立")
	_check(LineJudge.match_symbol([&"sword", &"shield", &"sword"], r) == &"", "不揃いは不成立")
	_check(LineJudge.match_symbol([&"sword", &"wild", &"sword"], r) == &"sword", "ワイルドは代わりになる")
	_check(LineJudge.match_symbol([&"wild", &"wild", &"heart"], r) == &"heart", "ワイルド2つ＋ハート")
	_check(LineJudge.match_symbol([&"wild", &"wild", &"wild"], r) == &"wild", "ワイルド3つはワイルドの役")
	_check(LineJudge.match_symbol([&"seven", &"wild", &"seven"], r) == &"", "ワイルドは赤7の代わりにならない")
	_check(LineJudge.match_symbol([&"blank", &"blank", &"blank"], r) == &"", "ブランクは役にならない")
	_check(LineJudge.match_symbol([&"sword", &"blank", &"sword"], r) == &"", "ブランク混じりは不成立")
	_check(LineJudge.is_live([&"sword", &"wild"], r) and not LineJudge.is_live([&"sword", &"gem"], r), "途中経過の見込み判定")
	# 赤7は各リールの 0 番。全リール 0 で止めれば中段に揃う
	var wins := LineJudge.evaluate(_config(), r, PackedInt32Array([0, 0, 0]))
	_check(wins.size() == 1 and wins[0].line == 1 and wins[0].symbol == &"seven", "中段の赤7を判定")


## 押した位置 base から、リール制御を通して止まる位置を順に求める。
func _control_stop(cfg: SlotConfig, r: GameRules, bases: Array, order: Array, flag: bool) -> PackedInt32Array:
	var stopped := {}
	for reel: int in order:
		var slip := ReelControl.choose_slip(cfg, r, stopped, reel, bases[reel], flag)
		stopped[reel] = posmod(bases[reel] + slip, cfg.strips[reel].length())
	return PackedInt32Array([stopped[0], stopped[1], stopped[2]])


func _test_reel_control() -> void:
	var cfg := _config()
	var r := _rules()
	var n := 21
	# フラグなし: どこをどの順で押しても赤7は揃わない（全 21^3 通り × 押し順 6 通り）
	var leaked := 0
	var slip_over := 0
	var total_wins := 0
	var orders := [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]]
	for a in n:
		for b in n:
			for c in n:
				for order: Array in orders:
					var idx := _control_stop(cfg, r, [a, b, c], order, false)
					for w in LineJudge.evaluate(cfg, r, idx):
						if w.symbol == &"seven":
							leaked += 1
					if order == orders[0] and not LineJudge.evaluate(cfg, r, idx).is_empty():
						total_wins += 1
					for i in 3:
						if posmod(idx[i] - [a, b, c][i], n) > cfg.max_slip:
							slip_over += 1
	_check(leaked == 0, "フラグなしで赤7が揃う押し位置はない（%d 件）" % leaked)
	_check(slip_over == 0, "滑りは常に最大コマ数以内")
	print("     参考: フラグなし・順押しで何かが揃う押し位置 %d / %d（%d%%）" % [total_wins, n * n * n, total_wins * 100 / (n * n * n)])
	# フラグあり: 赤7の 0〜4 コマ手前で押せば引き込んで揃う
	var pulled := true
	for a in range(17, 22):
		for b in range(17, 22):
			for c in range(17, 22):
				var idx := _control_stop(cfg, r, [a, b, c], [0, 1, 2], true)
				var ok := false
				for w in LineJudge.evaluate(cfg, r, idx):
					if w.symbol == &"seven":
						ok = true
				pulled = pulled and ok
	_check(pulled, "フラグあり: 赤7の4コマ手前までなら引き込んで揃う")
	# フラグあり: 赤7から遠い位置で押すと揃わない（取りこぼし）
	var far := _control_stop(cfg, r, [8, 8, 8], [0, 1, 2], true)
	var far_seven := false
	for w in LineJudge.evaluate(cfg, r, far):
		if w.symbol == &"seven":
			far_seven = true
	_check(not far_seven, "フラグあり: 遠い位置で押すと取りこぼす")


func _test_battle() -> void:
	var r := _rules()
	var ones := PackedInt32Array([1, 1, 1, 1, 1])
	var b := Battle.new(r)
	var ev := b.resolve_player([{"line": 1, "symbol": &"sword"}], 200, 1, ones, 0)
	_check(ev.size() == 1 and ev[0].amount == 12 and b.enemy_hp == r.enemy_max_hp - 12, "剣1ライン・PERFECT で 12 ダメージ")
	ev = b.resolve_player([{"line": 0, "symbol": &"sword"}, {"line": 1, "symbol": &"sword"}], 100, 2, ones, 0)
	_check(ev[0].amount == 12 and ev[1].amount == 12, "2ライン同時は各ライン2倍")
	b.resolve_player([{"line": 1, "symbol": &"shield"}], 100, 1, ones, 0)
	_check(b.player_block == 6, "盾でブロック 6")
	var e := b.resolve_enemy()
	_check(e[0].type == &"damage_player" and e[0].blocked == 6 and e[0].amount == 1 and b.player_hp == r.player_max_hp - 1, "敵の攻撃 7 をブロック 6 で軽減")
	_check(b.player_block == 0, "ブロックはターンの終わりに消える")
	b.resolve_player([{"line": 1, "symbol": &"heart"}], 100, 1, ones, 0)
	_check(b.player_hp == r.player_max_hp, "回復は最大 HP まで")
	b.resolve_player([{"line": 1, "symbol": &"gem"}], 100, 1, ones, 0)
	_check(b.gem_stacks == 1 and b.damage_percent() == 125, "宝石で与ダメージ 125%")
	var hp := b.enemy_hp
	b.resolve_player([{"line": 1, "symbol": &"sword"}], 100, 1, ones, 0)
	_check(hp - b.enemy_hp == 7, "倍率込みの剣は 6 × 125% = 7（切り捨て）")
	hp = b.enemy_hp
	var php := b.player_hp
	b.resolve_player([{"line": 1, "symbol": &"skull"}], 100, 1, ones, 0)
	_check(hp - b.enemy_hp == 17 and php - b.player_hp == r.skull_self_damage, "ドクロは高火力と反動")
	hp = b.enemy_hp
	b.resolve_player([{"line": 1, "symbol": &"bolt"}], 100, 1, ones, 5)
	_check(hp - b.enemy_hp == 18, "雷は見えている数で伸びる（3 × 5個 × 125%）")
	# 敵のブロック
	var b2 := Battle.new(r)
	b2.resolve_enemy()
	b2.resolve_enemy()
	b2.resolve_enemy()   # 3手目は guard 12
	_check(b2.enemy_block == 12, "敵が守りを固める")
	var e2 := b2.resolve_player([{"line": 1, "symbol": &"seven"}], 100, 1, ones, 0)
	_check(e2[0].blocked == 12 and e2[0].amount == 28, "敵のブロックぶんダメージが減る")
	# 勝敗
	var b3 := Battle.new(r)
	for i in 10:
		b3.resolve_player([{"line": 1, "symbol": &"seven"}], 200, 1, ones, 0)
	_check(b3.outcome == Battle.Outcome.WIN and b3.enemy_hp == 0, "敵の HP が 0 で勝利")
	var turns := b3.turn
	b3.resolve_player([{"line": 1, "symbol": &"seven"}], 200, 1, ones, 0)
	_check(b3.turn == turns and b3.resolve_enemy().is_empty(), "勝敗が付いたあとは何も起きない")
	var b4 := Battle.new(r)
	for i in 40:
		b4.resolve_enemy()
	_check(b4.outcome == Battle.Outcome.LOSE and b4.player_hp == 0, "自分の HP が 0 で敗北")


## 同じシード・同じ操作時刻で1戦ぶん回し、経過を文字列にする。
func _play_script(seed_value: int, games: int) -> String:
	var m := SlotMachine.new(_config())
	var g := SlotGame.new(m, _rules(), RngService.new(seed_value))
	m.slip_provider = g.provide_slip
	# ボーナスの内部抽選（数 % の確率）でシードの差が出るように、倒れずに games 回まわす
	g.battle.player_hp = 100000
	g.battle.enemy_hp = 100000
	var log := PackedStringArray()
	g.turn_resolved.connect(func(res: Dictionary) -> void:
		log.append("%s|%d|%d|%d|%s" % [str(res.wins), res.grade_percent, g.battle.enemy_hp, g.battle.player_hp, g.bonus_flag]))
	var t := 0
	for i in games:
		if not g.can_play():
			break
		m.lever_on(t)
		t += 700000 + (i * 37123) % 400000
		for reel in [0, 1, 2]:
			m.stop_reel(reel, t)
			t += 150000 + (i * 7919 + reel * 1237) % 90000
		t += 400000
		m.advance(t)
	return "\n".join(log)


func _test_slot_game() -> void:
	var a := _play_script(12345, 40)
	var b := _play_script(12345, 40)
	var c := _play_script(999, 40)
	_check(a != "" and a == b, "同じシード・同じ操作なら戦闘の経過が完全に一致する")
	_check(a != c, "シードが違えば経過が変わる")
	# 大当たりフラグ: 強制成立 → 持ち越し → 揃えたら消える
	var m := SlotMachine.new(_config())
	var g := SlotGame.new(m, _rules(), RngService.new(1))
	m.slip_provider = g.provide_slip
	g.force_jackpot = true
	m.lever_on(0)
	_check(g.jackpot_flag, "フラグの強制成立")


func _test_audio() -> void:
	for bus: String in ["Master", "BGM", "SFX", "Reel", "UI", "Jackpot", "Ambient"]:
		_check(AudioServer.get_bus_index(bus) >= 0, "Audio Bus %s がある" % bus)
	for id: StringName in [&"lever", &"reel_start", &"reel_loop", &"reel_stop", &"button", &"button_empty", &"all_stop", &"impact", &"freeze", &"reverse", &"spark", &"glow", &"hit", &"bgm_placeholder"]:
		var wav := PlaceholderSynth.make(id)
		var peak := 0
		if wav:
			for i in range(0, wav.data.size() - 1, 2):
				peak = maxi(peak, absi(wav.data.decode_s16(i)))
		_check(wav != null and peak > 8000, "仮音源 %s が無音でない（peak %d）" % [id, peak])

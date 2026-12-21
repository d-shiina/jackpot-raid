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

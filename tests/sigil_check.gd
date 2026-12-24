extends Node
## PERFECT 魔法陣の自動確認: 時刻と無音、段階の進み方、途切れ、短縮・フラッシュ軽減・観戦、
## 結果と乱数に触れないこと、停止入力を待たせないこと、結果の表示と祝福演出への引き継ぎ。
## 実行: godot --headless --path . res://tests/sigil_check.tscn
## 見た目の良し悪しと、耳で聴く確認ではない。

const DT := 1.0 / 60.0

var _fail := 0
var _main: Node
var _s: PerfectSigil
var _log: Array[String] = []


func _ready() -> void:
	get_tree().create_timer(100.0, true, false, true).timeout.connect(func() -> void:
		print("sigil_check: TIMEOUT")
		get_tree().quit(1))
	_run.call_deferred()


func _check(cond: bool, what: String) -> void:
	print("%s %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		_fail += 1


func _run() -> void:
	_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	_main.run_enabled = false
	_main.play_intro = false
	_main.seed_value = 20261222
	add_child(_main)
	for i in 4:
		await get_tree().process_frame
	_s = _main.sigil
	_s.advanced.connect(func(n: int) -> void: _log.append("step%d" % n))
	_s.broken.connect(func(n: int) -> void: _log.append("broken%d" % n))
	_s.released.connect(func(_c: Vector3) -> void: _log.append("released"))
	_s.struck.connect(func() -> void: _log.append("struck"))
	_s.handed_off.connect(func() -> void: _log.append("handed_off"))
	FxSettings.reduce_flashing = false
	FxSettings.skip_long_fx = false
	_sounds()
	_s.set_process(false)
	_timeline()
	_breaks()
	_options()
	_s.set_process(true)
	await _game()
	print("sigil_check: %s" % ("すべて通過" if _fail == 0 else "%d 件失敗" % _fail))
	get_tree().quit(1 if _fail > 0 else 0)


## 演出の時計だけを dt 刻みで進める。
func _step(seconds: float, each: Callable = Callable(), dt: float = DT) -> void:
	for i in roundi(seconds / dt):
		_s._last_usec = Time.get_ticks_usec() - roundi(dt * 1000000.0)
		_s._process(dt)
		if each.is_valid():
			each.call()


func _playing() -> PackedStringArray:
	var out := PackedStringArray()
	for p in _s.get_node("Audio").get_children():
		if (p as AudioStreamPlayer).playing:
			out.append(p.name)
	return out


func _world_db() -> float:
	return AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"World"))


func _is_log(want: Array) -> bool:
	return " ".join(PackedStringArray(_log)) == " ".join(PackedStringArray(want))


func _reset() -> void:
	_s.clear()
	_step(1.0)
	_log.clear()
	_s.expect_celebration = false


func _sounds() -> void:
	var c := _s.config
	var lock: AudioStreamWAV = (_s.get_node("Audio/Lock") as AudioStreamPlayer).stream
	_check(lock.get_length() <= c.still_at, "噛み合う音 %.0fms は静止の前に鳴り終わる（余韻が無音に食い込まない）" % (lock.get_length() * 1000.0))
	_check(c.release_at - c.still_at >= 0.2 - 0.0001, "静止と無音 %.0fms" % ((c.release_at - c.still_at) * 1000.0))
	var charge: AudioStreamWAV = (_s.get_node("Audio/Charge") as AudioStreamPlayer).stream
	_check(charge.loop_mode == AudioStreamWAV.LOOP_FORWARD, "充填の低音はループする（停止の間隔が長くても途切れない）")
	var off := 0
	for p in _s.get_node("Audio").get_children():
		if (p as AudioStreamPlayer).bus != &"Sigil":
			off += 1
	_check(off == 0 and AudioServer.get_bus_index(&"Sigil") >= 0, "音はすべて Sigil バスから出る")


func _timeline() -> void:
	var rng: RngService = _main.rng
	var before := [rng.game.state, rng.effect.state, rng.announce.state]
	_reset()
	_s.begin_spin()
	_s.on_stop(true)
	_step(0.8)
	_check(_s.state == PerfectSigil.State.OUTER and _playing().has("Outer") and not _playing().has("Charge"), "第1停止: 外周と起動音")
	_s.on_stop(true)
	_step(0.5)
	_check(_s.state == PerfectSigil.State.INNER and _playing().has("Inner") and _playing().has("Charge") and not _playing().has("Outer"), "第2停止: 内周の音と充填の低音。前の音は重ねない")
	_check(_s.screen.visible and _s.screen_layer.layer < 10, "第2停止: 画面周辺だけを暗くし、HUD には重ねない")
	_step(6.0)
	_check(_s.state == PerfectSigil.State.INNER and _playing().has("Charge"), "第3停止まで 6 秒あいても待ち続ける")
	_s._reels_still = true
	_s.on_stop(true)
	var quiet := PackedFloat32Array()
	var noisy := 0
	var moved := 0
	var angle := [0.0]
	var ring := _s.get_node("Back/OuterRing") as SigilLayer
	var at := {}
	var watch := func() -> void:
		for n in _log:
			if not at.has(n):
				at[n] = _s.time
	for i in 40:
		_step(0.01, watch, 0.01)
		if _s.time > _s.config.still_at + 0.011 and _s.time < _s.config.release_at - 0.001:
			quiet.append(_s.time)
			# 噛み合う音は長さで確認済み（ここは時計だけを早送りしているので、実時間ではまだ鳴っている）
			if _playing().size() > (1 if _playing().has("Lock") else 0) or _world_db() > -60.0:
				noisy += 1
			if quiet.size() > 1 and not is_equal_approx(ring.rotation.z, angle[0]):
				moved += 1
			angle[0] = ring.rotation.z
	_check(quiet.size() >= 17 and noisy == 0, "静止の間、魔法陣の音もゲームの音も鳴らない（%d 点で確認）" % quiet.size())
	_check(moved == 0, "静止の間、円環が動かない")
	_check(at.has("released") and absf(at.released - _s.config.release_at) <= 0.011, "解放は第3停止の %.0fms 後" % (float(at.get("released", 9.0)) * 1000.0))
	_check(_playing().has("Release"), "解放の音は解放と同じコマで鳴る")
	_step(1.4, watch, 0.01)
	_check(_is_log(["step1", "step2", "step3", "released", "struck"]), "合図の順序 %s" % [_log])
	_check(absf(at.get("struck", 9.0) - _s.config.strike_at) <= 0.011, "攻撃が届くのは %.0fms" % (float(at.get("struck", 9.0)) * 1000.0))
	_check(_s.state == PerfectSigil.State.IDLE, "1.5 秒で終わる")
	_step(1.0)
	_check(is_zero_approx(_world_db()), "ゲームの音量が元へ戻る")
	# 大きな処理落ち: 1 コマで 2 秒飛んでも、合図は全部、順番どおりに 1 回ずつ
	_reset()
	_s.on_stop(true)
	_s.on_stop(true)
	_s.on_stop(true)
	_step(2.0, Callable(), 2.0)
	_check(_is_log(["step1", "step2", "step3", "released", "struck"]), "同時押しと処理落ちでも合図が抜けない")
	_check(before == [rng.game.state, rng.effect.state, rng.announce.state], "ゲーム・効果・告知の乱数を 1 つも使わない")


func _breaks() -> void:
	_reset()
	_s.begin_spin()
	_s.on_stop(true)
	_step(0.3)
	_s.on_stop(false)
	_step(0.02)
	_check(_s.state == PerfectSigil.State.BREAK and _playing().has("Break"), "第2停止で途切れると、砕けて消える")
	_s.on_stop(true)
	_check(_s.state == PerfectSigil.State.BREAK, "途切れたあとの PERFECT では作り直さない")
	_step(_s.config.break_time)
	_check(_s.state == PerfectSigil.State.IDLE and not _playing().has("Inner") and not _playing().has("Charge"), "崩れたあとは何も残らない")
	_reset()
	_s.begin_spin()
	_s.on_stop(false)
	_s.on_stop(true)
	_s.on_stop(true)
	_check(_s.state == PerfectSigil.State.IDLE and _log.is_empty(), "第1停止が PERFECT でなければ何も出ない")
	_reset()
	_s.begin_spin()
	_s.on_stop(true)
	_s.on_stop(true)
	_step(0.3)
	_s.begin_spin()
	_step(0.3)
	_check(_s.state == PerfectSigil.State.IDLE and _playing().is_empty(), "次のレバーで片付く")


func _options() -> void:
	var flash := [0.0, 0.0]
	for i in 2:
		FxSettings.reduce_flashing = i == 1
		_reset()
		for n in 3:
			_s.on_stop(true)
		_step(0.32, Callable(), 0.01)
		flash[i] = _s._screen_mat.get_shader_parameter("flash")
	FxSettings.reduce_flashing = false
	_check(flash[1] < flash[0] * 0.6 and flash[0] > 0.0, "フラッシュ軽減で白さが下がる（%.2f から %.2f）" % flash)
	FxSettings.skip_long_fx = true
	_reset()
	for n in 3:
		_s.on_stop(true)
	_check(_s._release_at() - _s.config.still_at >= 0.2 - 0.0001 and _s._end_at() < _s.config.end_at, "短縮しても静止は 200ms のまま（全体 %.2f 秒）" % _s._end_at())
	FxSettings.skip_long_fx = false
	# 観戦（他人の台）
	_reset()
	_s.local = false
	var touched := [0]
	for n in 3:
		_s.on_stop(true)
	_step(1.6, func() -> void:
		if _main.time_director.get_scale(TimeDirector.WORLD) < 1.0 or _world_db() < -0.01 or _s.screen.visible:
			touched[0] += 1, 0.01)
	_s.local = true
	_check(touched[0] == 0 and _log.has("struck"), "他人の台では、時間・音量・画面全体に触れない")
	# ほかの演出が出ている間は控える
	_reset()
	var busy := _s.is_busy
	_s.on_stop(true)
	_s.on_stop(true)
	_step(1.0)
	var loud := (_s.get_node("Audio/Charge") as AudioStreamPlayer).volume_db
	_s.is_busy = func() -> bool: return true
	_step(0.5)
	_check((_s.get_node("Audio/Charge") as AudioStreamPlayer).volume_db < loud - 8.0, "運命干渉の間は、充填の低音を下げて譲る")
	_s.is_busy = busy
	_reset()


## 本編の画面で、本物の回転を打つ。
func _game() -> void:
	var game: SlotGame = _main.game
	var demo: SigilDemo = _main.sigil_demo
	var grades: Array[String] = []
	var seen := {}
	game.reel_graded.connect(func(_r: int, _sl: int, g: String) -> void: grades.append(g))
	game.turn_resolved.connect(func(_res: Dictionary) -> void:
		seen["phase"] = _s.holds_result()
		seen["lever"] = game.can_play())
	_s.struck.connect(func() -> void: seen["struck_celebration"] = _main.celebration.is_playing())
	_s.handed_off.connect(func() -> void:
		seen["sound"] = _playing()
		seen["handed_celebration"] = _main.celebration.is_playing())
	demo.finish_open = true
	demo.hold = 0.2
	demo.gap = 0.02
	var want := {1: ["step1", "broken1"], 2: ["step1", "step2", "broken2"], 3: ["step1", "step2", "step3", "released", "struck"],
		4: ["step1", "broken1"], 5: ["step1", "step2", "broken2"],
		6: ["step1", "step2", "step3", "released", "struck", "handed_off"], 7: ["step1", "step2", "step3", "released", "struck", "handed_off"]}
	for i: int in want:
		_main._restart()
		_reset()
		grades.clear()
		seen.clear()
		_check(demo.play(i), "%d %s: 再生できる" % [i, SigilDemo.CASES[i - 1][0]])
		await demo.case_finished
		if i in [3, 6, 7]:
			_check(grades.count("PERFECT") == 3 and seen.get("phase", false) and not seen.get("lever", true),
				"%d: 3 本とも PERFECT。結果は確定済みで、表示だけを待たせている" % i)
			_check(game.stock.actions.size() == 1 and int(game.stock_preview().damage) > 0, "%d: 役は演出を待たずに確定し、ストックに入っている" % i)
		var t0 := Time.get_ticks_msec()
		while _s.is_active() and Time.get_ticks_msec() - t0 < 4000:
			await get_tree().process_frame
		_check(_is_log(want[i]), "%d: 合図 %s" % [i, _log])
		if i >= 6:
			_check(not seen.get("struck_celebration", true) and (seen.get("sound", PackedStringArray(["?"])) as PackedStringArray).is_empty(),
				"%d: 祝福演出は魔法陣の音が消えてから始まる" % i)
			_check(_main.celebration.is_playing(), "%d: 祝福演出へ引き継いだ" % i)
			_check(_main.rush_fx._held and not _main.rush_fx._panel.visible, "%d: 祝福演出の解放まで RUSH の表示を出さない" % i)
		elif i == 3:
			t0 = Time.get_ticks_msec()
			while not game.can_play() and Time.get_ticks_msec() - t0 < 5000:
				await get_tree().process_frame
			_check(game.can_play(), "3: 見せ終わったら次のレバーを引ける")
	# 完成の途中でやり直しても、古い結果があとから出てこない
	_main._restart()
	_reset()
	demo.play(3)
	await demo.case_finished
	_check(_main._after_sigil.is_valid(), "完成の途中: 結果の表示を待っている")
	_main._restart()
	_check(not _s.is_active() and not _main._after_sigil.is_valid() and _main.time_director.get_scale(TimeDirector.WORLD) == 1.0, "やり直しで魔法陣も待っていた表示も片付く")

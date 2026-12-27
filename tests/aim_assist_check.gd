extends Node
## 目押しの補助の確認（D-136）: 表示と入力の一致、予兆音の時刻・相手・取り消し、組み合わせの切り替え、検証のページ。
## 使い方: godot --headless --path . res://tests/aim_assist_check.tscn
##         画面つきで出力先を渡すと、検証のページの静止画も撮る。

var _fail := 0
var _count := 0
var _p: AimPractice
var _cab: Cabinet3D
var _m: SlotMachine
var _cues: Array[Dictionary] = []


func _ready() -> void:
	_run.call_deferred()


func _check(cond: bool, what: String) -> void:
	_count += 1
	print("ok: " if cond else "NG: ", what)
	if not cond:
		_fail += 1


func _run() -> void:
	AimPractice.open_lab = true
	_p = (load("res://scenes/aim_practice.tscn") as PackedScene).instantiate()
	_p.record_path = ""
	add_child(_p)
	_p.auto_spin = false
	_cab = _p.stage.cabinet
	_m = _cab.machine
	FxSettings.input_offset_ms = 0
	FxSettings.reel_speed_mode = SlotConfig.SPEED_DEFAULT
	FxSettings.apply_aim_preset(0)
	_p.aim_assist.cue_played.connect(func(beat: int, reel: int, target: int, from: float) -> void:
		_cues.append({"beat": beat, "reel": reel, "target": target, "from": from, "at": _cab.seen_usec()}))
	print("音の遅れ %.1fms" % (AudioServer.get_output_latency() * 1000.0))
	await _frames(5)
	_check(_m.config.strips[0].length() == 16, "練習のリールは本番の主人公と同じ 16 コマ")
	await _sync()
	if DisplayServer.get_name() == "headless":   # ソフトウェア描画では 1 フレームが音の余裕（PAD）より長く、音の時刻は測れない
		await _cue_times()
		await _cue_rules()
		await _slow()
	await _presets()
	Engine.max_fps = 0
	print("%d checks, %d failed" % [_count, _fail])
	get_tree().quit(1 if _fail > 0 else 0)


## 本物のキー入力を送り、判定に使われた位置が、その瞬間に画面へ渡してあった位置（シェーダーの pos）と同じか。
func _sync() -> void:
	for fps: int in [30, 60, 120, 144]:
		Engine.max_fps = fps
		await _frames(3)
		var worst := 0.0
		for spin in 2:
			await _spin_up()
			for r in 3:
				await _frames(2 + r + spin * 2)
				var shown: float = _cab.reel_views[r]._mat.get_shader_parameter("pos")
				var got := []
				var cb := func(_reel: int, info: Dictionary) -> void: got.append(int(info.press_pos_mk) / 1000.0)
				_m.reel_stop_accepted.connect(cb)
				_key([KEY_J, KEY_K, KEY_L][r])
				Input.flush_buffered_events()
				_m.reel_stop_accepted.disconnect(cb)
				if got.is_empty():
					worst = 99.0
					continue
				worst = maxf(worst, absf(wrapf(got[0] - shown, -8.0, 8.0)))
			await _until(func() -> bool: return _m.state == SlotMachine.State.IDLE)
		_check(worst < 0.002, "%dfps: キーで止めた位置 = 最後に描いた位置（最大の差 %.4f コマ）" % [fps, worst])
	Engine.max_fps = 60


func _cue_times() -> void:
	for mode: int in [FxSettings.AimCue.PULSE, FxSettings.AimCue.APPROACH, FxSettings.AimCue.SINGLE]:
		FxSettings.aim_cue = mode
		for lead: int in ([100, 250] if mode == FxSettings.AimCue.SINGLE else [0]):
			if lead > 0:
				FxSettings.aim_cue_lead_ms = lead
			await _spin_up()
			var index := _guide(0)
			_cues.clear()
			await _wait_usec(2000000)
			var leads := AimAssist.leads_usec(mode, _m.reels[0].cruise_speed())
			var lap := 16 * 1000000000 / _m.reels[0].cruise_speed()
			var worst := 0.0
			for c in _cues:
				var pos := _m.reels[0].pos_mk_at(c.target + leads[c.beat])
				worst = maxf(worst, absf(wrapf(pos / 1000.0 - index, -8.0, 8.0)) * 1e6 / 18000.0)
			var name_of := "%s%s" % [FxSettings.AIM_CUE_NAMES[mode], " %dms" % lead if lead > 0 else ""]
			_check(_cues.size() >= 2 * leads.size() and worst < 1.0, "%s: 2 秒で %d 回、予定の時刻のずれ %.2fms" % [name_of, _cues.size(), worst])
			_check(_cues.all(func(c: Dictionary) -> bool: return c.reel == 0), "%s: 鳴るのは左リールの分だけ" % name_of)
			var first := _cues.filter(func(c: Dictionary) -> bool: return c.beat == 0)
			var even := true
			for i in range(1, first.size()):
				even = even and absi(first[i].target - first[i - 1].target - lap) < 1500
			_check(even, "%s: 間隔はちょうど 1 周（%dms）" % [name_of, lap / 1000])
			_check(_cues.all(func(c: Dictionary) -> bool: return c.from >= 0.0 and c.from <= AimAssist.PAD), "%s: 音源の無音の中から再生を始めている" % name_of)
			# 正解の瞬間の前後では鳴り始めない
			_check(leads[-1] >= 100000, "%s: 最後の音でも中心の %dms 前" % [name_of, leads[-1] / 1000])
			await _stop_all()


func _cue_rules() -> void:
	FxSettings.aim_cue = FxSettings.AimCue.APPROACH
	await _spin_up()
	_cues.clear()
	_cab.press_stop(0)
	await _frames(2)
	_check(_p.aim_assist.active == 1, "左を止めると、案内は中リールへ移る")
	_cab.press_stop(1)
	await _wait_usec(1200000)
	_check(not _cues.is_empty() and _cues.all(func(c: Dictionary) -> bool: return c.reel > 0), "止めたリールの音は鳴らない")
	_cab.press_stop(2)
	await _frames(2)
	_check(_p.aim_assist.active == -1 and _p.aim_assist._players.all(func(a: AudioStreamPlayer) -> bool: return not a.playing), "3 本止めたら、鳴る前の音も取り消す")
	await _until(func() -> bool: return _m.state == SlotMachine.State.IDLE)
	_p.marking.clear()
	await _spin_up()
	_cues.clear()
	await _wait_usec(1000000)
	_check(_cues.is_empty(), "刻印がなければ鳴らない")
	await _stop_all()
	_p.marking.toggle(&"sword")
	FxSettings.aim_cue = FxSettings.AimCue.OFF
	await _spin_up()
	_cues.clear()
	await _wait_usec(1000000)
	_check(_cues.is_empty(), "予兆音なしなら鳴らない")
	FxSettings.aim_cue = FxSettings.AimCue.PULSE
	var vol := FxSettings.aim_cue_volume
	FxSettings.aim_cue_volume = 0.0
	await _wait_usec(1000000)
	_check(_cues.is_empty(), "音量 0 なら鳴らさない")
	FxSettings.aim_cue_volume = vol
	await _stop_all()


## 減速の途中でも、音と位置の関係が保たれる。
func _slow() -> void:
	FxSettings.aim_cue = FxSettings.AimCue.SINGLE
	FxSettings.aim_cue_lead_ms = 200
	await _spin_up()
	_p.set_slow(50)
	var index := _guide(0)
	await _frames(3)
	_cues.clear()
	await _wait_usec(3800000)
	var worst := 0.0
	for c in _cues:
		worst = maxf(worst, absf(wrapf(_m.reels[0].pos_mk_at(c.target + 200000) / 1000.0 - index, -8.0, 8.0)) * 1e6 / 9000.0)
	_check(_m.reels[0].cruise_speed() == 9000 and _cues.size() >= 2 and worst < 1.0, "回転中に 50%% へ落としても、200ms 前に鳴る（%d 回、ずれ %.2fms）" % [_cues.size(), worst])
	await _stop_all()
	await _spin_up()
	_check(_m.reels[1].cruise_speed() == 9000, "次の回転もゆっくりのまま")
	await _stop_all()
	_p.set_slow(100)


func _presets() -> void:
	_p._books.clear()
	for i in FxSettings.AIM_PRESET_NAMES.size():
		FxSettings.apply_aim_preset(i)
		await _spin_up()
		await _wait_usec(300000)
		var assist: Vector4 = _cab.reel_views[0]._mat.get_shader_parameter("aim_assist")
		var visual := i in [1, 3, 4]
		_check(FxSettings.aim_preset() == i and (assist != Vector4.ZERO) == visual and _p.game.aim_window_percent == (FxSettings.AIM_PRESET_WIDTH if i == 4 else 100), "%s に切り替わる" % FxSettings.AIM_PRESET_NAMES[i])
		await _stop_all()
		_check(_p.stats_of_preset(i) != null and _p.stats_of_preset(i).count() == 3, "%s の記録は別に数える" % FxSettings.AIM_PRESET_NAMES[i])
	var s := _p.stats()
	_check(AimStats.mean_of(s.records, "laps") >= 0.0 and AimStats.mean_of(s.records, "spin_usec") > 500000.0 and AimStats.all_perfect(s.records)[1] == 1, "見送った周・操作の時間・ALL PERFECT の分母を数える")
	var text := _p.export_stats()
	_check(text.count("\n") >= 5, "設定ごとの表を書き出せる（%d 行）" % (text.count("\n") + 1))
	FxSettings.aim_chain = true
	_check(FxSettings.aim_preset() == -1, "連続で広げる設定は、A〜E のどれでもない")
	await _spin_up()
	var out := OS.get_cmdline_user_args()
	if out.size() > 0:
		DirAccess.make_dir_recursive_absolute(out[0])
		_p.view.rebuild_options()
		await _shot(out[0] + "/lab.jpg")
		await _stop_all()
		FxSettings.apply_aim_preset(4)
		AimPractice.open_lab = false
		_p.view.rebuild_options()
		await _shot(out[0] + "/practice.jpg")
	else:
		await _stop_all()
	var panels := _p.view.get_children()
	for lab: bool in [true, false]:
		AimPractice.open_lab = lab
		_p.view.rebuild_options()
		await _frames(3)
		_check(panels.all(func(c: Control) -> bool: return Rect2(0, 0, 1920, 1080).encloses(c.get_global_rect())), "%sのページが画面に収まる %s" % ["検証" if lab else "練習", panels.map(func(c: Control) -> Rect2: return c.get_global_rect())])
	FxSettings.apply_aim_preset(0)
	AimPractice.open_lab = false


func _guide(reel: int) -> int:
	return AimPath.guide_index(_m.config.strips[reel], _p.marking.glow_for(reel, _p.game.rules))


func _key(code: Key) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = true
	Input.parse_input_event(e)
	var up := e.duplicate() as InputEventKey
	up.pressed = false
	Input.parse_input_event(up)


func _spin_up() -> void:
	await _until(func() -> bool: return _m.state == SlotMachine.State.IDLE and _p.game.can_play())
	await _frames(2)
	_cab.pull_lever()
	await _until(func() -> bool: return _m.state == SlotMachine.State.READY)
	await _frames(1)


func _stop_all() -> void:
	for r in 3:
		_cab.press_stop(r)
	await _until(func() -> bool: return _m.state == SlotMachine.State.IDLE)
	await _frames(3)


func _wait_usec(usec: int) -> void:
	var to := _cab.seen_usec() + usec
	await _until(func() -> bool: return _cab.seen_usec() >= to)


func _until(cond: Callable) -> void:
	var limit := Time.get_ticks_msec() + 15000
	while not cond.call() and Time.get_ticks_msec() < limit:
		await get_tree().process_frame


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(path: String) -> void:
	await _frames(4)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg(path, 0.93)

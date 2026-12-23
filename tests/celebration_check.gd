extends Node
## 祝福演出の自動確認: 無音と同期（合成した PCM を直接しらべる）、最上位の専用音、調整の効き方、
## 本編への組み込み（解放まで結果を見せない・終わったら元へ戻る・途中でやめられる）、結果と乱数に触れないこと。
## 実行: godot --headless --path . res://tests/celebration_check.tscn
## 耳で聴く確認ではない。

var _fail := 0


func _ready() -> void:
	get_tree().create_timer(150.0, true, false, true).timeout.connect(func() -> void:
		print("celebration_check: TIMEOUT")
		get_tree().quit(1))
	_run.call_deferred()


func _check(cond: bool, what: String) -> void:
	print("%s %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		_fail += 1


func _run() -> void:
	CelebrationTuning.load_once()
	CelebrationTuning.reset()        # 手元で保存した調整に左右されない（ファイルは変えない）
	_scores()
	await _voices()
	await _game()
	print("celebration_check: %s" % ("すべて通過" if _fail == 0 else "%d 件失敗" % _fail))
	get_tree().quit(1 if _fail > 0 else 0)


## 時刻表: 静止は必ず 200ms 以上、最上位は専用の音だけ、短縮しても守る。
func _scores() -> void:
	for tier in CelebrationScore.TIERS:
		if tier == &"normal":
			continue
		for short: bool in [false, true]:
			var s := CelebrationScore.build(tier, &"", short)
			_check(s.phases.size() == 6 and s.release - s.still_at >= 0.2 - 0.0001, "%s%s: 静止 %.0fms" % [tier, "（短縮）" if short else "", (s.release - s.still_at) * 1000.0])
			var falls := s.lamps_off.size() == 3 and s.lamps_off[2] < s.cut_at and s.cut_at < s.still_at
			_check(falls if tier != &"bar" else s.lamps_off.is_empty(), "%s: %s" % [tier, "灯りが 3 つ順に落ちる" if tier != &"bar" else "灯りは落ちない"])
			_check(s.blackout == (tier not in [&"bar", &"seven"]), "%s: 画面が%s" % [tier, "プツンと消える" if s.blackout else "消えない"])
			_check(s.hits.size() >= (2 if short else 3), "%s: 祝福の着地 %d 回" % [tier, s.hits.size()])
	# 格が上がるほど、長く、闇が深い（RUSH 突入は虹 7 の手前の格）
	var before: CelebrationScore = null
	for tier: StringName in [&"normal", &"bar", &"seven", &"rush", &"rainbow", &"upper", &"top"]:
		var s := CelebrationScore.build(tier)
		_check(before == null or (s.end > before.end and s.release - s.still_at >= before.release - before.still_at - 0.0001), "%s: 全体 %.2f 秒、静止 %.2f 秒（下の格より長い）" % [tier, s.end, s.release - s.still_at])
		before = s
	var cut_of := func(s: CelebrationScore) -> int: return s.segments.filter(func(g: Dictionary) -> bool: return String(g.file).contains("_cut_")).size()
	_check(cut_of.call(CelebrationScore.build(&"seven")) == 0 and cut_of.call(CelebrationScore.build(&"rush", &"seven")) == 1, "プツンの音は、赤 7 だけでは鳴らず、赤 7 から RUSH では鳴る")
	var used: Dictionary = {}
	for tier in CelebrationScore.TIERS:
		for seg in CelebrationScore.build(tier).segments:
			used[seg.file] = (used.get(seg.file, []) as Array) + [tier]
	var shared := 0
	for f: String in used:
		if (used[f] as Array).has(&"top") and (used[f] as Array).size() > 1:
			shared += 1
	_check(shared == 0, "最上位 RUSH の音源は、ほかの段階と共用していない")
	CelebrationTuning.phases[&"rush"] = PackedFloat32Array([0.8, 1.0, 0.05, 0.4, 2.1, 1.5])
	_check(CelebrationScore.build(&"rush").phases[2] >= 0.2, "調整しても静止は 200ms より短くならない")
	CelebrationTuning.reset()


func _peak(wav: AudioStreamWAV, from: float, to: float) -> int:
	if to <= from:
		return 0
	var frame := 4 if wav.stereo else 2
	var piece := wav.data.slice(maxi(roundi(from * 48000.0), 0) * frame, maxi(roundi(to * 48000.0), 0) * frame)
	var top := 0
	for i in range(0, piece.size() - 1, 2):
		top = maxi(top, absi(piece.decode_s16(i)))
	return top


## 合成した音: 静止の間は全層が完全な 0、解放の瞬間に全層がそろって立ち上がる。
func _voices() -> void:
	var v := CelebrationVoices.new()
	add_child(v)
	for combo: Array in [[&"bar", &""], [&"seven", &""], [&"rainbow", &""], [&"rush", &"seven"], [&"upper", &"rainbow"], [&"top", &""]]:
		for ms: float in [0.0, -80.0, 80.0]:
			for layer in CelebrationScore.layers():
				CelebrationTuning.layer_ms[layer] = ms
			var s := CelebrationScore.build(combo[0], combo[1])
			v.prepare(s)
			var still := 0
			var lock := 0
			var onset := 0
			for p in v._players:
				still = maxi(still, _peak(p.stream, s.still_at, s.release - 0.041))
				lock = maxi(lock, _peak(p.stream, s.release - 0.04 + maxf(ms, 0.0) / 1000.0, s.release))
				onset = maxi(onset, _peak(p.stream, s.release + maxf(ms, 0.0) / 1000.0, s.release + maxf(ms, 0.0) / 1000.0 + 0.005))
			var tag := "%s%s ずれ %+.0fms" % [combo[0], "←%s" % combo[1] if combo[1] != &"" else "", ms]
			_check(still == 0, "%s: 静止は完全な無音（最大 %d）" % [tag, still])
			_check(onset > 3000, "%s: 解放から 5ms 以内に衝撃（最大 %d）" % [tag, onset])
			_check(ms > 0.0 or lock > 300, "%s: 直前にロック解除音（最大 %d）" % [tag, lock])
	CelebrationTuning.reset()
	# 単独再生と消音
	v.set_solo(&"beam", true)
	_check(v.is_audible(&"beam") and not v.is_audible(&"sub"), "単独再生はその層だけを残す")
	v.clear_solo()
	v.set_mute(&"beam", true)
	_check(not v.is_audible(&"beam") and v.is_audible(&"sub"), "消音はその層だけを消す")
	v.queue_free()
	await get_tree().process_frame


func _result(symbol: StringName, dealt: int, bonus: StringName) -> Dictionary:
	return {"wins": [{"symbol": symbol, "line": 0}] as Array[Dictionary], "grade_percent": 100, "grade_name": "GOOD", "line_bonus": 1,
		"jackpot": bonus == &"seven", "bonus": bonus, "enemy_events": [] as Array[Dictionary], "turn": 1,
		"player_events": [{"type": &"damage_enemy", "amount": dealt, "blocked": 0, "symbol": symbol, "line": 0}] as Array[Dictionary]}


func _snap(rank: int) -> Dictionary:
	return {"active": true, "mode": 1, "rush_name": "RUSH", "rank": rank, "continue_bp": 7000, "setting": 1, "chain": 0, "stock": 2, "stock_max": 5,
		"total_damage": 0, "attack_percent": 200, "second_wind_available": true, "second_wind_left": 0}


## 虹 7: テンパイは専用の音、成立は衝撃波 → 暗闇の魔法陣 → 光柱。暗闇の最後の 200ms は動かない。
func _rainbow(main: Node) -> void:
	var cab: Cabinet3D = main.stage.cabinet
	var cfg := cab.config
	var state := [main.rng.game.state, main.rng.effect.state, main.rng.announce.state]
	var info: Array[Dictionary] = cab.last_stop_info.duplicate()
	var strips: Array = cfg.strips.map(func(s: ReelStrip) -> Array: return s.symbols.duplicate())
	for symbol: StringName in [&"rainbow_seven", &"seven"]:
		for r in 2:
			cfg.strips[r].symbols[5] = symbol
			cab.last_stop_info[r] = {"target_index": 5}
		cab.machine.reels[2].state = ReelModel.State.RUNNING
		main._check_reach(1, {})
		var special := symbol == &"rainbow_seven"
		_check(AudioManager._loops.has(&"rainbow_reach_loop") == special and AudioManager._loops.has(&"heartbeat") != special, "%s のテンパイは%s" % [symbol, "専用の予告音" if special else "いつもの音"])
		main.win_fx.set_reach(false)
		_check(not AudioManager._loops.has(&"rainbow_reach_loop") and not main.win_fx.rainbow._on, "テンパイが終わると音も縁の光も止まる")
	cab.machine.reels[2].state = ReelModel.State.STOPPED
	for r in 3:
		cfg.strips[r].symbols.assign(strips[r])
	cab.last_stop_info = info
	var fx: CelebrationFx = main.celebration.fx
	var get_p := func(key: String) -> float: return float(fx._screen.get_shader_parameter(key))
	for combo: Array in [[&"rainbow", &""], [&"upper", &"rainbow"], [&"rush", &"seven"]]:
		for short: bool in [false, true]:
			var s := CelebrationScore.build(combo[0], combo[1], short)
			var seven: bool = s.lead_tier == &"rainbow"
			var tag := "%s%s%s" % [combo[0], "←%s" % combo[1] if combo[1] != &"" else "", "（短縮）" if short else ""]
			fx.prepare(s)
			fx.apply(0.1)
			_check((get_p.call("seven_wave_power") > 0.0) == seven, "%s: 揃った瞬間の虹の衝撃波は%s" % [tag, "出る" if seven else "出ない"])
			fx.apply(s.cut_at)
			_check(get_p.call("seven_wave_power") == 0.0, "%s: 衝撃波は暗転の前に終わる" % tag)
			fx.apply(s.release - 0.2)
			var a: float = get_p.call("omen_open")
			fx.apply(s.release - 0.001)
			_check(a >= 0.999 and get_p.call("omen_open") >= 0.999 and get_p.call("pillar") == 0.0, "%s: 解放前の 200ms は動かない" % tag)
			fx.apply(s.release + 0.2)
			_check((get_p.call("pillar") > 0.5) == seven, "%s: 解放の光柱は%s" % [tag, "出る" if seven else "出ない"])
	fx.clear()
	_check(state == [main.rng.game.state, main.rng.effect.state, main.rng.announce.state], "虹 7 の演出は、ゲームの乱数に触れない")


## 本編: main_3d に作りものの結果を渡し、見せ方だけが動くことを確かめる。
func _game() -> void:
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.seed_value = 20261222
	main.play_intro = false
	add_child(main)
	await get_tree().create_timer(0.3).timeout
	var game: SlotGame = main.game
	var cel: CelebrationDirector = main.celebration
	var home: Vector3 = main.stage.camera.position
	var fov: float = main.stage.camera.fov
	# どの結果でどの演出になるか
	var pick := func(bonus: StringName, entry: int, tier: WinFx.Tier) -> Array: return main._celebration_for({"bonus": bonus}, entry, tier)
	_check(pick.call(&"", -1, WinFx.Tier.HIT) == [&"normal", &""], "通常当たり → 通常")
	_check(pick.call(&"", -1, WinFx.Tier.NONE) == [], "ハズレ → 演出なし")
	_check(pick.call(&"bar", -1, WinFx.Tier.JACKPOT) == [&"bar", &""], "BAR → BAR")
	_check(pick.call(&"seven", 0, WinFx.Tier.JACKPOT) == [&"rush", &"seven"], "赤7 で突入 → 赤7 から RUSH へ 1 本")
	_check(pick.call(&"rainbow_seven", 1, WinFx.Tier.JACKPOT) == [&"upper", &"rainbow"], "虹7 で上位へ → 虹7 から上位 RUSH")
	_check(pick.call(&"", 2, WinFx.Tier.NONE) == [&"top", &""], "最上位 → 専用")
	await _rainbow(main)
	# 赤 7 で RUSH に入る流れ
	var before := [game.battle.enemy_hp, game.battle.player_hp, game.spins_left, game.phase, main.rng.game.state, main.rng.effect.state, main.rng.announce.state]
	var released := [false]
	cel.released.connect(func() -> void: released[0] = true, CONNECT_ONE_SHOT)
	main.rush_fx.on_changed(_snap(1))
	main.rush_fx.on_event({"type": &"rush_enter", "rank": 1})
	main._on_turn_resolved(_result(&"seven", 80, &"seven"))
	_check(cel.is_playing() and cel.score.tier == &"upper", "上位 RUSH の演出が始まる")
	var early := false
	var froze := false
	var dark_world := 0.0
	while not released[0]:
		early = early or main.rush_fx._panel.visible or main.rush_world.current_stage > 0 or main.win_fx._count_label.visible
		if cel.time >= cel.score.still_at and cel.time < cel.score.release:
			froze = froze or main.time_director.get_scale(TimeDirector.WORLD) == 0.0
			dark_world = minf(dark_world, AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"World")))
		await get_tree().process_frame
	_check(not early, "解放までは、RUSH の表示・世界の変化・ダメージを出さない")
	_check(froze, "静止の間は世界の時間が止まる")
	_check(dark_world <= -60.0, "静止の間は BGM・効果音のバスも無音（%.0f dB）" % dark_world)
	_check(main.rush_fx._panel.visible and main.rush_world.current_stage >= 3 and main.win_fx._count_label.visible, "解放と同時に RUSH の表示・世界・ダメージが出る")
	await cel.finished
	await get_tree().process_frame
	_check(AudioManager.current_bgm() == &"bgm_heavens", "余韻のうちに上位 RUSH の BGM へ変わっている")
	_check(is_zero_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"World"))), "終わると音量が元へ戻る")
	_check(main.time_director.get_scale(TimeDirector.WORLD) == 1.0 and Engine.time_scale == 1.0, "終わると時間の速さが元へ戻る")
	_check(main.stage.camera.position.is_equal_approx(home) and is_equal_approx(main.stage.camera.fov, fov), "終わるとカメラが元の位置へ戻る")
	_check(main.rush_world.domain == 1, "上位 RUSH の空が残る")
	var after := [game.battle.enemy_hp, game.battle.player_hp, game.spins_left, game.phase, main.rng.game.state, main.rng.effect.state, main.rng.announce.state]
	_check(before == after, "演出の前後で、戦闘の状態と進行用・効果用・告知用の乱数が変わらない")
	# 通常当たり: 短い演出が鳴り、進行は待たせない
	main._on_turn_resolved(_result(&"sword", 9, &""))
	_check(cel.is_playing() and cel.score.tier == &"normal" and main.win_fx._count_label.visible, "通常当たりは短い演出と一緒に数字がすぐ出る")
	cel.on_lever()
	_check(not cel.is_playing(), "レバーを引くと通常当たりの余韻を片付ける")
	var miss := _result(&"sword", 0, &"")
	miss.wins = [] as Array[Dictionary]
	miss.player_events = [] as Array[Dictionary]
	main._on_turn_resolved(miss)
	_check(not cel.is_playing(), "ハズレでは何も鳴らない")
	# 途中でやめる（やり直し）
	main.rush_fx.reset()
	main._on_turn_resolved(_result(&"bar", 30, &"bar"))
	await get_tree().create_timer(0.5).timeout
	main._restart()
	await get_tree().process_frame
	_check(not cel.is_playing() and not main._on_celebrated.is_valid() and not cel.fx._rect.visible, "やり直すと演出が片付く")
	_check(main.stage.camera.position.is_equal_approx(home) and is_zero_approx(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"World"))), "やり直すとカメラと音量も戻る")
	_check(main.rush_world.domain == 0, "RUSH が片付くと専用の空も消える")
	main.queue_free()
	await get_tree().process_frame

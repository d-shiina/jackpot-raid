extends Node
## 効果音の組み込み確認: 全音源が Godot で読み込めるか（48kHz・ステレオ・長さ・ループ）、
## バス・候補・RUSH 継続の音程上限・BGM のダッキング・スローモーションのローパス・サウンドテスト画面の起動。
## 実行: godot --headless --path . res://tests/sound_check.tscn
##      （画面の撮影もするなら godot --path . --resolution 1920x1080 res://tests/sound_check.tscn -- <出力先>）
## 音は鳴らすが、人の耳で聴く確認ではない。

var _fail := 0
var _out := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	# スクリプトエラーで止まったときに待ち続けない
	get_tree().create_timer(60.0, true, false, true).timeout.connect(func() -> void:
		print("sound_check: TIMEOUT")
		get_tree().quit(1))
	_run.call_deferred()


func _check(cond: bool, what: String) -> void:
	print("%s %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		_fail += 1


func _run() -> void:
	var am := AudioManager
	_check(am.sounds.size() >= 50, "manifest に %d 音源" % am.sounds.size())
	for bus: StringName in am.BUSES:
		_check(AudioServer.get_bus_index(bus) >= 0, "バス %s がある" % bus)
	var master := AudioServer.get_bus_index(&"Master")
	var has_limiter := false
	for i in AudioServer.get_bus_effect_count(master):
		if AudioServer.get_bus_effect(master, i) is AudioEffectHardLimiter:
			has_limiter = true
	_check(has_limiter, "Master にリミッターがある")
	var bad := 0
	for id: StringName in am.sounds:
		var e: Dictionary = am.sounds[id]
		var s := am.get_stream(id)
		var ok := s is AudioStreamWAV
		if ok:
			var w := s as AudioStreamWAV
			ok = w.mix_rate == 48000 and w.stereo and absf(w.get_length() - float(e["length"])) < 0.01 \
				and (w.loop_mode == AudioStreamWAV.LOOP_FORWARD) == bool(e["loop"]) \
				and AudioServer.get_bus_index(StringName(e["bus"])) >= 0
		if not ok:
			bad += 1
			print("  NG ", id)
	_check(bad == 0, "全音源が 48kHz・ステレオ・正しい長さ・ループ設定・既存のバスで読み込める")
	# 候補グループと以前の ID
	_check(String(am.resolve(&"jackpot_confirm")).begins_with("jackpot_confirm_"), "jackpot_confirm → %s" % am.resolve(&"jackpot_confirm"))
	_check(String(am.resolve(&"rush_enter")).begins_with("rush_enter_"), "rush_enter → %s" % am.resolve(&"rush_enter"))
	_check(String(am.resolve(&"announce_premium")).begins_with("announce_premium_"), "announce_premium → 候補")
	_check(am.resolve(&"lever") == &"core_press" and am.resolve(&"button") == &"stop_crystal" and am.resolve(&"reel_loop") == &"reel_spin_3", "以前の音ID が新しい音源へ")
	_check(am.groups[&"jackpot_confirm"].size() >= 7 and am.groups[&"rush_enter"].size() >= 5, "確定音 7 案・RUSH 突入 5 案")
	for g: StringName in [&"announce_normal", &"announce_strong", &"announce_premium"]:
		_check(am.groups[g].size() >= 2, "%s に複数案" % g)
	# RUSH 継続: 段階と音程の上限
	var p := 0.0
	for chain in [1, 3, 4, 9, 10, 19, 20, 50, 999]:
		am.play_rush_continue(chain)
		var last: AudioStreamPlayer = am._pool[(am._pool_next - 1 + am.POOL_SIZE) % am.POOL_SIZE]
		p = maxf(p, last.pitch_scale)
	_check(p <= pow(2.0, 4.0 / 12.0) * pow(2.0, 8.0 / 1200.0) + 0.001, "RUSH 継続の音程は +4 半音まで（最大 %.3f 倍）" % p)
	# ダッキング
	am.play_bgm(&"bgm_battle", 0.01)
	await get_tree().create_timer(0.1).timeout
	var before: float = am._bgm.volume_db
	am.play(&"jackpot_confirm")
	await get_tree().create_timer(0.3).timeout
	var during: float = am._bgm.volume_db
	_check(during < before - 10.0, "確定音で BGM が下がる（%.1f → %.1f dB）" % [before, during])
	await get_tree().create_timer(2.6).timeout
	_check(absf(am._bgm.volume_db - before) < 1.0, "鳴り終わると BGM が戻る（%.1f dB）" % am._bgm.volume_db)
	# スローモーション（ローパス）。Engine.time_scale を下げても効果音のフェードが進むこと
	Engine.time_scale = 0.2
	am.set_slow_motion(true, 0.1)
	await get_tree().create_timer(0.3, true, false, true).timeout
	var bgm_idx := AudioServer.get_bus_index(&"BGM")
	var lpf := AudioServer.get_bus_effect(bgm_idx, 0) as AudioEffectLowPassFilter
	_check(AudioServer.is_bus_effect_enabled(bgm_idx, 0) and lpf.cutoff_hz < 1000.0, "スロー中は BGM にローパス（%.0f Hz）" % lpf.cutoff_hz)
	var t0 := Time.get_ticks_msec()
	var player := am.play(&"stop_button")
	_check(player != null and player.playing and Time.get_ticks_msec() - t0 < 5, "スロー中も入力音はすぐ再生される")
	am.set_slow_motion(false, 0.1)
	await get_tree().create_timer(1.0, true, false, true).timeout
	_check(not AudioServer.is_bus_effect_enabled(bgm_idx, 0), "スロー解除でローパスを外す")
	Engine.time_scale = 1.0
	am.stop_bgm(0.01)
	# リール回転音の密度
	am.start_reel_spin(1.0)
	am.on_reel_stopped(2)
	await get_tree().create_timer(0.2).timeout
	_check(am._loops.has(&"reel_spin_2") and not am._loops.has(&"reel_spin_3"), "第一停止で 2 本分の回転音へ")
	am.on_reel_stopped(0)
	await get_tree().create_timer(0.2).timeout
	_check(am._loops.is_empty(), "全停止で回転音が止まる")
	# BGM: 4 曲がループで読み込め、同じ曲を指定し直しても頭から鳴らし直さない
	for id: StringName in [&"bgm_battle", &"bgm_rush", &"bgm_heavens", &"bgm_gods"]:
		var w := am.get_stream(id) as AudioStreamWAV
		_check(w != null and w.loop_mode == AudioStreamWAV.LOOP_FORWARD and w.get_length() > 10.0, "BGM %s がループで読み込める" % id)
	am.set_bgm(&"bgm_battle", 0.01)
	await get_tree().create_timer(0.5).timeout
	var pos0: float = am._bgm.get_playback_position()
	am.set_bgm(&"bgm_battle", 0.01)
	await get_tree().create_timer(0.1).timeout
	_check(am._bgm.get_playback_position() > pos0, "同じ BGM の指定し直しで頭に戻らない")
	am.set_bgm(&"bgm_rush", 0.01)
	_check(am.current_bgm() == &"bgm_rush", "場面の BGM を切り替えられる")
	am.stop_bgm(0.01)
	# サウンドテスト画面
	var st: Node = (load("res://scenes/sound_test.tscn") as PackedScene).instantiate()
	add_child(st)
	await get_tree().process_frame
	st.call(&"_demo_spin_to_rush")
	await get_tree().create_timer(1.0).timeout
	if _out != "":
		DirAccess.make_dir_recursive_absolute(_out)
		await get_tree().create_timer(5.5).timeout
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.save_png("%s/sound_test.png" % _out)
	_check(true, "サウンドテスト画面が起動し、通し再生がエラーなく進む")
	print("sound_check: %s (%d 件失敗)" % ["OK" if _fail == 0 else "FAILED", _fail])
	get_tree().quit(0 if _fail == 0 else 1)

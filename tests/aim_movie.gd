extends Node
## 目押しの補助の比較動画: 本番の画面で 1 回転させ、決めたずれで 3 本を止める（音つき）。
## 使い方: godot --path . --resolution 1280x720 --write-movie <出力.avi> --fixed-fps 60 res://tests/aim_movie.tscn -- <A|B|C|D|E> [ずれms 例 6,-8,4] [絵柄] [止めるまでに見送る秒] [予兆音の番号 1〜3] [先行ms] [cueonly]
## cueonly を付けると予兆音だけを鳴らし、3D を粗く描く（音の時刻の検査用）。
## 止めるのは自動（人が遊んだ記録ではない）。回転・判定・音は本番と同じところを通る。
## 音の検査のために、予兆音の予定時刻と中心へ来た時刻を、動画の先頭からの秒で書き出す（tools/audio/check_aim_cue.py）。

var _main: Node
var _cab: Cabinet3D


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var preset := "ABCDE".find(a[0]) if a.size() > 0 else 4
	var errs := (a[1] if a.size() > 1 else "6,-8,4").split(",")
	var symbol := StringName(a[2] if a.size() > 2 else "sword")
	var watch := float(a[3]) if a.size() > 3 else 1.0
	_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	_main.run_enabled = false
	_main.play_intro = false
	_main.save_path = ""
	_main.seed_value = 5
	add_child(_main)
	_cab = _main.stage.cabinet
	FxSettings.apply_aim_preset(preset)
	FxSettings.reel_speed_mode = SlotConfig.SPEED_DEFAULT
	FxSettings.input_offset_ms = 0
	if a.size() > 4 and int(a[4]) > 0:
		FxSettings.aim_cue = int(a[4])
	if a.size() > 5:
		FxSettings.aim_cue_lead_ms = int(a[5])
	var g: SlotGame = _main.game
	g.set_character(CharacterKit.load_id(&"explorer"))
	g.start_run()
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var label := GameTheme.label(FxSettings.AIM_PRESET_NAMES[preset] + ("　" + FxSettings.AIM_CUE_NAMES[FxSettings.aim_cue] if FxSettings.aim_cue > 0 else ""), &"heading", GameTheme.HILITE)
	label.position = Vector2(26, 20)
	layer.add_child(label)
	for v: Viewport in _main.find_children("*", "SubViewport", true, false) + [get_window()]:   # ソフトウェア描画でも数分で書き出せるように、輪郭の処理を省く
		v.msaa_3d = Viewport.MSAA_DISABLED
		v.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		v.scaling_3d_scale = 0.1 if a.has("cueonly") else 0.6
	if a.has("cueonly"):
		for i in range(1, AudioServer.bus_count):
			AudioServer.set_bus_mute(i, true)
		for p in _main.aim_assist._players:
			p.bus = &"Master"
	await _frames(20)
	_main.stage.lcd.set_running(false)   # 奥の戦場は最後の 1 枚で止める（書き出しを速くするため。リールの絵は変わらない）
	_main.marking.clear()
	_main.marking.toggle(symbol)
	await _frames(10)
	var m := _cab.machine
	_main.aim_assist.cue_played.connect(func(beat: int, reel: int, target: int, _from: float) -> void:
		print("cue %d reel %d sound %.4f" % [beat, reel, _movie_sec(target)]))
	_cab.pull_lever()
	while m.state != SlotMachine.State.READY:
		await get_tree().process_frame
	var at := _cab.seen_usec() + int(watch * 1e6)
	for r in 3:
		var strip: ReelStrip = m.config.strips[r]
		var i := AimPath.guide_index(strip, _main.marking.glow_for(r, g.rules))
		var center := at + AimPath.wait_usec(AimPath.remain_mk(strip, i, m.reels[r].pos_mk_at(at)), 0, m.reels[r].cruise_speed(), strip.length())
		print("center reel %d %.4f" % [r, _movie_sec(center)])
		var press := center + roundi(float(errs[r]) * 1000.0)
		while _cab.seen_usec() + 8333 < press:
			await get_tree().process_frame
		_cab.press_stop(r, press)
		at = press + 350000
	for f in 100:
		await get_tree().process_frame
	get_tree().quit()


## 筐体の時刻 → 動画の先頭からの秒。
func _movie_sec(usec: int) -> float:
	return Engine.get_process_frames() / 60.0 + (usec - _cab.seen_usec()) / 1e6


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

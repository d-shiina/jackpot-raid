extends Node
## 虹 7 の流れ（回転 → 1 本ずつ停止して粒が舞う → テンパイ → 成立 → 祝福演出）を音つきの動画に書き出す。
## 使い方: godot --path . --resolution 960x540 --write-movie <出力.avi> --fixed-fps 30 res://tests/rainbow_seven_movie.tscn -- [upper|rainbow]
## リールの位置は決めたとおりに動かすだけで、抽選も停止の判定も通さない（見せ方の確認用）。

const RAINBOW := &"rainbow_seven"
const STOPS := [1.2, 2.1, 4.6]          # 止まる時刻（秒）

var _main: Node
var _cab: Cabinet3D
var _t := -0.3
var _stopped := 0
var _spin := false


func _ready() -> void:
	_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	_main.run_enabled = false
	_main.seed_value = 20261221
	_main.play_intro = false
	add_child(_main)
	_cab = _main.stage.cabinet
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var tier := StringName(args[0]) if args.size() > 0 else &"upper"
	for i in 6:
		await get_tree().process_frame
	for r in 3:
		_cab.reel_views[r].strip.symbols[_cab.strip_index_at(r, 0)] = RAINBOW
		_cab.reel_views[r].clear_highlights()
	_cab.set_process(false)
	_spin = true
	AudioManager.play(&"core_press")
	AudioManager.start_reel_spin()
	while _stopped < 3:
		await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout
	_main.stage.director.play_win([{"line": 1, "symbol": RAINBOW}])
	_main.win_fx.set_reach(false)
	print("celebration frame=%d" % Engine.get_process_frames())
	if tier == &"rainbow":
		_main.celebration.play(&"rainbow")
	else:
		_main.celebration.play(tier, &"rainbow")
	await _main.celebration.finished
	await get_tree().create_timer(0.4).timeout
	get_tree().quit()


func _process(delta: float) -> void:
	if not _spin:
		return
	_t += delta
	var speed := _cab.machine.koma_per_sec()
	for r in range(_stopped, 3):
		var home := float(_cab.machine.reels[r].stopped_index())
		var left: float = STOPS[r] - _t
		if left <= 0.0:
			_cab.reel_views[r].display(home, 0.0)
			_cab.reel_views[r].play_stop_bounce()
			AudioManager.play_reel_stop(r, r == 2)
			AudioManager.on_reel_stopped(2 - r)
			_main.win_fx.rainbow._on_reel_stopped(r, 0)
			_stopped += 1
			if _stopped == 2:
				_main.win_fx.set_reach(true, true)
		else:
			_cab.reel_views[r].display(home - left * speed, speed)

extends Node
## PERFECT 魔法陣の静止画。段階ごとに、演出の時計だけを決まった刻みで進めて撮る（描画の速さに左右されない）。
## 実行: godot --path . --resolution 1280x720 res://tests/sigil_look.tscn -- <出力先> [撮る名前,…]

const DT := 1.0 / 60.0

var _out := "/tmp"
var _only := PackedStringArray()
var _main: Node


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	if args.size() > 1:
		_only = args[1].split(",")
	_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	_main.run_enabled = false
	_main.seed_value = 20261222
	_main.play_intro = false
	add_child(_main)
	_run.call_deferred()


func _run() -> void:
	for i in 4:
		await get_tree().process_frame
	var s: PerfectSigil = _main.sigil
	s.set_process(false)
	s.local = true
	s.begin_spin()
	_main.stage.cabinet.pull_lever()
	s.on_stop(true)
	await _to(s, 0.25)
	await _shot("1_outer_early")
	await _to(s, 1.2)
	await _shot("2_outer")
	s.on_stop(true)
	await _to(s, 0.3)
	await _shot("3_inner_early")
	await _to(s, 2.2)
	await _shot("4_inner")
	s._reels_still = true
	s.on_stop(true)
	for t: Array in [[0.06, "5_lock"], [0.22, "6_still"], [0.33, "7_release"], [0.40, "8_burst"], [0.55, "9_title"], [0.80, "a_strike"], [1.15, "b_scatter"]]:
		await _to(s, t[0])
		await _shot(t[1])
	s.clear()
	s.begin_spin()
	s.on_stop(true)
	await _to(s, 1.0)
	s.on_stop(true)
	await _to(s, 1.0)
	s.on_stop(false)
	await _to(s, 0.25)
	await _shot("c_break")
	get_tree().quit()


## いまの段階の t 秒まで進める。粒は GPU の時計なので、撮る前に同じだけ進めておく。
func _to(s: PerfectSigil, t: float) -> void:
	while s.time < t and s.state != PerfectSigil.State.IDLE:
		s._last_usec = Time.get_ticks_usec() - roundi(DT * 1000000.0)
		s._process(DT)
	await get_tree().process_frame


func _shot(shot: String) -> void:
	if not _only.is_empty() and not _only.has(shot.left(1)):
		return
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_png("%s/%s.png" % [_out, shot])
	print("shot ", shot)

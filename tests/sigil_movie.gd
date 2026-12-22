extends Node
## PERFECT 魔法陣を、本編の画面・本物の回転のまま音つきの動画に書き出す。停止の時刻は SigilDemo が決める。
## 実行: godot --path . --resolution 1280x720 --write-movie <出力.avi> --fixed-fps 30 res://tests/sigil_movie.tscn -- <番号,…> [停止の間隔]
## 番号は 1〜7（SigilDemo.CASES）。標準出力に、各段階のコマ番号を書く（映像と音の同期の確認用）。

const CLEAR := 60.0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var which := args[0].split(",") if args.size() > 0 else PackedStringArray(["3"])
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.seed_value = 20261222
	add_child(main)
	var demo: SigilDemo = main.sigil_demo
	demo.finish_open = true
	if args.size() > 1:
		demo.gap = float(args[1])
	var sigil: PerfectSigil = main.sigil
	var zero := Engine.get_process_frames()
	var say := func(what: String) -> void: print("%s frame=%d" % [what, Engine.get_process_frames() - zero])
	sigil.advanced.connect(func(step: int) -> void: say.call("step%d" % step))
	sigil.broken.connect(func(_s: int) -> void: say.call("broken"))
	sigil.released.connect(func(_c: Vector3) -> void: say.call("released"))
	sigil.struck.connect(func() -> void: say.call("struck"))
	sigil.handed_off.connect(func() -> void: say.call("handed_off"))
	main.game.reel_graded.connect(func(r: int, _s: int, g: String) -> void: say.call("  reel%d %s" % [r, g]))
	main.game.turn_resolved.connect(func(res: Dictionary) -> void: say.call("  resolved wins=%d bonus=%s" % [res.wins.size(), res.bonus]))
	var note := _note()
	await _wait(1.0)
	for w in which:
		main._restart()
		note.text = "%s　%s" % [w, SigilDemo.CASES[int(w) - 1][0]]
		await _wait(0.3)
		say.call("case%s play=%s" % [w, demo.play(int(w))])
		await demo.case_finished
		var t := 0.0
		while t < CLEAR and (sigil.is_active() or main.game.phase == SlotGame.Phase.PLAYER_ATTACK):
			t += 0.1
			await _wait(0.1)
		await _wait(1.0)
	get_tree().quit(0)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


## どの回かを示す小さな見出し（動画だけ）。
func _note() -> Label:
	var layer := CanvasLayer.new()
	layer.layer = 40
	add_child(layer)
	var l := Label.new()
	l.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	l.position = Vector2(24, 20)
	l.add_theme_font_size_override("font_size", 30)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 8)
	layer.add_child(l)
	return l

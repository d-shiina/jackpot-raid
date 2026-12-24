extends Node
## 目視確認用: シーンを起動し、操作を再生しながらスクリーンショットを保存する。
## 使い方: godot --path . res://tests/capture.tscn -- <出力先ディレクトリ> [main|fx|main2d|fx2d]

var _out := "user://capture"
var _stage: Node
var _scene_root: Node


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	var which := args[1] if args.size() > 1 else "main"
	DirAccess.make_dir_recursive_absolute(_out)
	var paths := {"main": "res://scenes/main_3d.tscn", "fx": "res://scenes/fx_test_3d.tscn", "main2d": "res://scenes/main.tscn", "fx2d": "res://scenes/fx_test.tscn"}
	var path: String = paths.get(which, paths["main"])
	_scene_root = (load(path) as PackedScene).instantiate()
	add_child(_scene_root)
	_stage = _scene_root.get_node("SlotStage")
	_run.call_deferred(which)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_png("%s/%s.png" % [_out, name])
	print("shot ", name)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _run(which: String) -> void:
	var cab: Node = _stage.cabinet
	await _wait(0.5)
	await _shot("01_idle")
	cab.pull_lever()
	await _wait(0.12)
	await _shot("02_accel")
	await _wait(1.2)
	await _shot("03_spin")
	FxSettings.motion_blur_enabled = false
	await _wait(0.2)
	await _shot("04_spin_noblur")
	FxSettings.motion_blur_enabled = true
	cab.press_stop(0)
	await _wait(0.25)
	await _shot("05_stop_left")
	cab.forced_slip = 4
	cab.press_stop(2)
	cab.forced_slip = -1
	await _wait(0.5)
	cab.press_stop(1)
	await _wait(0.6)
	await _shot("06_all_stopped")
	print("result ", cab.machine.result_indices(), " ", cab.machine.visible_symbols())
	if which.begins_with("fx"):
		var dir: Node = _stage.director
		dir.play(&"glow")
		dir.play(&"lines" if which == "fx" else &"line")
		await _wait(0.5)
		await _shot("07_glow_line")
		await _wait(2.0)
		dir.play(&"backlight_off")
		await _wait(0.8)
		await _shot("08_backlight_off")
		await _wait(1.5)
		dir.play(&"sparks")
		dir.play(&"damage")
		dir.play(&"shake")
		await _wait(0.25)
		await _shot("09_sparks_damage")
		await _wait(1.5)
		cab.pull_lever(&"reverse", dir.start_fx_duration(&"reverse"))
		await _wait(0.75)
		await _shot("10_reverse")
		await _wait(2.5)
		for i in 3:
			cab.press_stop(i)
		await _wait(0.6)
		cab.pull_lever(&"freeze", dir.start_fx_duration(&"freeze"))
		await _wait(1.5)
		await _shot("11_freeze")
		await _wait(1.75)
		await _shot("12_freeze_release")
	get_tree().quit()

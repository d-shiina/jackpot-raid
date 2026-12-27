extends Node
## ランの画面（マップ・報酬・ショップ・休憩・イベント・リール改造・終わり）の静止画を撮る。
## 使い方: godot --path . --resolution 1920x1080 res://tests/run_ui_look.tscn -- <出力先>

var _out := "/tmp/runui"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.seed_value = 20261222
	main.play_intro = false
	main.save_path = ""
	add_child(main)
	_run.call_deferred(main)


func _shot(name: String) -> void:
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.linear_to_srgb()
	img.save_png("%s/%s.png" % [_out, name])
	print("saved ", name)


func _run(main: Node) -> void:
	var run: RunState = main.run
	await _shot("title")
	main.run_overlay.press_enter()
	main.run_overlay.character_screen.confirm()
	run = main.run
	main.pause_menu.open()
	await _shot("menu")
	main.pause_menu.close()
	var names := ["map", "battle", "reward", "shop", "rest", "event", "won", "lost"]
	for s in [RunState.Screen.MAP, RunState.Screen.REWARD, RunState.Screen.SHOP, RunState.Screen.REST, RunState.Screen.EVENT, RunState.Screen.RUN_WON, RunState.Screen.RUN_LOST]:
		run.screen = s
		run.changed.emit()
		await _shot(names[s])
	run.screen = RunState.Screen.MAP
	main.run_overlay._viewing_reels = true
	run.changed.emit()
	await _shot("reels")
	main.run_overlay._viewing_reels = false
	main.run_overlay._viewing_equipment = true
	run.changed.emit()
	await _shot("equipment")
	get_tree().quit()

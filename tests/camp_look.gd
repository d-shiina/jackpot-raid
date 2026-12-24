extends Node
## 野営地の画面の静止画（選択ごと）。解像度を変えて撮る。
## 使い方: godot --path . --resolution 1920x1080 res://tests/camp_look.tscn -- <出力先> <名前の接尾辞>

var _out := "/tmp/camp"
var _tag := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	if args.size() > 1:
		_tag = args[1]
	DirAccess.make_dir_recursive_absolute(_out)
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.seed_value = 20261222
	main.play_intro = false
	main.save_path = ""
	main.show_title = false
	add_child(main)
	_run.call_deferred(main)


func _shot(name: String) -> void:
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.linear_to_srgb()
	img.save_png("%s/%s%s.png" % [_out, name, _tag])
	print("saved ", name, " ", img.get_size())


func _run(main: Node) -> void:
	var run: RunState = main.run
	run.skip_rewards()
	run.hp = 42
	run.loadout.equip(run.loadout.add_item(&"thunder_button"), &"button_left")
	run.screen = RunState.Screen.REST
	run.changed.emit()
	await get_tree().create_timer(0.6).timeout
	await _shot("camp_rest")
	var camp: CampScreen = main.run_overlay._camp
	for kind: StringName in [&"upgrade", &"forge"]:
		(camp._by_kind[kind] as Control).grab_focus()
		await get_tree().create_timer(0.4).timeout
		await _shot("camp_%s" % kind)
	get_tree().quit()

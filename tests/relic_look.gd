extends Node
## レリックの一覧の静止画（マップと戦闘）。
## 使い方: godot --path . --resolution 1920x1080 res://tests/relic_look.tscn -- <出力先> <接尾辞>

var _out := "/tmp/relic"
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
	var ids: Array = run.relic_catalog.ids
	var n := 0
	for id: StringName in ids:
		run._gain_relic(id)
		n += 1
		if n >= 5:
			break
	print("relics: ", run.relics().size())
	run.changed.emit()
	await get_tree().create_timer(0.6).timeout
	await _shot("map_chips")
	main.toggle_relic_list()
	await get_tree().create_timer(0.5).timeout
	print("open: ", main.relic_list.is_open())
	await _shot("relic_list")
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_TAB
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().create_timer(0.3).timeout
	print("closed by Tab: ", not main.relic_list.is_open())
	get_tree().quit()

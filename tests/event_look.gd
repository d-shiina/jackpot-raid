extends Node
## 出来事の画面とマップの静止画。操作は画面のボタンの入口（press_hotkey / press_enter）を通す。
## 使い方: godot --path . --resolution 1920x1080 res://tests/event_look.tscn -- <出力先> [出来事の id,…]

var _out := "/tmp"
var _bad := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	var ids: PackedStringArray = args[1].split(",") if args.size() > 1 else PackedStringArray(["three_cards", "iron_coffin"])
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	main.save_path = "user://event_look.dat"   # 遊んでいる人のセーブに触らない
	main.show_title = false
	main.play_intro = false
	add_child(main)
	await get_tree().create_timer(0.3).timeout
	var ov: RunOverlay = main.run_overlay
	var run: RunState = main.run
	while run.screen == RunState.Screen.REWARD:
		run.skip_rewards()
	run.gold = 200
	run.changed.emit()
	await _shot("map")
	for id in ids:
		_open(run, id)
		await _shot("event_" + id)
		ov.press_hotkey(0)
		await _shot("event_%s_result" % id)
	# 倍がけの台: 続きの場面が画面に出て、降りるまで離れない
	_open(run, "double_up_2")
	run._event = run._event_by_id(&"double_up_2")
	for i in 40:   # 半々で当たるまで
		ov.press_hotkey(1)
		if run._event.id == &"double_up_3":
			break
		_open(run, "double_up_2")
	_check(run.screen == RunState.Screen.EVENT and run._event.id == &"double_up_3", "続きの場面へ進み、出来事の画面のまま")
	await _shot("event_double_up_3")
	var before := run.gold
	ov.press_hotkey(0)
	_check(run.gold == before + 120, "降りると 120 ゴールド")
	await _shot("event_double_up_result")
	ov.press_enter()
	_check(run.screen == RunState.Screen.MAP, "先へ進むとマップへ戻る")
	print("event_look: ", "ok" if _bad == 0 else "%d failed" % _bad)
	get_tree().quit(mini(_bad, 1))


func _open(run: RunState, id: String) -> void:
	run.screen = RunState.Screen.EVENT
	run._event = run._event_by_id(StringName(id))
	run._event_result = ""
	run.changed.emit()


func _check(ok: bool, what: String) -> void:
	print("  ok  " if ok else "FAIL: ", what)
	_bad += 0 if ok else 1


func _shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i in 12:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.linear_to_srgb()
	img.save_jpg("%s/%s.jpg" % [_out, name], 0.9)

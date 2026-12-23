extends Node
## ランが終わったあとの「新しいランを始める」を、本物のマウスのクリックで確かめる（失敗・踏破・やめて戻る）。
## 使い方: $GODOT --headless --path . res://tests/restart_check.tscn [-- <出力先>]（出力先は画面つきのとき。静止画を残す）

var _out := ""
var _fail := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
		DirAccess.make_dir_recursive_absolute(_out)
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.seed_value = 20261223
	main.play_intro = false
	main.show_title = false
	main.save_path = "user://test_restart_save.dat"
	if FileAccess.file_exists(main.save_path):
		DirAccess.remove_absolute(main.save_path)
	add_child(main)
	FastRender.apply(main)
	_run.call_deferred(main)


func _check(cond: bool, what: String) -> void:
	print("%s %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		_fail += 1


func _shot(shot_name: String) -> void:
	if _out.is_empty():
		return
	await get_tree().create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("%s/%s.jpg" % [_out, shot_name], 0.9)


## 見えているボタンを文字で探し、その真ん中を本当にクリックする（手前に何かあれば、そちらに当たる）。
func _click(root: Node, caption: String) -> void:
	await get_tree().create_timer(0.6).timeout
	var target: BaseButton = null
	for b: BaseButton in root.find_children("*", "BaseButton", true, false):
		if b.is_visible_in_tree() and ("text" in b) and str(b.get("text")) == caption:
			target = b
	if target == null:
		_check(false, "「%s」のボタンがある" % caption)
		return
	var at := target.get_global_transform_with_canvas() * (target.size * 0.5)
	at = get_viewport().get_screen_transform() * at
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = at
		ev.global_position = at
		Input.parse_input_event(ev)
		await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout


func _end_run(main: Node, screen: RunState.Screen) -> void:
	main.run.hp = 0 if screen == RunState.Screen.RUN_LOST else main.run.hp
	main.run.screen = screen
	main.run.changed.emit()
	await get_tree().process_frame


func _run(main: Node) -> void:
	var ov: RunOverlay = main.run_overlay
	await get_tree().create_timer(0.3).timeout
	for screen: RunState.Screen in [RunState.Screen.RUN_LOST, RunState.Screen.RUN_WON]:
		var label := "失敗" if screen == RunState.Screen.RUN_LOST else "踏破"
		await _end_run(main, screen)
		await _click(ov, "新しいランを始める")
		_check(ov.character_screen.visible, "%sのあと、主人公を選ぶ画面が出る" % label)
		_check(ov._strip == null, "%sの記録が残って重ならない" % label)
		await _shot("select_" + label)
		await _click(ov.character_screen, "この主人公で始める")
		_check(not ov.character_screen.visible and main.run.screen == RunState.Screen.REWARD and main.run.hp == main.run.max_hp,
				"%sのあと、クリックで新しいランが始まる" % label)
		await _shot("new_run_" + label)
	await _end_run(main, RunState.Screen.RUN_LOST)
	await _click(ov, "新しいランを始める")
	await _click(ov.character_screen, "もどる")
	_check(not ov.character_screen.visible and ov._title_shown, "「もどる」でタイトルへ戻る")
	_check(ov.press_enter(), "戻ったタイトルから始められる")
	await _click(ov.character_screen, "この主人公で始める")
	_check(main.run.screen == RunState.Screen.REWARD, "タイトルからも新しいランが始まる")
	print("restart_check: %d failed" % _fail)
	get_tree().quit(_fail)

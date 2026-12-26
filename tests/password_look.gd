extends Node
## パスワードの画面の静止画と動画（D-124）。タイトルから開き、キボウと打って、登場シーンの終わりまで流す。
## 静止画: godot --path . --fixed-fps 20 --resolution 1920x1080 res://tests/password_look.tscn -- <出力先>
## 動画: --write-movie <出力.avi> --fixed-fps 30 を付け、-- movie で呼ぶ
## 操作の確認は tests/escape_look.tscn。


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var movie := args.has("movie")
	var out := args[0] if args.size() > 0 else "/tmp/password"
	var title := TitleScreen.new()
	add_child(title)
	title.open(false, 1)
	await _wait(0.8)
	var pw := title.password_screen
	pw.open()
	await _wait(0.7)
	if not movie:
		DirAccess.make_dir_recursive_absolute(out)
		await _type("ka")
		await _wait(0.4)
		await _shot(out + "/1_input.jpg")
		pw.submit()
		await _wait(0.15)
		await _shot(out + "/2_wrong.jpg")
	for part: String in ["ki", "bo", "u"]:
		await _type(part)
		await _wait(0.4)
	if not movie:
		await _shot(out + "/3_kibou.jpg")
	pw.submit()
	if not movie:
		await _wait(1.3)
		await _shot(out + "/4_ok.jpg")
		get_tree().quit()
		return
	await pw.accepted
	title.release()
	var scene := SecretEntrance.new()
	add_child(scene)
	await scene.finished
	get_tree().quit()


func _type(letters: String) -> void:
	for c in letters:
		var ev := InputEventKey.new()
		ev.keycode = OS.find_keycode_from_string(c.to_upper())
		ev.physical_keycode = ev.keycode
		ev.pressed = true
		Input.parse_input_event(ev)
		await _wait(0.1)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg(path, 0.92)

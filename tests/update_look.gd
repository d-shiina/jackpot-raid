extends Node
## 更新の窓の操作と静止画。通信はせず、Updater に見つかった版と進み具合だけを渡す。
## 使い方: godot --path . --resolution 1920x1080 res://tests/update_look.tscn -- <出力先>（--headless なら操作だけ、数秒）

var _fail := 0
var _out := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "/tmp/update"
	DirAccess.make_dir_recursive_absolute(_out)
	PlayerCharacter3D.secret_open = true
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.play_intro = false
	main.save_path = ""
	add_child(main)
	var ov: RunOverlay = main.run_overlay
	PlayerCharacter3D.secret_open = true
	ov.show_title(true)
	var t := ov.title_screen
	await get_tree().create_timer(1.0).timeout
	_check(t.items[0].text == "つづきから", "新しい版が無ければ、項目は出ない")
	t.select(1)
	var info := UpdateInfo.new()
	info.version = "9.9.9"
	info.size = 452_000_000
	info.sha256 = "ab".repeat(32)
	info.notes = "・ここに、変わったところが出ます\n・2 行目"
	Updater.info = info
	Updater._set_state(Updater.State.AVAILABLE)
	_check(t.items[0].text == TitleScreen.UPDATE_TEXT and t.items[t.index].text == "はじめから", "見つかると項目が増え、選んでいた項目は変わらない")
	await get_tree().create_timer(0.3).timeout
	_check(t._logo.get_global_rect().position.y >= 0.0 and t.items[-1].get_global_rect().end.y < t._note.get_global_rect().position.y, "項目が最大でも画面に収まる")
	t.select(0)
	await _shot("1_title")
	await _key(KEY_ENTER)
	_check(t.update_panel.visible and Updater.state == Updater.State.AVAILABLE, "Enter で窓が開くだけで、勝手には始まらない")
	await get_tree().create_timer(0.3).timeout
	await _shot("2_offer")
	var at := t.index
	await _key(KEY_DOWN)
	_check(t.index == at, "窓の後ろのメニューは動かない")
	await _key(KEY_ESCAPE)
	_check(not t.update_panel.visible and not main.pause_menu.visible, "Esc で窓だけ閉じる")
	t.update_panel.open()
	Updater._started_at = Time.get_ticks_msec() - 20000
	Updater._set_state(Updater.State.DOWNLOADING)
	await get_tree().process_frame
	await _shot("3_download")
	await _key(KEY_ESCAPE)
	_check(Updater.state == Updater.State.AVAILABLE and t.update_panel.visible, "ダウンロード中の Esc は、やめて窓に戻る")
	Updater._set_state(Updater.State.RESTARTING)
	await _key(KEY_ESCAPE)
	_check(t.update_panel.visible, "再起動の間は閉じない")
	Updater._fail("ダウンロードできませんでした。通信の状態を確かめてください")
	await get_tree().process_frame
	await _shot("4_failed")
	await _key(KEY_ESCAPE)
	_check(not t.update_panel.visible and Updater.state == Updater.State.AVAILABLE, "失敗のあと、閉じればまた選べる")
	print("update_look: %d failed" % _fail)
	get_tree().quit(_fail)


func _check(cond: bool, what: String) -> void:
	print("%s %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		_fail += 1


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = down
		Input.parse_input_event(ev)
		await get_tree().process_frame
	await get_tree().process_frame


func _shot(name_: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("%s/%s.jpg" % [_out, name_], 0.9)

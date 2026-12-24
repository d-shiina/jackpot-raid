extends Node
## タイトルの操作の確認と静止画。使い方: godot --path . --resolution 1920x1080 res://tests/title_look.tscn -- <出力先> <接尾辞> [stage|save|shot]
## stage を付けると 3D だけを撮る（速い）。save を付けると「つづきから」のある状態。shot は静止画だけ。

var _fail := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/title"
	var suffix: String = args[1] if args.size() > 1 else "1080"
	var mode: String = args[2] if args.size() > 2 else ""
	DirAccess.make_dir_recursive_absolute(out)
	if mode == "stage":
		add_child(TitleStage3D.new())
		await get_tree().create_timer(0.6).timeout
		await _shot("%s/title_stage_%s.png" % [out, suffix])
		await get_tree().create_timer(9.2).timeout
		await _shot("%s/title_stage_%s_777.png" % [out, suffix])
		get_tree().quit()
		return
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.seed_value = 20261223
	main.play_intro = false
	main.save_path = ""
	add_child(main)
	var ov: RunOverlay = main.run_overlay
	if mode == "save":
		ov.show_title(true)
	await get_tree().create_timer(1.6).timeout
	await _shot("%s/title_%s.png" % [out, suffix])
	if mode == "shot":
		get_tree().quit()
		return
	FastRender.apply(main)
	await _operate(main, ov, mode == "save")
	print("title_look: %d failed" % _fail)
	get_tree().quit(_fail)


func _check(cond: bool, what: String) -> void:
	print("%s %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		_fail += 1


func _key(code: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = down
		Input.parse_input_event(ev)
		await get_tree().process_frame
	await get_tree().process_frame


func _click(c: Control, at: Vector2) -> void:
	var p := get_viewport().get_screen_transform() * (c.get_global_transform_with_canvas() * at)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = p
		ev.global_position = p
		Input.parse_input_event(ev)
		await get_tree().process_frame
	await get_tree().process_frame


func _operate(main: Node, ov: RunOverlay, saved: bool) -> void:
	var t := ov.title_screen
	var first := 1 if saved else 0
	_check(t.items[0].text == ("つづきから" if saved else "はじめる") and t.index == 0, "最初に選ばれているのは「%s」" % t.items[0].text)
	var bottom := t.items[-1].get_global_rect().end.y
	_check(t._logo.get_global_rect().position.y >= 0.0 and bottom < t._note.get_global_rect().position.y, "ロゴとメニューが画面に収まり、説明と重ならない")
	for i in first + 1:
		await _key(KEY_DOWN)
	_check(t.items[t.index].text == "人数", "下キーで「人数」へ")
	await _key(KEY_RIGHT)
	_check(ov.party_size == 2, "右キーで 2 人")
	await _key(KEY_LEFT)
	await _key(KEY_LEFT)
	_check(ov.party_size == PartyRules.MAX, "左キーで戻り、端で回り込む")
	var party := t.items[t.index]
	await _click(party, Vector2(TitleMenuItem.VALUE_X, party.size.y * 0.5))
	_check(ov.party_size == PartyRules.MAX - 1, "左の矢印のクリックで 1 人減る")
	await _click(party, Vector2(TitleMenuItem.VALUE_X + TitleMenuItem.VALUE_WIDTH, party.size.y * 0.5))
	_check(ov.party_size == PartyRules.MAX, "右の矢印のクリックで 1 人増える")
	await _click(party, Vector2(TitleMenuItem.VALUE_X + TitleMenuItem.VALUE_WIDTH, party.size.y * 0.5))
	_check(ov.party_size == 1, "ひとりに戻る")
	await _click(t.items[first + 5], t.items[first + 5].size * 0.3)
	_check(main.pause_menu.visible, "「設定」のクリックで設定が開く")
	var at := t.index
	await _key(KEY_DOWN)
	_check(t.index == at, "設定が出ている間は、後ろのメニューが動かない")
	await _key(KEY_ESCAPE)
	_check(not main.pause_menu.visible and t.visible, "Esc で設定を閉じてタイトルへ")
	await _click(t.items[first + 4], t.items[first + 4].size * 0.3)
	_check(main.bestiary.is_open(), "「敵の図鑑」が開く")
	main.bestiary.close()
	await _click(t.items[first + 2], t.items[first + 2].size * 0.3)
	_check(main.online.lobby.visible, "「オンラインで遊ぶ」で部屋の画面が開く")
	await _key(KEY_ESCAPE)
	_check(not main.online.lobby.visible and t.visible, "部屋の画面からタイトルへ戻る")
	t.select(first)
	await _key(KEY_ENTER)
	_check(ov.character_screen.visible and not t.visible, "Enter で主人公の選択へ")
	await _key(KEY_BACKSPACE)
	_check(t.visible and not ov.character_screen.visible, "もどるとタイトル")
	t.select(first)
	await _key(KEY_ENTER)
	ov.character_screen.confirm()
	await get_tree().process_frame
	_check(not t.visible and t.stage == null and main.run.screen == RunState.Screen.REWARD, "出発すると、タイトルの 3D を手放してランが始まる")
	# 奥の 3D が休んでよいのは、次の画面の情景が前に出ている間だけ（D-059）
	var scenes := main.find_children("*", "SceneView3D", true, false).filter(func(v: Node) -> bool: return (v as SceneView3D).is_visible_in_tree())
	print("     出ている情景: ", scenes)
	_check(get_window().disable_3d == not scenes.is_empty(), "奥の 3D は、情景が出ている間だけ休む")


func _shot(path: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_png(path)
	print("saved ", path)

extends Node
## 「試練」と「工房」のマスの操作の確認と静止画。試練は、押すキーと同じ入口（入力イベント）で 3 回転を最後まで通す。
## 使い方: godot --path . --resolution 1920x1080 res://tests/trial_look.tscn -- <出力先>（--headless なら操作だけ）

var _out := "/tmp"
var _bad := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	main.save_path = "user://trial_look.dat"   # 遊んでいる人のセーブに触らない
	main.show_title = false
	main.play_intro = false
	add_child(main)
	await get_tree().create_timer(0.3).timeout
	var ov: RunOverlay = main.run_overlay
	var run: RunState = main.run
	while run.screen == RunState.Screen.REWARD:
		run.skip_rewards()
	await _shot("map")
	# 工房
	_enter(run, &"workshop")
	_check(ov.hotkey_count() == 3, "工房の選択肢が 3 つ並ぶ")
	await _shot("workshop")
	ov.press_hotkey(0)
	_check(run.pending_reel_edit().get("op", &"") == &"upgrade", "強化を選ぶと、コマを選ぶ画面へ進む")
	await _shot("workshop_edit")
	_check(ov.reel_screen.session.place({"reel": 0, "index": 3}).ok, "コマを選ぶ")
	ov.reel_screen.confirm()
	await get_tree().process_frame
	_check(int(run.pending_reel_edit().get("repeat", 0)) == 1 and ov.reel_screen.visible, "1 つ強化すると、続けて 2 つ目を選べる")
	await _shot("workshop_edit2")
	_check(ov.reel_screen.session.place({"reel": 1, "index": 3}).ok, "コマを選ぶ")
	ov.reel_screen.confirm()
	await get_tree().process_frame
	_check(run.pending_reel_edit().is_empty() and run.screen == RunState.Screen.MAP and not ov.reel_screen.visible, "2 つ強化するとマップへ戻る")
	# 試練
	_enter(run, &"trial")
	await get_tree().process_frame
	var ts := ov.trial_screen
	var spins: int = main.game.spins_left
	_check(ts.is_visible_in_tree(), "試練の画面が出る")
	await _shot("trial")
	for i in run.rules.trial_spins:
		await _key(KEY_SPACE)
		_check(ts.trial.is_spinning(), "%d 回転目: SPACE で回る" % (i + 1))
		await _key(KEY_ESCAPE)
		_check(not main.pause_menu.visible, "回転中は Esc で止まらない")
		await get_tree().create_timer(1.2).timeout
		if i == 0:
			await _shot("trial_spin")
		for k: Key in [KEY_J, KEY_K, KEY_L]:
			await _key(k)
			await get_tree().create_timer(0.3).timeout
		for f in 200:
			if not ts.trial.is_spinning():
				break
			await get_tree().process_frame
		await get_tree().process_frame
		_check(run.trial_view().spin == i + 1, "%d 回転目の結果が入る" % (i + 1))
		if i == 0:
			await _shot("trial_result1")
			await _key(KEY_ESCAPE)
			_check(main.pause_menu.visible, "回していない間は Esc でメニューが開く")
			await _key(KEY_ESCAPE)
			_check(not main.pause_menu.visible and ts.is_visible_in_tree(), "もう一度 Esc で試練に戻る")
	_check(run.trial_view().done, "最後の回転で試練が終わる")
	_check(main.game.spins_left == spins and main.game.machine.state == SlotMachine.State.IDLE, "本番の筐体は動いていない")
	await _shot("trial_done")
	await _key(KEY_SPACE)
	_check(run.screen == RunState.Screen.MAP and not ts.visible, "先へ進むとマップへ戻る")
	print("trial_look: ", "ok" if _bad == 0 else "%d failed" % _bad)
	get_tree().quit(mini(_bad, 1))


## 次のマスの種類を差し替えて入る。
func _enter(run: RunState, type: StringName) -> void:
	var id: int = run.next_nodes()[0].id
	run.map.node(id).type = type
	run.choose_node(id)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await get_tree().process_frame
	await get_tree().process_frame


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

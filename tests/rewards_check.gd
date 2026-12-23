extends Node
## 戦闘報酬の強化・自動配置の窓・整備所の並べ替えを、画面の操作（キー・マウス）で通す確認。
## 実行: godot --headless --path . res://tests/rewards_check.tscn
## 静止画も撮る: godot --path . --resolution 1920x1080 res://tests/rewards_check.tscn -- <出力先> [接尾辞] [boost,elite,place,arrange,shop]

var _out := ""
var _tag := ""
var _parts := PackedStringArray(["boost", "elite", "place", "arrange", "shop"])
var _fail := 0
var _main: Node


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
		DirAccess.make_dir_recursive_absolute(_out)
	if args.size() > 1 and args[1] != "-":
		_tag = args[1]
	if args.size() > 2:
		_parts = args[2].split(",")
	_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	_main.seed_value = 20261224
	_main.play_intro = false
	_main.save_path = ""
	_main.show_title = false
	add_child(_main)
	_run.call_deferred()


func _check(cond: bool, what: String) -> void:
	print("%s %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		_fail += 1


func _shot(name: String) -> void:
	if _out == "":
		return
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("%s/%s%s.jpg" % [_out, name, _tag], 0.92)
	print("saved ", name)


func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await get_tree().process_frame


func _until(cond: Callable, limit: float = 60.0) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		if Time.get_ticks_msec() - t > limit * 1000.0:
			return false
		await get_tree().process_frame
	return true


func _show_rewards(list: Array[Dictionary]) -> void:
	var run: RunState = _main.run
	run.last_battle = {"gold": 24}
	run._rewards = list
	run.screen = RunState.Screen.REWARD
	run.changed.emit()
	await get_tree().process_frame


func _lengths() -> Array:
	return range(3).map(func(r: int) -> int: return _main.game.build.length(r))


func _run() -> void:
	var ov: RunOverlay = _main.run_overlay
	var run: RunState = _main.run
	var g: SlotGame = _main.game
	ov.map_instant = true
	get_viewport().disable_3d = true   # 見たいのは手前の画面。奥の戦闘の 3D は描かない（速くするため）
	# どのリールにもまだ余裕のある絵柄（剣は初期リールでほぼ上限）
	var room: Array = [&"bolt", &"heart", &"gem", &"shield", &"skull"].filter(func(id: StringName) -> bool: return range(3).all(func(r: int) -> bool: return int(g.build.role_counts(r).get(id, 0)) <= 2))
	print("room ", room, " ", range(3).map(func(r: int) -> Dictionary: return g.build.role_counts(r)))
	var add := {"op": &"add", "arg": room[0], "kind": &"add_symbol", "label": "絵柄を足す", "description": "リールにコマを 1 つ足す"}
	if _parts.has("boost"):
		await _show_rewards([run._boost_reward()] as Array[Dictionary])
		_check(ov.hotkey_count() == 3, "ふつうの戦闘の報酬は 3 択")
		await _shot("boost")
		await _key(KEY_1)
		_check(run.screen == RunState.Screen.MAP and not ov.reel_screen.visible and not ov.place_dialog.visible, "1 回押すだけでマップへ戻る（配置画面は開かない）")
	if _parts.has("elite"):
		await _show_rewards([run._relic_reward(run.rules.rarity_weights), run._reel_reward(100, run.rules.elite_reel_weights), run._equipment_choice_reward(1, run.equipment_rules.rarity_weights, &"")] as Array[Dictionary])
		await _shot("elite")
		await _key(KEY_2)
		await _shot("elite_choices")
		run.skip_rewards()
	if _parts.has("place"):
		AutoPlaceDialog.remember(AutoPlacer.EVEN)
		for m: StringName in [AutoPlacer.EVEN, AutoPlacer.CLUSTER]:
			var before := _lengths()
			await _show_rewards([{"kind": &"reel", "label": "", "choices": [add], "taken": false}] as Array[Dictionary])
			await _key(KEY_1)
			var d := ov.place_dialog
			_check(d.visible and not ov.reel_screen.visible, "絵柄を足すと、置き方の窓が開く")
			_check(d.mode == AutoPlacer.EVEN, "前回の置き方（均等）が選ばれている")
			await _key(KEY_1 if m == AutoPlacer.EVEN else KEY_2)
			_check(await _until(func() -> bool: return d.recommended() != &""), "試算がそろう")
			var plan: Dictionary = d.plans[m]
			await _shot("place_%s" % m)
			await _key(KEY_ENTER)
			_check(await _until(func() -> bool: return not d.visible), "Enter 1 回で確定する")
			before[plan.reel] += 1
			_check(_lengths() == before and run.screen == RunState.Screen.MAP and run.pending_reel_edit().is_empty(), "%s: %s に 1 コマ増えた" % [m, ReelBuildEditor.REEL_NAMES[plan.reel]])
			if m == AutoPlacer.EVEN:
				AutoPlaceDialog.remember(AutoPlacer.EVEN)
		_check(AutoPlaceDialog.last_mode() == AutoPlacer.CLUSTER, "選んだ置き方を覚えている")
		# 手動
		add.arg = room[1]
		await _show_rewards([{"kind": &"reel", "label": "", "choices": [add], "taken": false}] as Array[Dictionary])
		await _key(KEY_1)
		await _key(KEY_3)
		await _shot("place_choose_manual")
		await _key(KEY_ENTER)
		_check(ov.reel_screen.visible and not ov.place_dialog.visible and ov.reel_screen.mode == &"manual", "手動を選ぶと、リールの画面が手動で開く")
		await _until(func() -> bool: return not ov.reel_screen.suggestions.is_empty())
		ov.reel_screen.move_cursor(0, 1)
		await _shot("place_manual")
		var now := _lengths()
		ov.reel_screen.press_accept()
		_check(await _until(func() -> bool: return ov.reel_screen.session == null or ov.reel_screen.session.check_state() == &"ok"), "検査が済む")
		ov.reel_screen.confirm()
		_check(_lengths() != now and run.screen == RunState.Screen.MAP, "手動でも置ける")
		# やめる
		await _show_rewards([{"kind": &"reel", "label": "", "choices": [add], "taken": false}] as Array[Dictionary])
		await _key(KEY_1)
		now = _lengths()
		await _key(KEY_BACKSPACE)
		_check(ov.place_dialog.visible, "1 回目の Backspace では閉じない")
		await _key(KEY_BACKSPACE)
		_check(not ov.place_dialog.visible and _lengths() == now and run.pending_reel_edit().is_empty(), "2 回目でやめる")
		AutoPlaceDialog.remember(AutoPlacer.EVEN)
	if _parts.has("arrange"):
		run.gold = 650
		for m: StringName in [AutoPlacer.EVEN, AutoPlacer.CLUSTER]:
			run.screen = RunState.Screen.REST
			run._rest_done = false
			run.changed.emit()
			await get_tree().process_frame
			if m == AutoPlacer.EVEN:
				(ov._camp._by_kind[&"arrange"] as Control).grab_focus()
				await _shot("camp")
			await _key(KEY_4)
			var s := ov.reel_screen
			_check(s.visible and s.session.is_arranging(), "野営地の「リール調整」で並べ替えの画面")
			var before := g.build.display_symbols(0)
			if m == AutoPlacer.EVEN:
				await _shot("arrange_before")
				# 手での入れ替え
				s._on_swapped(4, 7, 0)
				_check(s.session.editor.history.size() == 1, "ドラッグで入れ替えられる")
				await _key(KEY_Z)
				_check(s.session.editor.history.is_empty() and s.session.draft().display_symbols(0) == before, "元に戻せる")
			await _key(KEY_E if m == AutoPlacer.EVEN else KEY_R)
			_check(s.session.editor.history.size() > 0, "%s の自動の並べ替え（%d 回）" % [m, s.session.editor.history.size()])
			_check(await _until(func() -> bool: return s.session.check_state() == &"ok"), "検査が済む")
			await _shot("arrange_%s" % m)
			var cost := s.session.arrange_cost()
			var gold := run.gold
			_check(cost <= gold, "代金 %d（手持ち %d）" % [cost, gold])
			await _key(KEY_ENTER)
			_check(run.gold == gold - cost, "代金を払う")
			_check(not s.visible and run.screen == RunState.Screen.MAP and run.pending_reel_edit().is_empty(), "確定してマップへ")
	if _parts.has("shop"):
		run.gold = 650
		run.screen = RunState.Screen.SHOP
		run._make_shop()
		run.changed.emit()
		await get_tree().process_frame
		await _shot("shop")
		_check(ov.hotkey_count() >= 9, "店の品")
	print("rewards_check: %d failed" % _fail)
	get_tree().quit(1 if _fail > 0 else 0)

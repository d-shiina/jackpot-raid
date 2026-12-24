extends Node
## 賭け札・深度・新しい報酬・ボスの予兆の、画面の操作の確認と静止画（D-089〜D-093）。
## 使い方: godot --path . --fixed-fps 12 --resolution 1920x1080 res://tests/stakes_look.tscn -- <出力先> [wager,reward,select,omen,end]
## --headless なら操作の確認だけ（静止画は撮らない）。

var _out := "/tmp/stakes"
var _failed := 0
var main: Node


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	var want := args[1].split(",") if args.size() > 1 else PackedStringArray(["wager", "reward", "select", "omen", "end"])
	DirAccess.make_dir_recursive_absolute(_out)
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.seed_value = 20261224
	main.play_intro = false
	main.save_path = ""
	main.show_title = false
	add_child(main)
	await _frames(4)
	var run: RunState = main.run
	run.skip_rewards()
	for name in want:
		await call("_" + name, run)
	print("stakes_look: 失敗 %d" % _failed)
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, text: String) -> void:
	if not ok:
		_failed += 1
		print("NG  ", text)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String, wait: int = 8) -> void:
	await _frames(wait)
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.linear_to_srgb()
	img.save_jpg("%s/%s.jpg" % [_out, name], 0.92)
	print("saved ", name)


func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(2)


## 最初のふつうの戦闘のマスへ進む。
func _enter_battle(run: RunState) -> void:
	for n: Dictionary in run.next_nodes():
		if n.type == &"battle":
			run.choose_node(int(n.id))
			break
	await _frames(20)
	for i in 100:
		if main._can_wager():
			return
		await _frames(5)


func _wager(run: RunState) -> void:
	await _enter_battle(run)
	var panel: WagerPanel = main.wager_panel
	_check(panel.visible and main._can_wager(), "敵を見てから張れる")
	await _shot("wager_open")
	await _key(KEY_B)
	_check(run.wager == &"swift", "B で速攻")
	await _shot("wager_swift")
	await _key(KEY_ESCAPE)
	_check(run.wager == &"" and not main.pause_menu.visible, "Esc は、まず札を取り消す")
	await _key(KEY_B)
	await _key(KEY_B)
	_check(run.wager == &"clean", "2 回押すと無傷")
	await _key(KEY_B)
	_check(run.wager == &"", "3 回押すと賭けない")
	await _key(KEY_B)
	main.stage.cabinet.pull_lever()
	await _shot("wager_spinning", 14)
	_check(not run.wager_open() and run.wager == &"swift", "回し始めたら変えられない")
	_check(not panel.view.open and panel.visible, "張った札は小さくなる")
	for b in 3:
		main.stage.cabinet.press_stop(b)
		await _frames(6)
	var end := Time.get_ticks_msec() + 15000   # 停止は実時間で受け付けるので、コマ数では待てない
	var i := 0
	while Time.get_ticks_msec() < end:
		i += 1
		if main.game.machine.state == SlotMachine.State.IDLE:
			break
		main.stage.cabinet.press_stop(i % 3)
		await _frames(4)
	main.game.battle.turn = 3
	await _shot("wager_broken")
	_check(panel.view.state == &"broken", "3 ターン目に入ると破れる")
	main.game.battle.turn = 1


func _reward(run: RunState) -> void:
	if run.screen != RunState.Screen.BATTLE:
		await _enter_battle(run)
	run.wager = &"swift"
	var game: SlotGame = main.game
	game.battle.outcome = Battle.Outcome.WIN
	game.battle.turn = 2
	run.finish_battle(game)
	main._in_battle = false
	await _shot("reward_won")
	# 懸ける札と作戦札が並んだところ
	var row: Array = []
	for kind: StringName in [&"lean", &"tactic", &"upgrade"]:
		for i in 60:
			var o := BattleBoost._offer(run, kind, {})
			if not o.is_empty():
				row.append(o)
				break
	run._rewards[0].choices = row
	run.changed.emit()
	await _shot("reward_choices")
	main.run_overlay._take(0, 0)
	await _frames(6)
	if run.leans.is_empty():
		print("NG  受け取れない: ", main.run_overlay._message.text, " ", row.size(), run.screen)
	_check(run.leans.size() == 1 and run.rewards()[1].choices.size() == run.rules.boost_choices, "1 つ受け取ると次が開く")
	await _shot("reward_second")
	run.skip_rewards()
	await _frames(6)
	_check(run.screen == RunState.Screen.MAP, "残りを置いてマップへ")


func _omen(run: RunState) -> void:
	for a in [1, 2, 3]:
		for e in run.encounters.pool(a, &"boss", 0):
			run.act = a
			run.boss_id = e.enemy_ids[0]
			run.changed.emit()
			await _frames(4)
			var card: BossOmen = main.run_overlay._omen
			_check(card.visible, "予兆が出る")
			card.pressed.emit()
			await _shot("omen_%s" % run.boss_id, 6)
	run.act = 1


func _select(run: RunState) -> void:
	for i in 6:
		run.collection.clear_depth(&"explorer", i, run.rules.depth_max)
	main.run_overlay._start_new()
	var s: CharacterSelectScreen = main.run_overlay.character_screen
	await _frames(20)
	_check(s.depth_picker != null and s.depth_picker.top == 6, "踏破した次まで選べる")
	await _key(KEY_DOWN)
	await _key(KEY_DOWN)
	_check(s.depth_picker.focused, "↓ で深度の枠へ")
	for i in 4:
		await _key(KEY_C)
	_check(s.depth == 4, "C で深くなる（%d）" % s.depth)
	await _shot("select_depth", 30)
	await _key(KEY_ENTER)
	await _frames(10)
	if main.run_overlay._prep:
		main.run_overlay._depart(&"")
		await _frames(6)
	_check(run.depth == 4, "選んだ深度で始まる（%d）" % run.depth)
	run.skip_rewards()
	await _shot("map_depth")


func _end(run: RunState) -> void:
	run.depth = 6
	run.act = 3
	run.screen = RunState.Screen.RUN_WON
	run.opened_depth = 7
	run.changed.emit()
	await _shot("end_won", 12)

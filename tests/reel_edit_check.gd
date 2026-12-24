extends Node
## リールカスタマイズ画面の確認: 開く → 候補 → 仮置き → 配置 → 元に戻す・やり直す → 図鑑 → 試し打ち → 確定・キャンセル。
## 出力先を渡すと静止画も撮る。実行: godot --path . --resolution 1920x1080 res://tests/reel_edit_check.tscn -- [出力先] [接尾辞]

var _out := ""
var _tag := ""
var _fail := 0
var _ov: RunOverlay


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
		DirAccess.make_dir_recursive_absolute(_out)
	if args.size() > 1:
		_tag = args[1]
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.seed_value = 20261222
	main.play_intro = false
	main.save_path = ""
	main.show_title = false
	add_child(main)
	get_viewport().disable_3d = true   # 確認したいのは 2D の画面。後ろの戦闘の 3D は描かない（速くするため）
	_run.call_deferred(main)


func _check(cond: bool, what: String) -> void:
	print("%s %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		_fail += 1


func _shot(name: String) -> void:
	if _out == "":
		return
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_png("%s/%s%s.png" % [_out, name, _tag])


func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await get_tree().process_frame


func _mouse(p: Vector2, click: bool = false) -> void:
	var s := get_viewport().get_screen_transform()
	var m := InputEventMouseMotion.new()
	m.position = s * p
	m.global_position = m.position
	Input.parse_input_event(m)
	await get_tree().process_frame
	if click:
		for down in [true, false]:
			var b := InputEventMouseButton.new()
			b.button_index = MOUSE_BUTTON_LEFT
			b.pressed = down
			b.position = m.position
			b.global_position = m.position
			Input.parse_input_event(b)
			await get_tree().process_frame


func _until(cond: Callable, limit: float = 90.0) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		if Time.get_ticks_msec() - t > limit * 1000.0:
			return false
		await get_tree().process_frame
	return true


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


## 改造待ちを作って、画面を開かせる。
func _offer(run: RunState, op: StringName, arg: StringName, label: String) -> void:
	run._pending_edit = {"op": op, "arg": arg, "label": label, "source": &"battle_reward"}
	_ov._place_by_hand = true   # ここで見たいのはリールの画面。置き方の窓は tests/rewards_check で見る
	run.changed.emit()


func _run(main: Node) -> void:
	var run: RunState = main.run
	var game: SlotGame = main.game
	var ov: RunOverlay = main.run_overlay
	_ov = ov
	run.skip_rewards()
	run.screen = RunState.Screen.MAP
	var scr := ov.reel_screen
	var before := game.build.to_dict()
	_offer(run, &"add", &"bolt", "雷を追加")
	_check(scr.visible and not ov._panel.visible, "改造待ちで画面が開く")
	scr.set_mode(&"best")   # 手で置くを選んで入ると、仮置きなしの「手動」から始まる
	_check(await _until(func() -> bool: return scr.suggestions.size() == 3), "おすすめが 3 つ出る")
	await _wait(0.6)
	_check(not scr._pinned.is_empty() and game.build.to_dict() == before, "おすすめは仮置きで見せるだけ（本物は変わらない）")
	_check(scr.views[scr._pinned.reel].links.any(func(l: Dictionary) -> bool: return l.kind == &"new"), "新しく成立するシナジーの線が出る")
	await _shot("01_recommend")
	# マウスで別の場所に重ねる
	var v0 := scr.views[0]
	await _mouse(v0.get_global_rect().get_center() + Vector2(0, v0.cell_h * 0.5))
	await _wait(0.4)
	_check(v0.target >= 0 and scr._hover.get("reel", -1) == 0, "マウスを重ねた場所に仮配置される")
	await _shot("02_hover")
	await _mouse(Vector2(960, 1060))
	_check(scr._hover.is_empty() and v0.target < 0, "離れると、選んでいた候補に戻る")
	# キーで配置
	await _key(KEY_1)
	await _key(KEY_ENTER)
	_check(game.build.to_dict() == before and scr.session.is_changed(), "Enter で下書きに置く（まだ確定しない）")
	_check(scr.burst.is_playing(), "シナジー成立の演出が始まる")
	await _until(func() -> bool: return scr.burst._t > 0.30)
	await _shot("03_burst_link")
	await _until(func() -> bool: return scr.burst._t > 0.95)
	await _shot("04_burst_banner")
	await _until(func() -> bool: return not scr.burst.is_playing())
	await _shot("05_placed")
	await _key(KEY_Z)
	_check(not scr.session.is_changed() and scr.session.remaining() == 1, "Z で元に戻る")
	await _key(KEY_Y)
	_check(scr.session.is_changed() and not scr._placed.is_empty() and scr._placed.has("changes"), "Y でやり直す（比較も戻る）")
	# 図鑑
	await _key(KEY_Z)
	await _until(func() -> bool: return scr._marked)
	await _key(KEY_C)
	_check(scr.codex.visible and scr.codex.cards.size() == 9 and (scr.codex.cards[0].row.missing as Array).size() == 1, "図鑑は「あと1枚」が先頭")
	await _shot("06_codex")
	scr.codex.cards[0].pressed.emit()
	_check(not scr.codex.visible and scr.views.any(func(v: ReelStripView) -> bool: return not v.goal_slots.is_empty()), "目標にすると場所が強調される")
	await _wait(0.5)
	await _shot("07_goal")
	# 試し打ち
	await _until(func() -> bool: return scr.suggestions.size() == 3)
	scr.pin(0)
	await _key(KEY_ENTER)
	scr.burst.stop()
	var rng_before := var_to_str(game.rng.game.state)
	var hp := game.battle.player_hp
	await _key(KEY_T)
	_check(scr.trial.visible, "試し打ちが開く")
	for i in 2:
		await _key(KEY_SPACE)
		await _wait(0.7)
		if i == 0:
			await _shot("08_trial_spin")
		for k in [KEY_J, KEY_K, KEY_L]:
			await _key(k)
			await _wait(0.12)
		await _until(func() -> bool: return not scr.trial.trial.is_spinning())
	await _wait(0.2)
	_check(scr.trial.trial.totals.spins == 2, "SPACE と J / K / L で回して止まる")
	_check(game.machine.state == SlotMachine.State.IDLE and game.battle.player_hp == hp and var_to_str(game.rng.game.state) == rng_before, "本番の筐体・HP・乱数は動かない")
	await _shot("09_trial_result")
	await _key(KEY_T)
	_check(not scr.trial.visible and scr.visible, "試し打ちから編集へ戻る")
	# 確定
	_check(await _until(func() -> bool: return not scr._buttons[&"confirm"].disabled), "検査が終わると確定できる")
	await _key(KEY_ENTER)
	await get_tree().process_frame
	_check(run.pending_reel_edit().is_empty() and not scr.visible, "確定すると閉じて、改造待ちが消える")
	_check(game.build.to_dict() != before and not game.synergy_state.stacks.is_empty(), "本物のリールに反映され、シナジーが効く")
	# 取り除く（いま成立しているシナジーが消える場所を見る）
	_offer(run, &"remove", &"", "コマを取り除く")
	await _until(func() -> bool: return scr.suggestions.size() == 3)
	var lost := scr._advisor.candidates.filter(func(c: Dictionary) -> bool: return c.status == &"lost")
	_check(not lost.is_empty(), "シナジーが消える場所は赤で示される")
	scr._pin(lost[0])
	await _wait(0.5)
	await _shot("10_remove_lost")
	await _key(KEY_BACKSPACE)
	_check(scr.visible, "キャンセルは 1 回目では閉じない（報酬を失うため）")
	await _key(KEY_BACKSPACE)
	_check(not scr.visible and run.pending_reel_edit().is_empty(), "2 回目で改造をやめる")
	# 全体表示
	_offer(run, &"add", &"sword", "剣を追加")
	await _until(func() -> bool: return scr.suggestions.size() == 3)
	scr.set_mode(&"cluster")
	scr._change_zoom(-2)
	await _wait(0.5)
	await _shot("11_cluster_all")
	scr.cancel()
	scr.cancel()
	# 見るだけ
	ov._viewing_reels = true
	ov.refresh()
	await _wait(0.4)
	_check(scr.visible and scr.session == null, "「いまのリール」は見るだけで開く")
	await _shot("12_view")
	await _key(KEY_BACKSPACE)
	_check(not scr.visible and ov.visible, "戻るとマップに戻る")
	print("リール編集画面の確認: %s" % ("すべて通過" if _fail == 0 else "%d 件失敗" % _fail))
	get_tree().quit(1 if _fail > 0 else 0)

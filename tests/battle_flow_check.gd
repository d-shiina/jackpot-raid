extends Node
## 戦闘の終わり方と戻り方を画面で通す確認: 早送りの復帰、勝利、敗北、RUSH の回転での撃破、戦闘中のやり直し。
## 使い方: godot --path . --resolution 1920x1080 res://tests/battle_flow_check.tscn -- <出力先>
## 描画しなくても進む（--headless でもよい。その場合は静止画を撮らない）。

var main: Node
var game: SlotGame
var out := ""
var _fail := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and args[0] != "trace":
		out = args[0]
		DirAccess.make_dir_recursive_absolute(out)
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.seed_value = 5
	add_child(main)
	get_tree().create_timer(170.0, true, false, true).timeout.connect(func() -> void:
		print("FAIL 時間切れ（段階 %s）" % SlotGame.Phase.keys()[game.phase])
		get_tree().quit(1))
	_run.call_deferred()


func _check(cond: bool, what: String) -> void:
	print(("ok   " if cond else "FAIL ") + what)
	if not cond:
		_fail += 1


func _spin() -> void:
	await _until(func() -> bool: return game.can_play() and not main.presenter.active and not main._need_release)
	main.stage.cabinet.pull_lever()
	var cab: Cabinet3D = main.stage.cabinet
	for r in 3:
		await _until(func() -> bool: return cab.machine.can_stop(r, cab.now_usec()))
		cab.press_stop(r)
	await _until(func() -> bool: return main.stage.cabinet.machine.state == SlotMachine.State.IDLE)


func _until(cond: Callable, limit: float = 25.0) -> bool:
	var t := Time.get_ticks_msec()
	while not cond.call():
		if Time.get_ticks_msec() - t > limit * 1000.0:
			return false
		await get_tree().process_frame
	return true


func _phase(p: SlotGame.Phase) -> bool:
	return await _until(func() -> bool: return game.phase == p)


func _three() -> void:
	for i in 3:
		await _spin()


## 勝利まで見て、主人公が立ち位置を離れて止まっているのに、走りの動きが流れているコマを数える。
func _ran_in_place() -> int:
	var ally: PlayerCharacter3D = main.stage.field.ally
	var count := 0
	var last := Vector3.INF
	var t := Time.get_ticks_msec()
	while game.phase != SlotGame.Phase.VICTORY and Time.get_ticks_msec() - t < 25000:
		await get_tree().process_frame
		if ally.position.is_equal_approx(last) and not ally.position.is_equal_approx(main.stage.field.ally_markers[0].position) and ally._anim.current_animation == "run":
			count += 1
		last = ally.position
	return count


func _slot_view() -> bool:
	return main.presenter.director.view == BattleCameraDirector.View.SLOT and main.stage.cabinet.visible and main.stage.battle_camera.is_player_view() and is_equal_approx(Engine.time_scale, 1.0) and main.stage.camera.environment == null


func _run() -> void:
	game = main.game
	game.phase_changed.connect(func(p: SlotGame.Phase) -> void:
		if OS.get_cmdline_user_args().has("trace"):
			print("     %6d %s" % [Time.get_ticks_msec(), SlotGame.Phase.keys()[p]]))
	var presenter: BattlePresenter = main.presenter
	# 早送りで 1 ターン。筐体へ戻り、表示と中身が一致する
	game.battle.enemy_hp = 1000
	await _three()
	await _phase(SlotGame.Phase.PLAYER_BATTLE)
	presenter.skip()
	_check(not main.stage.cabinet.visible, "戦闘中は筐体が映らない")
	await _phase(SlotGame.Phase.PLAYER_READY)
	_check(_slot_view() and not presenter.active, "早送りしても筐体の画面へ戻る")
	_check(presenter._hp[0] == game.battle.enemy_hp and presenter._player_hp == game.battle.player_hp, "表示の HP と中身が一致する")
	# 戦闘中のやり直し
	await _three()
	await _phase(SlotGame.Phase.PLAYER_BATTLE)
	main._restart()
	await get_tree().process_frame
	_check(_slot_view() and game.battle.turn == 1 and game.phase == SlotGame.Phase.PLAYER_READY, "戦闘中にやり直すと、筐体の画面・ターン 1 へ戻る")
	await get_tree().create_timer(1.0).timeout
	_check(_slot_view() and game.phase == SlotGame.Phase.PLAYER_READY and game.battle.turn == 1, "前の戦闘の演出が後から割り込まない")
	# 勝利
	game.battle.enemy_hp = 1
	var enemy := [0]
	game.enemy_turn_resolved.connect(func(_e: Array) -> void: enemy[0] += 1)
	await _three()
	await _phase(SlotGame.Phase.PLAYER_BATTLE)
	var ran := await _ran_in_place()
	_check(ran == 0, "とどめのあと、敵の前でその場走りをしない（%d コマ）" % ran)
	_check(await _phase(SlotGame.Phase.VICTORY) and enemy[0] == 0, "敵を倒すと勝利になり、敵は行動しない")
	await _shot("win")
	_check(not main.stage.cabinet.pull_lever(), "勝利のあとはレバーが通らない")
	# 敗北
	main._restart()
	game.battle.enemy_hp = 100000
	game.battle.player_hp = 1
	game.battle.player_max_hp = 1
	game.battle.enemy_strength_percent = 5000
	await _three()
	_check(await _phase(SlotGame.Phase.DEFEAT), "倒れると敗北になる")
	await _shot("lose")
	main._restart()
	await get_tree().process_frame
	_check(_slot_view(), "敗北のあとのやり直しで筐体の画面へ戻る")
	# RUSH の回転で撃破: 液晶へ飛び込んで見せ、ダメージは二重に入らない
	game.battle.enemy_hp = 1
	game.rush_phase.begin([0])
	game.rush.enter(0, &"debug")
	var hits := [0]
	game.turn_resolved.connect(func(r: Dictionary) -> void:
		for e: Dictionary in r.player_events:
			hits[0] += 1 if e.type == &"damage_enemy" else 0)
	for i in 20:
		if game.battle.outcome != Battle.Outcome.ONGOING or not game.rush.is_active():
			break
		await _spin()
	if game.battle.outcome == Battle.Outcome.WIN:
		_check(await _until(func() -> bool: return presenter.director.in_field()), "RUSH の撃破は全画面の戦場で見せる")
		_check(await _phase(SlotGame.Phase.VICTORY) and game.battle.enemy_hp == 0, "RUSH の撃破で勝利になる（攻撃の出来事 %d 件）" % hits[0])
		await _shot("rush_win")
	else:
		_check(false, "RUSH 中に撃破できなかった（テストの前提が崩れた）")
	await _check_stall(presenter)
	await _check_rush_end(presenter)
	await _check_tempo()
	await _check_jackpot_dive(presenter)
	print("battle_flow_check: %s" % ("すべて通過" if _fail == 0 else "%d 件失敗" % _fail))
	get_tree().quit(1 if _fail > 0 else 0)


## 演出が途中で途切れても、戦闘に取り残されない（敵を倒したとき・敵の番）。
func _check_stall(presenter: BattlePresenter) -> void:
	main._restart()
	game.battle.enemy_hp = 1
	await _three()
	await _phase(SlotGame.Phase.PLAYER_BATTLE)
	presenter.reset()   # 続きを見せるものがいなくなる
	_check(game.phase == SlotGame.Phase.PLAYER_BATTLE and game.battle.outcome == Battle.Outcome.WIN, "敵を倒したところで演出が途切れる")
	_check(await _until(func() -> bool: return game.phase == SlotGame.Phase.VICTORY, 10.0), "途切れても勝利へ進む")
	main._restart()
	game.battle.enemy_hp = 100000
	await _three()
	await _phase(SlotGame.Phase.ENEMY_PREPARING)
	presenter.reset()
	_check(await _until(func() -> bool: return game.phase == SlotGame.Phase.PLAYER_READY and _slot_view(), 10.0) and game.battle.turn == 2, "敵の番で途切れても、次のターンへ進む")


## RUSH が敵を倒さずに終わる: 締めの一撃を全画面で見せて筐体へ戻る。合計は見せるだけで、HP は減らない。
func _check_rush_end(presenter: BattlePresenter) -> void:
	main._restart()
	game.battle.enemy_hp = 100000
	var hp: int = game.battle.enemy_hp
	var done := [0]
	presenter.play_rush_end(4321, 1, func() -> void: done[0] += 1)
	_check(not main.stage.cabinet.pull_lever() or game.battle.spin_count == 0, "RUSH の締めの間はレバーで回転が始まらない")
	_check(await _until(func() -> bool: return presenter.director.in_field()), "RUSH の終わりは全画面の戦場で見せる")
	_check(await _until(func() -> bool: return done[0] == 1 and _slot_view()), "RUSH の締めのあと、筐体の画面へ戻る")
	_check(game.battle.enemy_hp == hp and presenter._hp[0] == hp, "RUSH の合計を見せても、敵の HP は二重に減らない")


## 演出の速さは、同じ攻撃の見せ方の長さだけを変える（戦闘の計算は test_battle_turn が演出なしと比べる）。
func _check_tempo() -> void:
	var seen: Array[String] = []
	var times: Array[int] = []
	for tempo in [FxSettings.BattleTempo.CINEMATIC, FxSettings.BattleTempo.MINIMAL]:
		FxSettings.battle_tempo = tempo
		main.presenter.reset()
		game.battle.player_max_hp = 60
		main._restart()
		game.battle.enemy_hp = 1000
		var t := Time.get_ticks_msec()
		main.presenter._token += 1
		main.presenter.active = true
		main.presenter._set_fast(false)
		main.presenter.director.jump_to_field(&"WIDE")
		var ok: bool = await main.presenter._play_attacks({"events": [{"step": &"attack", "type": &"damage_enemy", "spin": 1, "amount": 30, "symbol": &"seven"}], "basic": false}, main.presenter._token)
		times.append(Time.get_ticks_msec() - t)
		seen.append("%s %d %d" % [ok, main.presenter._hp[0], game.battle.enemy_hp])
	FxSettings.battle_tempo = FxSettings.BattleTempo.STANDARD
	main.presenter.reset()
	_check(seen[0] == seen[1], "演出の速さを変えても、表示の結果は同じ（%s）" % seen[0])
	_check(times[1] * 2 < times[0], "最短では必殺技が短くなる（%d ms → %d ms）" % [times[0], times[1]])


## 大当たりのターンだけの突入: 設定に従い、途中で打ち切っても祭壇・暗さ・図柄・曲が残らない。
func _check_jackpot_dive(presenter: BattlePresenter) -> void:
	main._restart()
	var plan := {"events": [{"type": &"damage_enemy", "symbol": &"sword"}, {"type": &"damage_enemy", "symbol": &"rainbow_seven"}, {"type": &"damage_enemy", "symbol": &"bar"}]}
	_check(presenter._jackpot_symbol(plan) == &"rainbow_seven", "大当たりが複数なら、いちばん強い図柄で突入する")
	_check(presenter._jackpot_symbol({"events": [{"type": &"damage_enemy", "symbol": &"bolt"}]}) == &"", "大当たりが無いターンは、ふつうの突入")
	FxSettings.special_mode = FxSettings.SpecialMode.FIRST_ONLY
	presenter._seen_special.clear()
	_check(presenter._special_allowed(&"seven") and presenter._want_special(&"seven") and not presenter._special_allowed(&"seven"), "「初回だけ」では、突入は数えず必殺技で 1 回と数える")
	FxSettings.special_mode = FxSettings.SpecialMode.ALWAYS
	var engine: FateEngine3D = main.stage.cabinet.engine
	var clean := func() -> bool: return engine.surge == 0.0 and main.stage.lcd.hush == 0.0 and presenter._seals == null and not presenter._hush and not presenter._special
	presenter._token += 1
	var ended := [false]
	var run := func() -> void:
		await presenter._gather_jackpot(&"seven", presenter._token)
		ended[0] = true
	run.call()
	_check(await _until(func() -> bool: return engine.surge > 0.3 and presenter._seals != null), "大当たりの突入で祭壇が目を覚ます")
	presenter.reset()
	_check(await _until(func() -> bool: return ended[0]) and clean.call(), "途中でやり直しても、祭壇・暗さ・図柄が元へ戻る")


func _shot(name: String) -> void:
	if out == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg(out.path_join(name + ".jpg"), 0.92)

extends Node
## ランを画面で通す確認: タイトル → マップ → 戦闘 → 勝利 → 報酬（リール改造を含む）→ マップ → 次の戦闘（HP 持ち越し）
## → 敗北 → ランの終わり → 新しいラン。スクリーンショットを <出力先> に保存する。
## 実行: godot --path . --resolution 1920x1080 res://tests/run_check.tscn -- <出力先>

var _out := "/tmp/run"
var _fail := 0
var _shots := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.seed_value = 20261222
	main.play_intro = false
	main.save_path = "user://test_run_save.dat"
	if FileAccess.file_exists(main.save_path):
		DirAccess.remove_absolute(main.save_path)
	add_child(main)
	if "fast" in OS.get_cmdline_user_args():
		FastRender.apply(main)   # 3D を粗く描いて速くする（進行だけの確認）
	_run.call_deferred(main)


func _check(cond: bool, what: String) -> void:
	print("%s %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		_fail += 1


func _shot(name: String) -> void:
	for i in 2:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	_shots += 1
	img.save_png("%s/%02d_%s.png" % [_out, _shots, name])


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await get_tree().process_frame


func _wait_ready(game: SlotGame, limit: float = 20.0) -> void:
	var waited := 0.0
	while not game.can_play() and game.battle.outcome == Battle.Outcome.ONGOING and waited < limit:
		await get_tree().create_timer(0.1).timeout
		waited += 0.1


func _lined(game: SlotGame, reel: int, t: int, aim: StringName) -> bool:
	var model := game.machine.reels[reel]
	var strip: ReelStrip = game.machine.config.strips[reel]
	var pos := model.pos_mk_at(t)
	var base := posmod((pos + ReelModel.MK - 1) / ReelModel.MK, model.strip_len)
	var target := base + game.provide_slip(reel, pos, base)
	return strip.symbol_at(target) == aim


## 1 スピン。aim を指定すると、その絵柄が中段に止まる瞬間を探して止める。
func _spin(main: Node, aim: StringName = &"") -> void:
	var game: SlotGame = main.game
	await _key(KEY_SPACE)
	await get_tree().create_timer(0.9).timeout
	for reel in 3:
		var cab: Cabinet3D = main.stage.cabinet
		var t := cab.now_usec()
		if aim != &"":
			for k in 4000:
				if _lined(game, reel, t + k * 1000, aim):
					t += k * 1000
					break
		while cab.now_usec() < t:
			await get_tree().process_frame
		game.machine.stop_reel(reel, t)
		await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout


## 戦闘以外の画面を、最初の選択肢で進めていく。BATTLE か終わりの画面になったら戻る。reel_edits に改造の回数を足す。
func _advance(main: Node, counts: Dictionary) -> void:
	var run: RunState = main.run
	var ov: RunOverlay = main.run_overlay
	ov.map_instant = true
	for step in 60:
		await get_tree().process_frame
		if run.screen == RunState.Screen.BATTLE or run.screen == RunState.Screen.RUN_WON or run.screen == RunState.Screen.RUN_LOST:
			return
		if not run.pending_reel_edit().is_empty():
			if not counts.has("edit_shot"):
				counts["edit_shot"] = true
				await _shot("reel_pick")
			var before: int = main.game.build.length(0)
			var op: StringName = run.pending_reel_edit().get("op", &"")
			ov._apply_edit(op, 0, 2)
			if run.pending_reel_edit().is_empty():
				counts["edits"] = int(counts.get("edits", 0)) + 1
				print("     リール改造 %s: 左リール %d → %d コマ" % [op, before, main.game.build.length(0)])
			else:
				run.cancel_reel_edit()
			continue
		var name: String = ["map", "battle", "reward", "shop", "rest", "event"][run.screen]
		if not counts.has(name):
			counts[name] = true
			await _shot(name)
		match run.screen:
			RunState.Screen.MAP:
				_check(ov.press_hotkey(0), "マップで次のマスを選べる")
			RunState.Screen.REWARD:
				var took := false
				var list: Array = run.rewards()
				for i in list.size():
					if not list[i].get("taken", false):
						ov.press_hotkey(i)
						await get_tree().process_frame
						if ov._open_reward >= 0:
							if not counts.has("choice_shot"):
								counts["choice_shot"] = true
								await _shot("reward_choice")
							ov.press_hotkey(0)
						took = true
						break
				if not took or int(counts.get("reward_guard", 0)) > 12:
					ov.press_enter()
				counts["reward_guard"] = int(counts.get("reward_guard", 0)) + 1
			RunState.Screen.SHOP:
				if not counts.has("bought"):
					counts["bought"] = true
					ov.press_hotkey(0)
				else:
					ov.press_enter()
			RunState.Screen.REST:
				if not ov.press_hotkey(0):
					ov.press_enter()
			RunState.Screen.EVENT, RunState.Screen.WORKSHOP:
				if not ov.press_hotkey(0):
					ov.press_enter()
			RunState.Screen.TRIAL:   # 試練そのものは trial_look で確かめる
				run.leave()
	_check(false, "画面が進まない（60 手で戦闘にも終わりにも着かない）")


func _run(main: Node) -> void:
	var game: SlotGame = main.game
	var run: RunState = main.run
	var ov: RunOverlay = main.run_overlay
	await get_tree().create_timer(0.3).timeout
	_check(ov.visible and not main.hud.visible, "起動するとタイトルが出て、戦闘の HUD は隠れている")
	await _shot("title")
	await _key(KEY_SPACE)
	_check(game.machine.state == SlotMachine.State.IDLE, "タイトルやマップではレバーを引けない")
	_check(ov.press_enter(), "タイトルから始められる")
	_check(ov.character_screen.visible, "主人公を選ぶ画面が出る")
	ov.character_screen.confirm()
	await get_tree().process_frame
	_check(run.screen == RunState.Screen.REWARD and ov.hotkey_count() > 0, "始めると、最初の装備を選ぶ画面が出る")
	var counts := {}
	await _advance(main, counts)
	_check(run.screen == RunState.Screen.BATTLE, "マップから戦闘に入る")
	_check(not ov.visible and main.hud.visible, "戦闘中はランの画面が消えて HUD が出る")
	var first_enemy: String = game.battle.enemy_name
	_check(game.battle.player_hp == run.hp, "戦闘の HP はランの HP（%d）" % run.hp)
	await _wait_ready(game)
	await _shot("battle1")
	# 1 回だけ普通に回して被弾なども通す → そのあと敵の HP を 1 にして倒す
	game.battle.enemy_hp = 1
	for i in 12:
		if game.battle.outcome != Battle.Outcome.ONGOING:
			break
		await _wait_ready(game)
		await _spin(main, &"sword")
	_check(game.battle.outcome == Battle.Outcome.WIN, "敵を倒せる")
	await get_tree().create_timer(0.6).timeout
	await _shot("victory")
	var waited := 0.0
	while run.screen == RunState.Screen.BATTLE and waited < 12.0:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
	_check(run.screen == RunState.Screen.REWARD, "勝つと報酬の画面になる")
	_check(ov.visible and not main.hud.visible, "報酬の画面が出て HUD が隠れる")
	var hp_after: int = run.hp
	# セーブと「つづきから」: 報酬の画面で保存されていて、読み直すと同じ状態に戻る
	main.marking.toggle(&"sword")
	main._save_run()
	_check(FileAccess.file_exists(main.save_path), "戦闘の外でランが自動保存される")
	var gold_before: int = run.gold
	var screen_before: int = run.screen
	main.marking.clear()
	_check(main._load_run(), "セーブを読み込める")
	_check(main.marking.has_mark(&"sword"), "マーキングの指定がセーブから戻る")
	run = main.run
	_check(run.gold == gold_before and run.screen == screen_before and run.hp == hp_after, "読み込むと同じ画面・HP・ゴールドに戻る")
	await _advance(main, counts)
	_check(run.screen == RunState.Screen.BATTLE, "報酬のあと、マップを通って次の戦闘に入る")
	print("     1 戦目: %s → 2 戦目: %s　レリック %d　ゴールド %d　改造 %d 回" % [first_enemy, game.battle.enemy_name, run.relics().size(), run.gold, int(counts.get("edits", 0))])
	_check(game.battle.player_hp == run.hp and run.hp <= run.max_hp, "HP が次の戦闘へ持ち越される（勝利直後 %d → いま %d）" % [hp_after, run.hp])
	_check(game.battle.enemy_hp == game.battle.enemy_max_hp, "次の敵は HP 満タンで始まる")
	await _wait_ready(game)
	await _shot("battle2")
	_check(game.can_play(), "次の戦闘でレバーを引ける")
	# 負ける: HP を 1 にして、敵が攻撃するまで回す
	for t in 12:
		if game.battle.outcome != Battle.Outcome.ONGOING:
			break
		game.battle.player_hp = 1
		game.battle.player_block = 0
		await _wait_ready(game)
		if game.battle.outcome == Battle.Outcome.ONGOING:
			await _spin(main)
	waited = 0.0
	while run.screen == RunState.Screen.BATTLE and waited < 40.0:
		game.battle.player_hp = mini(game.battle.player_hp, 1)
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
		if game.can_play():
			await _spin(main)
	_check(run.screen == RunState.Screen.RUN_LOST, "負けるとランの終わりの画面になる")
	_check(not FileAccess.file_exists(main.save_path), "ランが終わるとセーブが消える")
	await _shot("run_lost")
	_check(ov.press_enter(), "新しいランを始められる")
	ov.character_screen.confirm()
	if ov._prep:   # 途中の戦闘で素材が落ちた回は、出発の準備の画面が挟まる
		_check(ov.press_enter(), "持ち込まずに出発できる")
	await get_tree().create_timer(0.3).timeout
	run = main.run
	_check(run.screen == RunState.Screen.REWARD and run.act == 1 and run.hp == run.max_hp, "新しいランは最初の装備選びから、HP 満タンで始まる")
	_check(main.marking.is_empty(), "新しいランはマーキング未指定から")
	await _shot("new_run")
	print("%d 件の失敗" % _fail)
	get_tree().quit(_fail)

extends Node
## 1戦を通して遊べることの確認: 実際のキー入力で数ターン回し、戦闘が進むこと・勝敗が付くこと・やり直せることを見る。
## 使い方: godot --path . --resolution 1920x1080 res://tests/play_check.tscn -- <スクリーンショットの出力先>

var _fail := 0
var _out := "/tmp/play"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false   # 1 戦だけの確認（ランの画面を出さない）
	main.seed_value = 20261221
	main.play_intro = false
	add_child(main)
	if "fast" in OS.get_cmdline_user_args():
		FastRender.apply(main)   # 3D を粗く描いて速くする（進行だけの確認）
	_run.call_deferred(main)


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await get_tree().process_frame


func _check(cond: bool, what: String) -> void:
	print(("ok   " if cond else "FAIL ") + what)
	if not cond:
		_fail += 1


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_png("%s/%s.png" % [_out, name])


## レバーを引けるようになるまで待つ（演出の完了待ち）。勝敗が付いたら待たない。
func _wait_ready(game: SlotGame, limit: float = 12.0) -> void:
	var waited := 0.0
	while not game.can_play() and game.battle.outcome == Battle.Outcome.ONGOING and waited < limit:
		await get_tree().create_timer(0.1).timeout
		waited += 0.1


## 1 スピン（レバー → 3 停止）。
func _spin() -> void:
	await _key(KEY_SPACE)
	await get_tree().create_timer(0.9).timeout
	await _key(KEY_J)
	await _key(KEY_K)
	await _key(KEY_L)
	await get_tree().create_timer(0.3).timeout


func _run(main: Node) -> void:
	var game: SlotGame = main.game
	var b := game.battle
	var enemy_acts := [0]
	game.enemy_turn_resolved.connect(func(_e: Array) -> void: enemy_acts[0] += 1)
	await get_tree().create_timer(0.4).timeout
	await _shot("01_start")
	_check(b.turn == 1 and game.spins_left == 3 and b.enemy_hp == b.rules.enemy_max_hp, "戦闘開始時の状態（ターン 1・残り 3 回）")
	await _spin()
	await _wait_ready(game)
	_check(b.spin_count == 1 and game.spins_left == 2 and enemy_acts[0] == 0, "1 スピン進む（残り 2 回、敵はまだ動かない）")
	await _shot("02_spin1")
	await _spin()
	await _wait_ready(game)
	await _shot("03_last_spin")
	await _spin()
	# 3 回目のあとは敵のターン。その間はレバーを連打しても、押しっぱなしにしても進まない
	var spins_before := b.spin_count
	var saw_enemy_turn := false
	var hold := InputEventKey.new()
	hold.physical_keycode = KEY_SPACE
	hold.keycode = KEY_SPACE
	hold.pressed = true
	Input.parse_input_event(hold)
	for i in 30:
		if game.phase in [SlotGame.Phase.ENEMY_PREPARING, SlotGame.Phase.ENEMY_ATTACK, SlotGame.Phase.ENEMY_RESOLVING]:
			if not saw_enemy_turn:
				saw_enemy_turn = true
				await _shot("04_enemy_turn")
			# 押すのは準備・攻撃の間だけ。決着の見せ終わり（RESOLVING）の最後のフレームで押すと、
			# 入力が処理される前に次のターンが始まり、正しく受け付けられてしまう（テスト側の競合）
			if game.phase != SlotGame.Phase.ENEMY_RESOLVING:
				await _key(KEY_SPACE)
				var echo := hold.duplicate() as InputEventKey
				echo.echo = true
				Input.parse_input_event(echo)
		await get_tree().create_timer(0.1).timeout
		if game.can_play():
			break
	var release := hold.duplicate() as InputEventKey
	release.pressed = false
	Input.parse_input_event(release)
	await _wait_ready(game)
	await get_tree().create_timer(0.3).timeout
	_check(saw_enemy_turn and enemy_acts[0] == 1, "3 回スピン後に敵が 1 回行動する")
	print("     フェーズ %d　ターン %d　残り %d　スピン数 %d（敵ターン前 %d）　敵の行動 %d　RUSH %s　追加 %d" % [game.phase, b.turn, game.spins_left, b.spin_count, spins_before, enemy_acts[0], game.rush.is_active(), game.free_spins])
	_check(b.spin_count == spins_before and main.stage.cabinet.machine.state == SlotMachine.State.IDLE, "敵の行動中に SPACE を連打・長押ししても次のスピンは始まらない")
	_check(b.turn == 2 and game.spins_left == 3 and game.can_play(), "敵の行動が終わると次のターン（残り 3 回）")
	await _shot("05_turn2")
	for i in 180:
		if b.outcome != Battle.Outcome.ONGOING:
			break
		await _wait_ready(game)
		if b.outcome != Battle.Outcome.ONGOING:
			break
		await _spin()
	print("     %d ターン・%d スピン後: 敵 HP %d / 自分 HP %d / 結果 %d / 敵の行動 %d 回" % [b.turn, b.spin_count, b.enemy_hp, b.player_hp, b.outcome, enemy_acts[0]])
	_check(b.outcome != Battle.Outcome.ONGOING, "180 スピン以内に勝敗が付く")
	await get_tree().create_timer(1.5).timeout
	await _shot("06_game_over")
	var spins := b.spin_count
	await _key(KEY_SPACE)
	await get_tree().create_timer(0.3).timeout
	_check(main.stage.cabinet.machine.state == SlotMachine.State.IDLE and b.spin_count == spins, "勝敗が付いたあとはレバーが効かない")
	await _key(KEY_R)
	_check(main.game.battle.turn == 1 and main.game.battle.enemy_hp == b.rules.enemy_max_hp and main.game.can_play(), "R でやり直せる")
	await _spin()
	_check(main.game.battle.spin_count == 1, "やり直したあとも遊べる")
	await _wait_ready(main.game)
	# 大当たりの強制（デバッグ）
	await _key(KEY_F3)
	await _key(KEY_SPACE)
	_check(main.game.jackpot_flag, "F3 で次ゲームの大当たりフラグが立つ")
	get_tree().quit(_fail)

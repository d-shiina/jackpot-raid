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
	main.seed_value = 20261221
	main.play_intro = false
	add_child(main)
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


func _turn() -> void:
	await _key(KEY_SPACE)
	await get_tree().create_timer(0.9).timeout
	await _key(KEY_J)
	await _key(KEY_K)
	await _key(KEY_L)
	await get_tree().create_timer(0.5).timeout


func _run(main: Node) -> void:
	var game: SlotGame = main.game
	var b := game.battle
	await get_tree().create_timer(0.4).timeout
	await _shot("01_start")
	_check(b.turn == 0 and b.enemy_hp == b.rules.enemy_max_hp, "戦闘開始時の状態")
	await _turn()
	_check(b.turn == 1, "1ターン進む（レバー → 3停止 → 役判定 → 敵の行動）")
	await _shot("02_turn1")
	var shot_win := false
	for i in 60:
		if not game.can_play():
			break
		await _turn()
		if not shot_win and b.enemy_hp < b.rules.enemy_max_hp:
			shot_win = true
			await _shot("03_after_hit")
	print("     %d ターン後: 敵 HP %d / 自分 HP %d / 結果 %d" % [b.turn, b.enemy_hp, b.player_hp, b.outcome])
	_check(b.outcome != Battle.Outcome.ONGOING, "60ターン以内に勝敗が付く")
	await _shot("04_game_over")
	var turns := b.turn
	await _key(KEY_SPACE)
	await get_tree().create_timer(0.3).timeout
	_check(main.stage.cabinet.machine.state == SlotMachine.State.IDLE and b.turn == turns, "勝敗が付いたあとはレバーが効かない")
	await _key(KEY_R)
	_check(main.game.battle.turn == 0 and main.game.battle.enemy_hp == b.rules.enemy_max_hp and main.game.can_play(), "R でやり直せる")
	await _turn()
	_check(main.game.battle.turn == 1, "やり直したあとも遊べる")
	# 大当たりの強制（デバッグ）
	await _key(KEY_F3)
	await _key(KEY_SPACE)
	_check(main.game.jackpot_flag, "F3 で次ゲームの大当たりフラグが立つ")
	get_tree().quit(_fail)

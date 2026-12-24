extends Node
## 入力経路の確認（3D 画面）: 実際のキーイベントと、3D のレバー・ボタンへのマウスクリックが効くこと。
## 2D 版は tests/input_check_2d.tscn。
## 使い方: godot --path . --resolution 1920x1080 res://tests/input_check.tscn
## （クリック位置をビューポート座標で送るので、基準解像度で実行する）

var _fail := 0


func _ready() -> void:
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false   # 1 戦だけの確認（ランの画面を出さない）
	# 結果が毎回同じになるようシードを固定する（当たりの大きさで演出の長さが変わり、待ち時間がずれるため）
	main.seed_value = 20261221
	add_child(main)
	if "fast" in OS.get_cmdline_user_args():
		FastRender.apply(main)   # 3D を粗く描いて速くする（進行だけの確認）
	_run.call_deferred(main.get_node("SlotStage"))


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await get_tree().process_frame


func _click(world: Vector3) -> void:
	# 当たりの直後はカメラがまだ戻る途中のことがある。描画の遅い環境では 1 コマで 100px 以上ずれるので、落ち着いてから押す
	var cam := get_viewport().get_camera_3d()
	var pos := cam.unproject_position(world)
	for i in 60:
		await get_tree().process_frame
		var next := cam.unproject_position(world)
		var still := pos.distance_to(next) < 4.0
		pos = next
		if still:
			break
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		Input.parse_input_event(ev)
		await get_tree().process_frame


func _check(cond: bool, what: String) -> void:
	print(("ok   " if cond else "FAIL ") + what)
	if not cond:
		_fail += 1


func _wait_ready(game: SlotGame, limit: float = 12.0) -> void:
	var waited := 0.0
	while not game.can_play() and game.battle.outcome == Battle.Outcome.ONGOING and waited < limit:
		await get_tree().create_timer(0.1).timeout
		waited += 0.1


func _run(stage: SlotStage3D) -> void:
	var m := stage.cabinet.machine
	var game: SlotGame = get_child(0).game
	await get_tree().create_timer(0.3).timeout
	# 登場演出中はレバーを引けない。Enter で飛ばせる（飛ばす操作とレバーは別）
	# ソフトウェア描画は最初のフレームに数秒かかり、起動時の登場演出が終わっていることがあるので、ここで流し直す
	get_child(0)._play_intro()
	await get_tree().process_frame
	await _key(KEY_SPACE)
	_check(m.state == SlotMachine.State.IDLE, "登場演出中の SPACE は破棄される")
	await _key(KEY_ENTER)
	_check(m.state == SlotMachine.State.IDLE and stage.battle_camera.is_player_view(), "Enter で登場演出を飛ばす（レバーは引かれない）")
	await _key(KEY_SPACE)
	_check(m.state != SlotMachine.State.IDLE, "SPACE でレバーオン")
	await get_tree().create_timer(1.0).timeout
	await _key(KEY_J)
	await _key(KEY_K)
	await _key(KEY_L)
	await get_tree().create_timer(0.6).timeout
	_check(m.state == SlotMachine.State.IDLE and m.stop_order() == [0, 1, 2], "J / K / L で停止")
	await _wait_ready(game)
	await _click(stage.cabinet.lever_world_position())
	_check(m.state != SlotMachine.State.IDLE, "レバーのクリックでレバーオン")
	await get_tree().create_timer(1.0).timeout
	for i in [2, 0, 1]:
		await _click(stage.cabinet.button_world_position(i))
	await get_tree().create_timer(0.6).timeout
	_check(m.state == SlotMachine.State.IDLE and m.stop_order() == [2, 0, 1], "停止ボタンのクリックで停止（押し順自由）")
	# 何もない場所のクリックでは動かない
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = Vector2(40, 40)
	ev.global_position = ev.position
	Input.parse_input_event(ev)
	await get_tree().process_frame
	_check(m.state == SlotMachine.State.IDLE, "筐体の外のクリックでは動かない")
	# 3 回目のスピン。止めた直後の SPACE もレバーのクリックも、敵の行動が終わるまで通らない
	await _wait_ready(game)
	await _key(KEY_SPACE)
	await get_tree().create_timer(1.0).timeout
	await _key(KEY_J)
	await _key(KEY_K)
	await _key(KEY_L)
	await _key(KEY_SPACE)
	_check(m.state == SlotMachine.State.IDLE and game.spins_left == 0, "3 回使い切った直後の SPACE は破棄される")
	# 攻撃の演出中（自分の攻撃が始まってから）の早送り。Enter は早送りだけで、レバーは引かれない
	for i in 200:
		if game.phase == SlotGame.Phase.PLAYER_BATTLE:
			break
		await get_tree().process_frame
	_check(game.phase == SlotGame.Phase.PLAYER_BATTLE, "3 回転のあと 3D 戦闘へ移る")
	var hp_now := [game.battle.enemy_hp, game.battle.player_hp]
	await _key(KEY_ENTER)
	await _key(KEY_ENTER)
	_check(get_child(0).presenter.director.rate > 1.0 and m.state == SlotMachine.State.IDLE, "Enter で早送り（レバーは引かれない）")
	_check(hp_now[0] == game.battle.enemy_hp, "早送りを 2 度押しても敵の HP は変わらない")
	# 敵の行動が始まるのを待ってからクリックする（秒数で待つと、描画の遅い環境では敵のターンが先に終わってしまう）
	for i in 400:
		if game.phase == SlotGame.Phase.ENEMY_PREPARING or game.phase == SlotGame.Phase.ENEMY_ATTACK:
			break
		await get_tree().process_frame
	var in_enemy_turn := game.phase == SlotGame.Phase.ENEMY_PREPARING or game.phase == SlotGame.Phase.ENEMY_ATTACK
	var ev2 := InputEventMouseButton.new()
	ev2.button_index = MOUSE_BUTTON_LEFT
	ev2.pressed = true
	ev2.position = get_viewport().get_camera_3d().unproject_position(stage.cabinet.lever_world_position())
	ev2.global_position = ev2.position
	# 同じフレームで処理させる（フレームをまたぐと、その間に敵のターンが終わることがある）
	get_viewport().push_input(ev2)
	_check(in_enemy_turn and m.state == SlotMachine.State.IDLE and game.battle.spin_count == 3, "敵の行動中はレバーのクリックも通らない")
	ev2 = ev2.duplicate()
	ev2.pressed = false
	get_viewport().push_input(ev2)
	await _wait_ready(game)
	await get_tree().create_timer(0.3).timeout
	_check(m.state == SlotMachine.State.IDLE and game.battle.spin_count == 3, "ためておいた入力で次のターンが勝手に始まらない")
	_check(stage.battle_camera.is_player_view() and stage.cabinet.visible, "筐体の画面へ戻っている")
	await _key(KEY_SPACE)
	_check(m.state != SlotMachine.State.IDLE, "敵の行動が終わったあとの SPACE でレバーオン")
	await _key(KEY_F1)
	_check(true, "F1 でデバッグ表示（エラーなし）")
	get_tree().quit(_fail)

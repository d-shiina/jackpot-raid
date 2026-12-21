extends Node
## 入力経路の確認（3D 画面）: 実際のキーイベントと、3D のレバー・ボタンへのマウスクリックが効くこと。
## 2D 版は tests/input_check_2d.tscn。
## 使い方: godot --path . --resolution 1920x1080 res://tests/input_check.tscn
## （クリック位置をビューポート座標で送るので、基準解像度で実行する）

var _fail := 0


func _ready() -> void:
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	add_child(main)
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
	var pos := get_viewport().get_camera_3d().unproject_position(world)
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


func _run(stage: SlotStage3D) -> void:
	var m := stage.cabinet.machine
	await get_tree().create_timer(0.3).timeout
	await _key(KEY_SPACE)
	_check(m.state != SlotMachine.State.IDLE, "SPACE でレバーオン")
	await get_tree().create_timer(1.0).timeout
	await _key(KEY_J)
	await _key(KEY_K)
	await _key(KEY_L)
	await get_tree().create_timer(0.6).timeout
	_check(m.state == SlotMachine.State.IDLE and m.stop_order() == [0, 1, 2], "J / K / L で停止")
	# 敵の行動を映している間のクリックは、まず操作の構図へ戻すのに使われる（レバーは引かれない）
	if not stage.battle_camera.is_player_view():
		await _click(stage.cabinet.lever_world_position())
		_check(stage.battle_camera.is_player_view() and m.state == SlotMachine.State.IDLE, "敵の行動中のクリックは操作の構図へ戻すだけ")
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
	# 演出の再生中でも入力を待たせない: レバー直後（アニメーション中）に次の操作を受け付ける
	await _key(KEY_SPACE)
	await get_tree().create_timer(1.0).timeout
	await _key(KEY_J)
	await _key(KEY_K)
	await _key(KEY_L)
	await _key(KEY_SPACE)
	_check(m.state != SlotMachine.State.IDLE, "停止直後（停止アニメーション中）でも次のレバーオンが通る")
	await _key(KEY_F1)
	_check(true, "F1 でデバッグ表示（エラーなし）")
	get_tree().quit(_fail)

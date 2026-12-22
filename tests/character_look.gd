extends Node
## プレイヤーキャラクターの確認: 全員の全部の動きを 1 枚に並べ、マップ（待機・走り）と野営地に出した姿を撮る。
## 使い方: godot --path . --resolution 1920x1080 res://tests/character_look.tscn -- <出力先> [lineup|game]

const ACTIONS: Array[Array] = [["idle", 0.5], ["walk", 0.0], ["run", 0.0], ["attack", 0.45], ["hit", 0.2], ["victory", 1.0], ["rush", 1.0]]

var _out := "/tmp/character"
var _fail := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _check(cond: bool, what: String) -> void:
	print("%s %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		_fail += 1


func _shot(name: String) -> void:
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.linear_to_srgb()
	img.save_png("%s/%s.png" % [_out, name])
	print("saved ", name)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.has("game"):
		await _lineup()
	if not args.has("lineup"):
		await _game()
	print("失敗 %d" % _fail)
	get_tree().quit(1 if _fail > 0 else 0)


## 動きの一覧。手前の列が正面、奥の列が後ろ姿。
func _lineup() -> void:
	var root := Node3D.new()
	add_child(root)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.55, 0.60)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.80, 0.86, 0.95)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -34.0, 0.0)
	sun.light_color = Color(1.0, 0.90, 0.72)
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 24.0
	cam.position = Vector3(0, 1.3, 9.6)
	root.add_child(cam)
	cam.look_at(Vector3(0, 1.05, 0))
	cam.current = true
	for path in PlayerCharacter3D.ROSTER:
		var made: Array[PlayerCharacter3D] = []
		for row in 2:
			for i in ACTIONS.size():
				var c: PlayerCharacter3D = (load(PlayerCharacter3D.SCENE) as PackedScene).instantiate()
				c.data = load(path)
				c.position = Vector3((i - 3) * 1.0, 1.12 * row, 0)
				c.rotation_degrees.y = 25.0 if row == 0 else 160.0
				root.add_child(c)
				made.append(c)
				var anim: StringName = ACTIONS[i][0]
				_check(c.has_action(anim), "%s に %s がある" % [c.data.id, anim])
				c._anim.play(anim)
				c._anim.seek(ACTIONS[i][1], true)
				c._anim.pause()
		await _shot("lineup_%s" % made[0].data.id)
		# 取り付け位置が骨と一緒に動くこと、動きの終わりの合図
		var c := made[0]
		for place: StringName in PlayerCharacter3D.SOCKETS:
			_check(c._skeleton.find_bone(PlayerCharacter3D.SOCKETS[place]) >= 0, "%s の取り付け位置 %s" % [c.data.id, place])
		var hand := c.socket(&"hand_r")
		c._anim.play(&"idle")
		c._anim.seek(0.0, true)
		await get_tree().process_frame
		var before := hand.global_position
		c._anim.play(&"attack")
		c._anim.seek(0.45, true)
		c._anim.pause()
		for i in 2:
			await get_tree().process_frame
		_check(before.distance_to(hand.global_position) > 0.1, "%s の右手に付けた物が攻撃で動く" % c.data.id)
		c.play_idle()
		c.play_hit()
		var got: StringName = await c.action_finished
		_check(got == &"hit" and c._anim.current_animation == &"idle", "%s は被弾のあと待機へ戻る" % c.data.id)
		await get_tree().process_frame
		for m in made:
			m.free()
	root.free()


func _game() -> void:
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.seed_value = 20261222
	main.play_intro = false
	main.save_path = ""
	main.show_title = false
	add_child(main)
	await get_tree().process_frame
	var run: RunState = main.run
	run.skip_rewards()
	for n in PlayerCharacter3D.ROSTER.size():
		var id: StringName = (load(PlayerCharacter3D.ROSTER[PlayerCharacter3D.selected]) as CharacterData).id
		run.screen = RunState.Screen.MAP
		run.changed.emit()
		await get_tree().create_timer(0.8).timeout
		await _shot("map_idle_%s" % id)
		run.screen = RunState.Screen.REST
		run.changed.emit()
		await get_tree().create_timer(0.8).timeout
		await _shot("camp_%s" % id)
		# デバッグ表示（F1）を出して C で次のキャラクターへ
		var before := PlayerCharacter3D.selected
		main._debug.visible = true
		for pressed: bool in [true, false]:
			var ev := InputEventKey.new()
			ev.physical_keycode = KEY_C
			ev.pressed = pressed
			Input.parse_input_event(ev)
			await get_tree().process_frame
		main._debug.visible = false
		_check(PlayerCharacter3D.selected == (before + 1) % PlayerCharacter3D.ROSTER.size(), "C キーでキャラクターが替わる")
	run.screen = RunState.Screen.MAP
	run.changed.emit()
	await get_tree().create_timer(0.5).timeout
	var map: RunMap3D = main.run_overlay._map
	var from := map._player.position
	# 描画の遅い環境でも走っている途中を撮れるよう、時間を遅くする
	map.confirm()
	await get_tree().create_timer(0.4).timeout
	Engine.time_scale = 0.05
	_check(map._player._base == &"run" or map._player._base == &"walk", "移動中は走る・歩く")
	await _shot("map_move")
	Engine.time_scale = 1.0
	await get_tree().create_timer(1.5).timeout
	_check(map._player.position.distance_to(from) > 1.0, "次の部屋へ着く")
	_check(map._player._base == &"idle", "着いたら待機に戻る")
	# 戦闘の画面の顔。キャラクターを替えると一緒に替わる
	for n in PlayerCharacter3D.ROSTER.size():
		var c: CharacterData = load(PlayerCharacter3D.ROSTER[PlayerCharacter3D.selected])
		var faces := main.find_children("*", "PlayerPortrait", true, false)
		_check(not faces.is_empty() and (faces[0] as PlayerPortrait).texture == c.portrait, "%s の顔が出る" % c.id)
		await _shot("battle_%s" % c.id)
		PlayerCharacter3D.cycle(get_tree())

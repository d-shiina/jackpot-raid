extends Node
## カメラの各構図と、番人の動き・バリア演出の見た目の確認。戦闘のロジックは通らない。
## 使い方: godot --path . --resolution 1920x1080 res://tests/camera_check.tscn -- <スクリーンショットの出力先>

var _out := "/tmp/camera"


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


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_png("%s/%s.png" % [_out, name])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _run(main: Node) -> void:
	var stage: SlotStage3D = main.stage
	var cam := stage.battle_camera
	await _wait(0.5)
	for s: int in BattleCameraController.State.values():
		cam.go(s, 0.0)
		await _wait(0.4)
		await _shot("cam_%02d_%s" % [s, String(BattleCameraController.state_name(s)).to_lower()])
	# 番人の姿勢。ソフトウェア描画は数 fps で動きの途中を狙って撮れないので、要所の姿勢を直接作って撮る
	# （腕の付け根と切り口の見た目の確認。動きのタイミングは確認していない）
	cam.go(BattleCameraController.State.ENEMY_ATTACK, 0.0)
	var boss := stage.boss
	boss.set_process(false)
	boss.reset_pose()
	boss.arm_r.rotation.x = 0.9
	boss.rotation.x = -0.06
	await _wait(0.3)
	await _shot("boss_1_windup")
	boss.arm_r.rotation.x = -1.25
	boss.rotation.x = 0.10
	main.barrier.play(&"partial")
	main.barrier._tween.kill()
	main.barrier._alpha = 0.6
	await _wait(0.3)
	await _shot("boss_2_strike_partial_guard")
	boss.reset_pose()
	main.barrier.play(&"perfect")
	main.barrier._tween.kill()
	main.barrier._alpha = 0.95
	await _wait(0.3)
	await _shot("boss_3_perfect_guard")
	main.barrier._alpha = 0.0
	for arm: Node3D in [boss.arm_l, boss.arm_r]:
		arm.rotation.x = -0.9
	boss.arm_r.rotation.z = -0.45
	boss.arm_l.rotation.z = 0.45
	await _wait(0.3)
	await _shot("boss_4_guard")
	boss.reset_pose()
	boss.rotation.x = -0.26
	await _wait(0.3)
	await _shot("boss_5_hit")
	boss.reset_pose()
	boss.set_process(true)
	boss.play_down()
	await _wait(2.5)
	await _shot("boss_6_down")
	# 装備の発光（強化・覚醒・系統）
	boss.reset_pose()
	cam.go(BattleCameraController.State.PLAYER_SPIN, 0.0)
	var vfx: EquipVfx = main.equip_vfx
	for lv in [1, 2, 3]:
		vfx.set_level(lv)
		main.demo_reel_upgrade()
		await _wait(0.4)
		await _shot("equip_%d_plus%d" % [lv, lv])
	vfx.set_awaken(EquipVfx.Awaken.ENCHANT)
	for el: StringName in [&"thunder", &"flame", &"frost", &"blood", &"spirit", &"time", &"guard", &"gold"]:
		vfx.set_element(el)
		main.demo_reel_upgrade()
		await _wait(0.4)
		await _shot("equip_4_enchant_%s" % el)
	vfx.set_awaken(EquipVfx.Awaken.TRUE)
	await _wait(0.6)
	await _shot("equip_5_true_awaken_gold")
	print("done")
	get_tree().quit(0)

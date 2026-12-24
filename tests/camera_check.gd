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
	main.run_enabled = false   # 1 戦だけの確認（ランの画面を出さない）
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
	var only_attack := OS.get_cmdline_user_args().has("attack") or OS.get_cmdline_user_args().has("fate")
	var boss := stage.boss
	var vfx: EquipVfx = main.equip_vfx
	if not only_attack:
		await _run_states(main, stage, cam, boss, vfx)
	if not OS.get_cmdline_user_args().has("fate"):
		await _run_attacks(main, cam, vfx)
	await _run_fate(main, cam)
	print("done")
	get_tree().quit(0)


func _run_states(main: Node, stage: SlotStage3D, cam: BattleCameraController, boss: Boss3D, vfx: EquipVfx) -> void:
	for s: int in BattleCameraController.State.values():
		if s == BattleCameraController.State.BATTLEFIELD:
			continue   # 戦場の構図は BattleCameraDirector が決める
		cam.go(s, 0.0)
		await _wait(0.4)
		await _shot("cam_%02d_%s" % [s, String(BattleCameraController.state_name(s)).to_lower()])
	# 戦場の構図と障壁（1 ターンの流れは battle_turn_look、戦場の構図の一覧は battle_field_look）
	var presenter: BattlePresenter = main.presenter
	presenter.director.jump_to_field(&"HIT")
	for kind: StringName in [&"partial", &"perfect", &"guard"]:
		presenter._barrier(kind)
		main.barrier._tween.kill()
		main.barrier.scale = Vector3.ONE
		main.barrier._set_power(1.0)
		main.barrier._mat.set_shader_parameter("wave", 0.4)
		await _wait(0.3)
		await _shot("barrier_%s" % kind)
	main.barrier.clear()
	boss.play_down()
	await _wait(2.5)
	await _shot("boss_down")
	boss.reset_pose()
	presenter.director.jump_to_slot()
	# 装備の発光（強化・覚醒・系統）
	cam.go(BattleCameraController.State.PLAYER_SPIN, 0.0)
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


func _run_attacks(main: Node, cam: BattleCameraController, vfx: EquipVfx) -> void:
	# 攻撃の見た目（成立役 × 系統）。動きの途中は狙えないので、進み具合を固定して撮る
	vfx.set_awaken(EquipVfx.Awaken.NONE)
	main.presenter.director.jump_to_field(&"IMPACT")
	for pair: Array in [[&"sword", &"none"], [&"sword", &"flame"], [&"sword", &"time"], [&"bolt", &"thunder"], [&"sword", &"guard"], [&"heart", &"spirit"]]:
		main.attack_fx.freeze_progress = 0.45
		main.attack_fx.play(pair[0], pair[1], 0.8)
		await _wait(0.3)
		await _shot("attack_%s_%s" % [pair[0], pair[1]])
		for c in main.attack_fx.get_children():
			c.queue_free()
		await _wait(0.2)


func _run_fate(main: Node, cam: BattleCameraController) -> void:
	# 予告と運命干渉・神域干渉。操作の構図で、リール窓の上に何も重なっていないことを見る
	main.attack_fx.freeze_progress = -1.0
	main.presenter.director.jump_to_slot()
	cam.go(BattleCameraController.State.PLAYER_SPIN, 0.0)
	var fate: FateFx = main.fate
	for c: int in [FateFx.Cue.WEAK, FateFx.Cue.STRONG, FateFx.Cue.HOT, FateFx.Cue.PREMIUM]:
		fate.play_cue(c)
		await _wait(0.8)
		await _shot("fate_cue_%d" % c)
		fate.end_cue()
		await _wait(0.4)
	fate.begin_intervention()
	await _wait(0.8)
	await _shot("fate_intervention")
	var slowed: bool = main.time_director.get_scale(TimeDirector.WORLD) < 0.1 and main.stage.boss.time_scale < 0.1
	fate.resolve_intervention(true)
	# 描画の遅い環境では Tween が実時間より遅れるので、秒ではなくコマ数で待つ（60 fps なら 0.5 秒ぶん）
	var restored := false
	var frames := 0
	while not restored and frames < 30:
		await get_tree().process_frame
		frames += 1
		restored = is_equal_approx(main.time_director.get_scale(TimeDirector.WORLD), 1.0) and is_equal_approx(main.stage.boss.time_scale, 1.0) and main.stage.backdrop.tint == Color.WHITE and is_equal_approx(Engine.time_scale, 1.0)
	print("     決着から %d コマで復帰を確認" % frames)
	print("%s 運命干渉中は世界の時間が遅くなる" % ("ok  " if slowed else "FAIL"))
	print("%s 決着のあと、時間・色が元へ戻る" % ("ok  " if restored else "FAIL"))
	fate.play_divine()
	await _wait(1.6)
	await _shot("fate_divine")
	fate.reset()
	main.time_director.reset()
	await _wait(0.5)
	var clean: bool = is_equal_approx(main.stage.boss.time_scale, 1.0) and not fate.divine
	print("%s 神域干渉のあと reset で元へ戻る" % ("ok  " if clean else "FAIL"))

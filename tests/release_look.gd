extends Node
## 目押しガイド・早い遅いの表示・魔力ゲージ・運命解放の見た目の確認。
## 使い方: godot --path . --resolution 1920x1080 res://tests/release_look.tscn -- <出力先>

var _out := "/tmp/release"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.seed_value = 20261222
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
	print("shot ", name)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


## 狙った絵柄が offset_mk ずれた位置に来る時刻で止める（描画の速さに左右されないよう、筐体の時計ではなくロジックの時刻で押す）。
func _stop(main: Node, reel: int, offset_mk: int) -> void:
	var cab: Cabinet3D = main.stage.cabinet
	var m := cab.machine.reels[reel]
	var strip := cab.config.strips[reel]
	var t := maxi(cab.now_usec(), m.cruise_time())
	var wait := strip.length() * 1000
	for i in strip.length():
		if strip.symbols[i] == &"sword":
			wait = mini(wait, posmod(i * 1000 - offset_mk - m.pos_mk_at(t), strip.length() * 1000))
	while cab.now_usec() < t + wait * 1000000 / m.cruise_speed():
		await get_tree().process_frame
	cab.machine.stop_reel(reel, t + wait * 1000000 / m.cruise_speed())


func _run(main: Node) -> void:
	var game: SlotGame = main.game
	var cab: Cabinet3D = main.stage.cabinet
	FxSettings.aim_detail = true
	await _shot("00_guide_free")   # 刻印なしの細い帯
	main.marking.toggle(&"sword")
	await _wait(0.6)
	await _shot("01_guide")
	cab.pull_lever()
	await _wait(1.0)
	await _shot("02_spin")
	var offs := [200, -150, 800]
	for r in 3:
		cab.forced_slip = 0
		await _stop(main, r, offs[r])
	await _shot("03_feedback")
	cab.forced_slip = -1
	while not game.can_play():
		await _wait(0.1)
	# 3 回続けて ALL PERFECT だったことにして、魔力の吸収を見る
	var g := game.gauge
	for i in 3:
		var info := g.on_spin_end(true, false)
		game.mana_changed.emit(g.snapshot())
		game.mana_gained.emit(info)
		if i == 2:
			await _wait(0.6)
			await _shot("04_absorb")
		await _wait(1.6)
	await _shot("05_gauge6")
	game.debug_enabled = true
	game.debug_fill_mana()
	await _wait(1.6)
	await _shot("06_full")
	print("release ", main.release_fate())
	await _wait(0.5)
	await _shot("07_release")
	cab.pull_lever()
	await _wait(1.6)
	await _shot("08_release_spin")
	print("speed ", cab.machine.reel_speed_percent(0), " layer ", AudioManager._bgm_layer.playing, " ", AudioManager._bgm_layer.get_playback_position() - AudioManager._bgm.get_playback_position())
	get_tree().quit()

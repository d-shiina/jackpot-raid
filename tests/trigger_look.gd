extends Node
## 運命解放のレバーと、必殺技の封印ボタン（D-106）の確認と静止画。クリック・キー・状態の写し方を確かめる。
## 使い方: godot --path . --fixed-fps 20 --resolution 1920x1080 res://tests/trigger_look.tscn -- <出力先> [explorer|mage] [シリーズ]
## 画面なし（--headless）なら操作の確認だけ（数秒）。
## 音つきの動画: --write-movie <出力.avi> --fixed-fps 30 を付け、末尾の引数に movie

var _out := "/tmp/trigger"
var _failed := 0
var main: Node
var game: SlotGame
var cab: Cabinet3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	var who := args[1] if args.size() > 1 else "explorer"
	DirAccess.make_dir_recursive_absolute(_out)
	PlayerCharacter3D.selected = maxi(0, PackedStringArray(["explorer", "mage"]).find(who))
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.save_path = ""
	main.seed_value = 20261224
	add_child(main)
	game = main.game
	cab = main.stage.cabinet
	game.set_character(CharacterKit.load_id(who))
	_run.call_deferred(StringName(args[2]) if args.size() > 2 else &"")


func _run(series: StringName) -> void:
	await _frames(6)
	if series != &"":
		var looks := {}
		for s in FateEngine3D.SLOTS:
			looks[s] = {"series": series, "tint": Color.WHITE}
		cab.engine.apply_looks(looks, &"")
	var lever := cab.engine.fate_lever
	var seal := cab.engine.seal
	if OS.get_cmdline_user_args().has("movie"):
		await _movie(lever, seal)
		return
	_check(lever.visible and seal.visible, "戦闘の画面に、レバーとボタンがある")
	await _shot("0_empty")
	_mana(3)
	await _frames(12)
	await _shot("1_half")
	await _click(lever.hit_point())
	_check(not game.gauge.is_active() and lever._no < 1.0, "魔力が足りないレバーは、揺れるだけ")
	await _click(seal.hit_point())
	_check(game.stock.pending == null and seal._no < 1.0, "魔力が足りないボタンは、がたつくだけ")
	_mana(10)
	await _frames(30)
	_check(lever.ready_on and seal.ready_on and seal._open > 0.8, "魔力がたまると、玉が灯り、蓋が開く")
	await _shot("2_ready")
	await _click(seal.hit_point())
	_check(game.stock.pending != null and seal.reserved, "ボタンのクリックで必殺技を予約する")
	await _shots("3_arm", 5, 4)
	_check(main.presenter.power._heat > 0.0, "予約のあいだ、武器に力が宿る")
	await _click(seal.hit_point())
	await _frames(12)
	_check(game.stock.pending == null and not seal.reserved, "もう一度押すと取り消す")
	await _click(lever.hit_point())
	_check(game.gauge.is_active(), "レバーのクリックで運命解放が発動する")
	await _shots("4_pull", 6, 3)
	await _frames(24)
	_check(absf(lever._angle - FateLever3D.DOWN) < 3.0, "レバーは倒れたまま（%.0f 度）" % lever._angle)
	await _shot("5_down")
	for n in 3 if DisplayServer.get_name() == "headless" else 1:   # 描画が遅いので、静止画のときは 1 回転だけ
		if not await _spin():
			break
		await _frames(16)
		var goal := FateLever3D.DOWN * game.gauge.release_left / 3.0
		_check(absf(lever._angle - goal) < 4.0, "%d 回転め: 残り %d、レバー %.0f 度" % [n + 1, game.gauge.release_left, lever._angle])
		if n == 0:
			await _shot("6_left2")
	print("trigger_look: %d failed" % _failed)
	get_tree().quit(1 if _failed > 0 else 0)


## 必殺技の予約と、運命解放の発動を続けて見せる。
func _movie(lever: FateLever3D, seal: UltimateSeal3D) -> void:
	await _frames(10)
	_mana(10)
	await _frames(34)
	await _click(seal.hit_point())
	await _frames(52)
	_mana(10)
	await _frames(24)
	await _click(lever.hit_point())
	await _frames(75)
	get_tree().quit()


func _mana(n: int) -> void:
	game.gauge.mana = n
	main.gauge_hud.apply(game.gauge.snapshot())
	game.character_changed.emit(game.character_snapshot())


func _spin() -> bool:
	for i in 600:
		if game.can_play() and not main.presenter.active and cab.machine.can_lever(cab.now_usec()):
			break
		await get_tree().process_frame
	if not cab.pull_lever():
		_check(false, "回せない")
		return false
	for r in 3:
		while not cab.machine.can_stop(r, cab.now_usec()):
			await get_tree().process_frame
		cab.press_stop(r)
	while cab.machine.state != SlotMachine.State.IDLE:
		await get_tree().process_frame
	return true


func _click(world: Vector3) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = main.stage.camera.unproject_position(world)
	e.global_position = e.position
	for down: bool in [true, false]:
		e = e.duplicate()
		e.pressed = down
		get_viewport().push_input(e, true)
	await _frames(2)


func _check(ok: bool, what: String) -> void:
	print(("ok  " if ok else "FAIL ") + what)
	if not ok:
		_failed += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shots(shot_name: String, count: int, gap: int) -> void:
	for i in count:
		await _shot("%s_%02d" % [shot_name, i])
		await _frames(gap - 1)


func _shot(shot_name: String) -> void:
	if DisplayServer.get_name() == "headless":
		await get_tree().process_frame
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("%s/%s.jpg" % [_out, shot_name], 0.9)
	await get_tree().process_frame

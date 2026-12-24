extends Node
## 魔力ゲージと魔法陣のつなぎ目の自動確認: 刻印した絵柄に 3 つとも合わせた回で、
## 魔法陣が完成し、解放の瞬間に魔力が飛び、発動と次のレバーまで進めること。
## 実行: godot --headless --path . res://tests/release_check.tscn  （静止画も撮るときは要ディスプレイで -- <出力先>）
## 見た目と音の良し悪しの確認ではない。

var _fail := 0
var _out := ""
var _main: Node


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
		DirAccess.make_dir_recursive_absolute(_out)
	get_tree().create_timer(300.0, true, false, true).timeout.connect(func() -> void:
		print("release_check: TIMEOUT")
		get_tree().quit(1))
	_run.call_deferred()


func _check(cond: bool, what: String) -> void:
	print("%s %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		_fail += 1


func _shot(name: String) -> void:
	if _out == "":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_png("%s/%s.png" % [_out, name])


## 剣の中心から offset_mk ずれた時刻で 1 本止める（描画の速さに左右されない）。
func _stop(reel: int, offset_mk: int) -> void:
	var cab: Cabinet3D = _main.stage.cabinet
	var m := cab.machine.reels[reel]
	var strip := cab.config.strips[reel]
	var span := strip.length() * ReelModel.MK
	while not cab.machine.can_stop(reel, cab.now_usec()):
		await get_tree().process_frame
	var t := maxi(cab.now_usec(), m.cruise_time())
	var wait := span
	for i in strip.length():
		if strip.symbols[i] == &"sword":
			wait = mini(wait, posmod(i * ReelModel.MK - offset_mk - m.pos_mk_at(t), span))
	var at := t + wait * 1000000 / m.cruise_speed()
	while cab.now_usec() < at:
		await get_tree().process_frame
	if not cab.press_stop(reel, at):
		print("     停止を受け付けなかった: リール %d" % reel)


func _spin(offsets: Array[int]) -> void:
	if not _main.stage.cabinet.pull_lever():
		print("     レバーを受け付けなかった: %s" % _main.game.phase)
		return
	for r in 3:
		await _stop(r, offsets[r])
	var t0 := Time.get_ticks_msec()
	while not _main.game.can_play() and Time.get_ticks_msec() - t0 < 15000:
		await get_tree().process_frame


func _run() -> void:
	_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	_main.run_enabled = false
	_main.play_intro = false
	_main.seed_value = 20261222
	add_child(_main)
	for i in 4:
		await get_tree().process_frame
	var game: SlotGame = _main.game
	var fx: ReleaseFx = _main.release_fx
	var log: Array[String] = []
	var grades: Array[String] = []
	game.reel_graded.connect(func(_r: int, _s: int, g: String) -> void: grades.append(g))
	game.mana_gained.connect(func(_i: Dictionary) -> void: log.append("gained"))
	_main.sigil.advanced.connect(func(n: int) -> void: log.append("step%d" % n))
	# つなぎ込みのあとに呼ばれるので、この時点で飛んでいれば時計は止まっている
	_main.sigil.released.connect(func(_c: Vector3) -> void:
		log.append("released:%s" % ("flying" if fx._wait < 0.0 and not fx._pending.is_empty() else "no"))
		await _shot("sigil_release"))
	fx._flight.arrived.connect(func() -> void:
		log.append("arrived"))

	# 刻印なし: 剣に合わせても魔力は貯まらない
	await _spin([200, -150, 100])
	_check(game.gauge.mana == 0 and not log.has("gained"), "刻印なしでは魔力が貯まらない")
	_check(game.can_play(), "次のレバーを引ける")

	# 刻印あり: 中心の前後どちらでも成功。魔法陣の完成と魔力がそろう
	_main.marking.toggle(&"sword")
	log.clear()
	grades.clear()
	await _spin([200, -150, 100])
	var t0 := Time.get_ticks_msec()
	while not log.has("arrived") and Time.get_ticks_msec() - t0 < 20000:   # 描画の遅い環境では粒が届くまで 5 秒を超える
		await get_tree().process_frame
	print("     判定 %s ／ 合図 %s" % [grades, log])
	_check(game.gauge.mana == 1, "3 本とも刻印に合えば +1")
	_check(grades == (["PERFECT", "PERFECT", "PERFECT"] as Array[String]), "滑りや行き過ぎがあっても、画面の判定は 3 つとも PERFECT")
	_check(log.has("step3"), "魔法陣も完成する")
	_check(log.count("released:flying") == 1 and log.count("arrived") == 1, "解放の瞬間に 1 回だけ飛び、ゲージに届く")
	await get_tree().create_timer(1.0).timeout      # 数字は少し遅れて増える
	_check(is_equal_approx(_main.gauge_hud.shown_mana, 1.0), "ゲージの表示が増えた")

	# 途中で外すと、魔法陣も魔力も進まない
	log.clear()
	await _spin([200, 900, 100])
	_check(game.gauge.mana == 1 and game.gauge.streak == 0 and not log.has("step3"), "1 本外すと連続が切れ、魔力は残る")

	# 発動
	game.debug_enabled = true
	game.debug_fill_mana()
	_check(_main.release_fate(), "最大なら発動できる")
	var rest: int = game.gauge.rules.gauge_max - game.gauge.cost()
	_check(game.gauge.mana == rest and game.gauge.release_left > 0, "必要なぶんだけ魔力を使う")
	await _spin([200, -150, 100])
	_check(game.gauge.mana == rest, "解放中は貯まらない")
	print("release_check: %s" % ("すべて通過" if _fail == 0 else "%d 件失敗" % _fail))
	get_tree().quit(1 if _fail > 0 else 0)

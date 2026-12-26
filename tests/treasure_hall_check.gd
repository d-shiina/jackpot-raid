extends Node
## 幕の主を倒したあとの大宝物庫（D-092）の確認。幕の主に勝ったことにして、扉 → 箱を開ける → 受け取る → 次の幕、を画面の操作で通す。
## 実行: godot --headless --path . res://tests/treasure_hall_check.tscn
## 静止画も撮る: godot --path . --resolution 1920x1080 res://tests/treasure_hall_check.tscn -- <出力先> [幕]
## 動画: godot --path . --resolution 1280x720 --write-movie <出力>.avi --fixed-fps 24 res://tests/treasure_hall_check.tscn -- movie [幕]

var _out := ""
var _act := 1
var _fail := 0
var _main: Node
var _movie := false


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_movie = args.size() > 0 and args[0] == "movie"
	if args.size() > 0 and not _movie:
		_out = args[0]
		DirAccess.make_dir_recursive_absolute(_out)
	if args.size() > 1:
		_act = clampi(int(args[1]), 1, 2)   # 最後の幕の主のあとに宝物庫は無い
	_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	_main.seed_value = 20261224
	_main.play_intro = false
	_main.save_path = ""
	_main.show_title = false
	add_child(_main)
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
	img.save_jpg("%s/act%d_%s.jpg" % [_out, _act, name], 0.92)
	print("saved ", name)


func _wait(frames: int = 3) -> void:
	for i in frames:
		await get_tree().process_frame


func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await get_tree().process_frame


## 演出を t 秒の所まで進めて止める（描画の遅い環境でも同じ瞬間を撮る）。
func _at(hall: TreasureHall3D, t: float) -> void:
	hall._tween.pause()
	hall._tween.custom_step(t - hall._tween.get_total_elapsed_time())
	await _wait()


## 幕の主に勝った直後にする。
func _beat_boss() -> void:
	var run: RunState = _main.run
	var g: SlotGame = _main.game
	while run.screen == RunState.Screen.REWARD:
		run.skip_rewards()
	run.act = _act
	run._start_act()
	for n: Dictionary in run.map.nodes:
		if n.type == &"boss":
			run.current_id = n.id
	run.enemy = run._pick_enemy(&"boss")
	run.screen = RunState.Screen.BATTLE
	run.begin_battle(g)
	for u in g.battle.units:
		u.hp = 0
	g.battle.outcome = Battle.Outcome.WIN
	_main._in_battle = false
	run.finish_battle(g)


func _run() -> void:
	var ov: RunOverlay = _main.run_overlay
	var run: RunState = _main.run
	await _wait()
	_beat_boss()
	await _wait(1)
	var hall: TreasureHall3D = ov._hall
	if _movie:
		while hall.busy:
			await get_tree().process_frame
		await get_tree().create_timer(1.0).timeout
		ov.press_hotkey(0)
		while hall.busy:
			await get_tree().process_frame
		await get_tree().create_timer(1.4).timeout
		get_tree().quit()
		return
	_check(run.screen == RunState.Screen.REWARD and hall != null and hall.in_intro, "幕の主に勝つと、大宝物庫の扉が開く")
	_check(ov._strip == null, "扉の演出の間は、選ぶものを出さない")
	var before := run.rewards().size()
	if _out != "":
		for t: float in [0.2, 1.1, 2.3]:
			await _at(hall, t)
			await _shot("intro_%02d" % int(t * 10))
	await _key(KEY_SPACE)
	await _wait()
	_check(not hall.busy and ov.hotkey_count() == before, "スペースで飛ばすと、報酬の数だけ箱が並ぶ（%d）" % before)
	await _wait(12)
	await _shot("hall")
	_check(get_viewport().gui_get_focus_owner() is ChestSpot, "最初の箱に焦点がある")
	await _key(KEY_1)
	_check(hall.busy and ov._strip == null, "数字キーで箱が震え始める")
	if _out != "":
		for t: float in [0.45, 0.80, 1.20, 1.62, 1.95]:
			await _at(hall, t)
			await _shot("open_%03d" % int(t * 100))
	await _key(KEY_SPACE)
	await _wait()
	_check(hall.is_open(0) and ov._open_reward == 0 and ov.hotkey_count() == (run.rewards()[0].choices as Array).size(), "開くと中身の選択肢が出る")
	await _wait(20)
	await _shot("choices")
	await _key(KEY_ESCAPE)
	_check(run.screen == RunState.Screen.REWARD and ov._open_reward == -1 and not run.rewards()[0].taken, "Esc で箱の一覧へ戻り、受け取りは残る")
	await _key(KEY_1)
	await _wait()
	_check(not hall.busy and ov._open_reward == 0, "一度開けた箱は、すぐ中身が出る")
	var relics := run.relics().size()
	await _key(KEY_1)
	await _wait()
	_check(run.rewards()[0].taken and run.relics().size() == relics + 1 and ov._hall == hall and not hall.in_intro, "受け取ると箱の一覧へ戻り、扉の演出は繰り返さない")
	await get_tree().create_timer(0.8).timeout
	await _shot("taken")
	# 残りの箱を開け、全部受け取ると先へ進む
	ov.map_instant = true
	for i in range(1, before):
		_check(ov.press_hotkey(i), "%d 番の箱を開ける" % (i + 1))
		await _wait()
		if i == 1:
			await _wait(8)
			await _shot("choices_2")
		_check(ov._open_reward == i and ov.press_hotkey(0), "中身を受け取る")
		await _wait()
		if not run.pending_reel_edit().is_empty():
			_check(not hall.visible, "改造の画面の間は宝物庫を隠す")
			run.cancel_reel_edit()
			await _wait()
	_check(run.screen == RunState.Screen.MAP and ov._hall == null, "受け取り終えると先へ進み、宝物庫を片付ける")
	# 途中で置いて進める
	_act = 1
	_beat_boss()
	await _wait()
	_check(ov._hall != null and not ov._hall.in_intro and ov.press_enter() and run.screen == RunState.Screen.MAP and run.act == 2, "残りを置いて次の幕へ進める")
	# 最後の幕の主のあとは、宝物庫を挟まずに踏破の記録
	_act = run.rules.acts
	_beat_boss()
	await _wait()
	_check(run.screen == RunState.Screen.RUN_WON and ov._hall == null and ov._enter_button != null, "最後の幕の主に勝つと、そのまま踏破の記録が出る")
	await _wait(20)
	await _shot("won")
	print("treasure_hall_check: ", "ok" if _fail == 0 else "%d failed" % _fail)
	get_tree().quit(mini(_fail, 1))

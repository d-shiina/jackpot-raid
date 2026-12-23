extends Node
## 練習モードの確認: 敵が動かず回り続けるか、記録・速さの即時変更・1 本だけの練習・補正の提案が働くか、本番の保存に触れないか。
## 出力先のかわりに title と書くと、タイトルから入って戻るまでの画面の移り変わりを確かめる。
## 使い方: godot --headless --path . res://tests/aim_practice_check.tscn
##         画面つきで出力先を渡すと静止画も撮る: godot --path . --resolution 1920x1080 res://tests/aim_practice_check.tscn -- <出力先>

var _fail := 0
var _count := 0
var _out := ""
var _p: AimPractice


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else ""
	if _out == "title":
		_run_title.call_deferred()
		return
	if _out != "":
		DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _check(cond: bool, what: String) -> void:
	_count += 1
	print("ok: " if cond else "NG: ", what)
	if not cond:
		_fail += 1


func _run() -> void:
	_p = (load("res://scenes/aim_practice.tscn") as PackedScene).instantiate()
	_p.record_path = ""
	add_child(_p)
	FxSettings.input_offset_ms = 0
	FxSettings.aim_relaxed = false
	FxSettings.reel_speed_mode = SlotConfig.SPEED_DEFAULT
	_p.auto_spin = false
	_p.view.rebuild_options()
	var m := _p.stage.cabinet.machine
	var had_save := FileAccess.file_exists("user://run_save.dat")
	await _frames(5)
	_check(_p.game.aim_target == &"sword", "はじめから剣に刻印がある")
	# 本番の回転権（3 回）より多く回しても、敵の番が来ない
	var enemy := [0]
	_p.game.enemy_turn_resolved.connect(func(_e: Array) -> void: enemy[0] += 1)
	var hp := _p.game.battle.player_hp
	for i in 5:
		_check(await _spin([0, 1, 2], [-8.0, 40.0, 76.0]), "%d 回転目" % (i + 1))
	_check(enemy[0] == 0 and _p.game.battle.player_hp == hp, "敵は動かず、HP も減らない")
	_check(_p.stats().count() == 15, "15 回の停止を数えた（%d）" % _p.stats().count())
	_check(AimStats.grades(_p.stats().records) == PackedInt32Array([5, 5, 5, 0]), "評価は PERFECT・GREAT・GOOD が 5 回ずつ（%s）" % AimStats.grades(_p.stats().records))
	await _spin([0, 1, 2], [40.0, 40.0, 40.0])
	await _spin([0, 1, 2], [40.0, 40.0, 40.0])
	_check(_p.stats().suggested_offset_ms(0) == 40, "遅いほうへずれていたら、補正 +40ms を勧める（%d）" % _p.stats().suggested_offset_ms(0))
	await _shot("practice")
	_p.apply_suggestion()
	_check(FxSettings.input_offset_ms == 40 and _p.game.aim_offset_usec == 40000 and _p.stats().count() == 0, "補正を変えると、記録は別に数え始める")
	FxSettings.input_offset_ms = 0
	_check(_p.stats().count() == 21, "元の設定に戻すと、前の記録が続く")
	# 速さの即時変更: 位置が飛ばない
	_p.stage.cabinet.pull_lever()
	await _until(func() -> bool: return m.state == SlotMachine.State.READY)
	var t := _p.stage.cabinet.seen_usec()
	var before := m.reels[0].pos_mk_at(t)
	_p.set_speed_mode(3)
	_check(m.reels[0].pos_mk_at(t) == before and m.reels[0].cruise_speed() == 28000, "回転中に 28 コマ/秒へ変えても位置は飛ばない（%d → %d、%d）" % [before, m.reels[0].pos_mk_at(t), m.reels[0].cruise_speed()])
	_p.set_speed_mode(0)
	_check(m.reels[0].cruise_speed() == 14000, "続けて 14 コマ/秒へ（%d）" % m.reels[0].cruise_speed())
	for r in 3:
		_p.stage.cabinet.press_stop(r)
	await _until(func() -> bool: return m.state == SlotMachine.State.IDLE)
	await _frames(3)
	# 1 本だけ
	_p.clear_stats()
	_p.set_single(1)
	_check(await _spin([1], [5.0]), "中リールだけの練習")
	_check(_p.stats().count() == 1, "ほかの 2 本は自動で止まり、記録に入らない（%d）" % _p.stats().count())
	await _shot("practice_single")
	_p.set_single(-1)
	# 刻印を外す・別の絵柄にする
	_p.marking.clear()
	_check(_p.game.aim_target == &"", "刻印を外せる")
	await _spin([0, 1, 2], [0.0, 0.0, 0.0])
	_check(not _p.stats().records[-1].known, "刻印なしの停止は、ずれの平均に入れない")
	_p.marking.toggle(&"seven")
	_check(_p.game.aim_target == &"seven", "別の絵柄に付けられる")
	# 自動で次の回転
	_p.auto_spin = true
	await _until(func() -> bool: return m.state != SlotMachine.State.IDLE)
	_check(m.state != SlotMachine.State.IDLE, "自動で次の回転が始まる")
	_check(FileAccess.file_exists("user://run_save.dat") == had_save, "ランのセーブに触れない")
	print("%d checks, %d failed" % [_count, _fail])
	get_tree().quit(1 if _fail > 0 else 0)


## タイトル → 練習 → タイトル。
func _run_title() -> void:
	var tree := get_tree()
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.save_path = ""
	tree.root.add_child(main)
	tree.current_scene = main   # この確認の場面は残したまま、画面の移り変わりを本番と同じにする
	await _frames(5)
	var t: TitleScreen = main.run_overlay.title_screen
	var item := t.items.filter(func(i: TitleMenuItem) -> bool: return i.text == "目押しの練習")
	_check(t.visible and item.size() == 1, "タイトルに「目押しの練習」がある")
	t.select(t.items.find(item[0]))
	t.activate()
	await _until(func() -> bool: return tree.current_scene is AimPractice)
	await _frames(3)
	_check(tree.current_scene is AimPractice, "練習の画面へ移る")
	_check(not get_window().disable_3d, "練習の筐体（奥の 3D）が描かれる")
	var p := tree.current_scene as AimPractice
	p.record_path = ""
	p.leave()
	await _until(func() -> bool: return tree.current_scene != null and not tree.current_scene is AimPractice)
	await _frames(5)
	_check(tree.current_scene.run_overlay.title_screen.visible, "戻るとタイトル")
	tree.current_scene.pause_menu.show_practice = false
	tree.current_scene.open_menu()
	_check(tree.current_scene.pause_menu.show_practice, "戦闘の外で開いた設定にも「目押しの練習」が出る")
	tree.current_scene._in_battle = true
	tree.current_scene.open_menu()
	_check(not tree.current_scene.pause_menu.show_practice, "戦闘中の設定には出ない")
	print("%d checks, %d failed" % [_count, _fail])
	tree.quit(1 if _fail > 0 else 0)


## 刻印した絵柄（なければ剣）から err ミリ秒（+ = 遅い）ずらして止める。時刻を渡すので描画の速さによらない。
func _spin(reels: Array, err: Array) -> bool:
	var cab := _p.stage.cabinet
	var m := cab.machine
	await _until(func() -> bool: return m.state == SlotMachine.State.IDLE and _p.game.can_play())
	if not cab.pull_lever():
		return false
	await _until(func() -> bool: return m.state == SlotMachine.State.READY)
	await _frames(2)
	var symbol := _p.game.aim_target if _p.game.aim_target != &"" else &"sword"
	var at := cab.seen_usec()
	for k in reels.size():
		var r: int = reels[k]
		var strip: ReelStrip = m.config.strips[r]
		var span := strip.length() * ReelModel.MK
		var from := at + 150000
		var best := span
		for i in strip.length():
			if strip.symbols[i] == symbol:
				best = mini(best, posmod(i * ReelModel.MK - m.reels[r].pos_mk_at(from), span))
		at = from + best * 1000000 / m.reels[r].cruise_speed() + roundi(float(err[k]) * 1000.0)
		if not cab.press_stop(r, at):
			return false
	# 時刻を先へ渡したぶん、筐体の時計が追いつくのを待つ
	await _until(func() -> bool: return m.state == SlotMachine.State.IDLE and cab.seen_usec() > at)
	await _frames(3)
	return true


func _until(cond: Callable) -> void:
	var limit := Time.get_ticks_msec() + 15000
	while not cond.call() and Time.get_ticks_msec() < limit:
		await get_tree().process_frame


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	if _out == "":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("%s/%s.jpg" % [_out, shot_name], 0.93)

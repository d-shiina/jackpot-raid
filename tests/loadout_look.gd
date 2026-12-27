extends Node
## 出発の準備（編成と制作）・幕を越えた覚醒・強敵と幕の主の報酬の、操作の確認と静止画（D-132・D-133）。
## 確認だけ: godot --headless --path . res://tests/loadout_look.tscn
## 静止画: godot --path . --fixed-fps 10 --resolution 1920x1080 res://tests/loadout_look.tscn -- <出力先> [prep,pick,awaken]

var _out := ""
var _only := PackedStringArray()
var _fail := 0
var main: Node
var ov: RunOverlay


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
		DirAccess.make_dir_recursive_absolute(_out)
		RenderingServer.render_loop_enabled = false   # 撮る所だけ描く（GPU の無い環境で速くする。--fixed-fps が要る）
	if args.size() > 1:
		_only = args[1].split(",")
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.seed_value = 20261227
	main.play_intro = false
	main.save_path = ""
	add_child(main)
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	_fail += int(not ok)


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _shot(shot: String, frames: int = 4) -> void:
	await _wait(frames)
	if _out == "":
		return
	RenderingServer.render_loop_enabled = true
	await _wait(4)
	await RenderingServer.frame_post_draw
	RenderingServer.render_loop_enabled = false
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("%s/%s.jpg" % [_out, shot], 0.9)


func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		Input.parse_input_event(e)
	Input.flush_buffered_events()
	await _wait(2)


func _want(part: String) -> bool:
	return _only.is_empty() or _only.has(part)


func _run() -> void:
	ov = main.run_overlay
	await _wait(3)
	ov._start_new()
	ov.character_screen.confirm()
	await _wait(3)
	_check(not ov._prep and main.run.screen == RunState.Screen.MAP, "はじめて遊ぶ人は、準備の画面を挟まずマップへ")
	var col: Collection = main.run.collection
	for id in [&"thunder_eye_cabinet", &"thunder_lever", &"thunder_button", &"blood_lever", &"fang_button", &"golden_lever"]:
		col.owned[id] = 1
	for id in [&"maw_lever", &"maw_button"]:
		col.blueprints.append(id)
	for m: StringName in ov._catalog_or_load().get_item(&"maw_button").recipe:
		col.add_material(m, 9)
	col.add_material(&"thunder_core", 2)
	if _want("prep"):
		await _prep(col)
	if _want("lobby"):
		await _lobby(col)
	if _want("pick"):
		await _pick()
	if _want("awaken"):
		await _awaken(col)
	print("%d 件の失敗" % _fail)
	get_tree().quit(_fail)


func _prep(col: Collection) -> void:
	ov._start_new()
	ov.character_screen.confirm()
	await _wait(3)
	var sc := ov.loadout_screen
	_check(ov._prep and sc.visible, "選べる装備があれば、出発の準備")
	await _shot("prep_first", 8)
	# キーだけで雷神 5 部位にそろえる
	for i in 5:
		var tries := 0
		while tries < 12 and ov._catalog.get_item(sc.shown_id(sc.slot)).set_id != &"thunder_legacy":
			await _key(KEY_RIGHT)
			tries += 1
		await _key(KEY_DOWN)
	_check(sc.preview().set_counts() == {&"thunder_legacy": 5}, "↑↓←→ だけで 5 部位をそろえられる（%s）" % str(sc.preview().set_counts()))
	await _shot("prep_thunder")
	await _key(KEY_2)
	_check(sc.preview().set_counts().is_empty(), "編成 2 は別")
	while sc.slot != &"button_left":
		await _key(KEY_DOWN)
	var tries := 0
	while tries < 12 and sc.shown_id(&"button_left") != &"maw_button":
		await _key(KEY_RIGHT)
		tries += 1
	await _shot("prep_craft")
	_check(int(col.owned.get(&"maw_button", 0)) == 0, "未制作の装備は見るだけ")
	await _key(KEY_C)
	_check(int(col.owned.get(&"maw_button", 0)) == 1 and col.worn(&"explorer", ov._catalog, sc.rules)[&"button_left"] == &"maw_button", "C で作って、そのまま付く")
	await _key(KEY_ESCAPE)
	_check(ov.character_screen.visible and not sc.visible, "Esc で主人公の選択へ戻る")
	ov.character_screen.confirm()
	await _wait(2)
	await _key(KEY_1)
	await _key(KEY_ENTER)
	await _wait(3)
	_check(main.run.screen == RunState.Screen.MAP and main.run.loadout.set_counts() == {&"thunder_legacy": 5}, "Enter の 1 回で、編成 1 を付けて出発")
	await _shot("map")
	ov._viewing_equipment = true
	ov.refresh()
	await _shot("view")
	await _key(KEY_ESCAPE)
	_check(ov._map.visible and not sc.visible, "ランの中では見るだけ。Esc でマップへ")


func _win(tier: StringName) -> void:
	var run: RunState = main.run
	var e: EnemyData = run._enemies.filter(func(x: EnemyData) -> bool: return x.tier == tier)[0]
	run.enemy = e
	run.enemies = [e]
	if tier == &"boss":
		run.current_id = run.map.nodes.back().id
	run.begin_battle(main.game)
	main.game.battle.strike(main.game.battle.enemy_hp + 9999, &"test")
	run.screen = RunState.Screen.BATTLE
	main._in_battle = false
	run.finish_battle(main.game)
	await _wait(2)


func _lobby(col: Collection) -> void:
	ov.online_requested.emit()
	await _wait(2)
	var lobby: LobbyScreen = main.online.lobby
	main.online.session.host("主", "explorer", false, 24871, false)
	for i in 30:
		if main.online.session.state == NetSession.State.LOBBY:
			break
		await _wait(1)
	lobby._refresh()
	await _shot("lobby", 6)
	lobby._open_gear()
	await _wait(2)
	_check(lobby.gear.visible, "部屋の中で装備の編成を開ける")
	await _shot("lobby_gear", 6)
	var before := col.preset_in_use(&"explorer")
	await _key(KEY_2 if before != 1 else KEY_1)
	_check(col.preset_in_use(&"explorer") != before, "番号で編成が替わる")
	await _key(KEY_ESCAPE)
	_check(lobby.visible and not lobby.gear.visible and main.online.session.state == NetSession.State.LOBBY, "Esc は装備だけを閉じ、部屋に残る")
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE)
	await _wait(3)


func _pick() -> void:
	await _win(&"elite")
	_check(ov.hotkey_count() == 3, "強敵: 一覧を挟まず 3 つから 1 つ")
	await _shot("elite_pick", 8)
	await _key(KEY_1)
	await _wait(2)
	_check(main.run.screen == RunState.Screen.MAP, "レリックは 1 回で受け取ってマップへ")


func _awaken(col: Collection) -> void:
	for s: StringName in [&"cabinet", &"lever", &"button_left", &"button_center", &"button_right"]:
		for id in [&"thunder_eye_cabinet", &"thunder_lever", &"thunder_button"]:
			col.wear(&"explorer", s, id, ov._catalog_or_load(), main.run.equipment_rules)
	main._new_run()
	await _wait(2)
	for stage in ([1, 2] if not _only.has("first") else [1]):
		await _win(&"boss")
		if stage == 1:
			await _shot("hall", 12)
		var limit := Time.get_ticks_msec() + 60000
		while (ov._open_reward < 0 or ov._hall.busy) and Time.get_ticks_msec() < limit:
			await _wait(1)
		_check(ov.hotkey_count() >= 3, "幕の主: 箱が自動で開き、そのまま選べる（%d）" % ov.hotkey_count())
		await _shot("boss_pick_%d" % stage, 6)
		await _key(KEY_1)
		_check(ov.awaken_show != null, "選ぶと、装備の段が開く演出")
		if _out != "":
			await _shot("awaken_%d_a" % stage, 5)
			await _shot("awaken_%d_b" % stage, 3)
		_check(not ov._map.visible, "演出の間はマップを出さない")
		if ov.awaken_show != null:
			await _key(KEY_ENTER)
		await _wait(2)
		_check(ov.awaken_show == null and ov._map.visible and main.run.act == stage + 1, "何か押すと、すぐマップ")
		await _shot("map_%d" % (stage + 1), 6)
	_check(main.run.loadout.awakening().type != &"none", "3 幕で覚醒している")

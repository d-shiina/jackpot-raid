extends Node
## 必殺技の操作の確認: 予約 → 取り消し → 予約 → 戦闘の最後に発動 → 数字が計算と合うか。静止画も撮る。
## 使い方: godot --path . --fixed-fps 20 --resolution 1920x1080 res://tests/ultimate_check.tscn -- <出力先> <explorer|mage> [headless なら画像なし]

var _out := "/tmp/ultcheck"
var _hero: StringName = &"mage"
var _failed := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	if args.size() > 1:
		_hero = StringName(args[1])
	DirAccess.make_dir_recursive_absolute(_out)
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.seed_value = 20261223
	main.play_intro = false
	main.save_path = ""
	main.show_title = false
	add_child(main)
	_run.call_deferred(main)


func _check(ok: bool, text: String) -> void:
	print(("ok  " if ok else "FAIL ") + text)
	if not ok:
		_failed += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
	await _frames(3)


func _shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("%s/%s_%s.jpg" % [_out, _hero, name], 0.92)


func _run(main: Node) -> void:
	await _frames(4)
	main.run_overlay.character_id = _hero
	main._new_run()
	await _frames(2)
	var game: SlotGame = main.game
	main.run.skip_rewards()
	main.run.choose_node(main.run.next_nodes()[0].id)
	await _frames(20)
	var hud: UltimateHud = main.ultimate_hud
	_check(game.hero.kit.id == _hero and hud.visible, "戦闘に必殺技の札が出る（%s）" % game.hero.kit.ultimate.display_name)
	await _shot("empty")
	await _key(KEY_V)
	_check(game.stock.pending == null, "魔力が足りないと何も起きない")
	game.gauge.mana = 7
	game.mana_changed.emit(game.gauge.snapshot())
	main.gauge_hud.absorb()
	game.character_changed.emit(game.character_snapshot())
	await _frames(12)
	await _shot("ready")
	var cost: int = game.character_snapshot().cost
	await _key(KEY_V)
	_check(game.stock.pending != null and game.gauge.mana == 7 - cost, "V で予約し、魔力 %d を払う" % cost)
	await _frames(12)
	await _shot("reserved")
	await _key(KEY_V)
	_check(game.stock.pending == null and game.gauge.mana == 7, "もう 1 度 V で取り消し、魔力が戻る")
	game.ability_triggered.emit({"chain": 0, "percent": 0, "mana": 2, "roles": [], "became_ready": false})
	await _frames(40)
	_check(not main.gauge_hud._hold and int(round(main.gauge_hud.shown_mana)) == 7, "魔力の表示が実際の値に追いつく")
	await _key(KEY_V)
	for u in game.battle.units:
		u.hp = 400
		u.max_hp = 400
	main.hud.sync(game.battle)
	main.presenter.sync()
	var before := game.battle.units[0].hp
	game.pass_turn()
	var n := 0
	while not main.presenter.active and n < 100:
		await get_tree().process_frame
		n += 1
	var seen := false
	n = 0
	while main.presenter.active and n < 900:
		seen = seen or main.presenter.hud != null and main.presenter._hp[0] < before
		await get_tree().process_frame
		n += 1
	_check(seen and game.battle.units[0].hp < before, "戦闘の最後に放たれ、敵の HP が減る（%d → %d、%d コマ）" % [before, game.battle.units[0].hp, n])
	_check(main.presenter._hp[0] == game.battle.units[0].hp, "画面の HP が計算と一致する")
	_check(game.battle_log.ultimates == 1, "使った回数が 1 と記録される")
	await _frames(20)
	_check(game.character_snapshot().cost == cost + 3 and not hud.snap.reserved, "次の必殺技は魔力 %d になる" % (cost + 3))
	await _shot("after")
	print("ultimate_check: %d failed" % _failed)
	get_tree().quit(1 if _failed > 0 else 0)

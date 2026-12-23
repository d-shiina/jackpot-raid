extends Node
## 敵の別の姿の自動確認（ミミックの正体・モルの第 2 形態・オルディアの最終形態、番人の盾、執行者の針、やり直し）。
## 使い方: godot --headless --path . res://tests/enemy_forms_check.tscn
##   静止画も撮る: godot --path . --fixed-fps 12 --resolution 960x540 res://tests/enemy_forms_check.tscn -- <出力先>

var main: Node
var out := ""
var _shot := 0
var _fails := 0
var _count := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
		DirAccess.make_dir_recursive_absolute(out)
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.seed_value = 5
	add_child(main)
	await frames(3)

	var mimic := await _start("mimic")
	_check(_form() == &"mimic_box", "ミミックは筐体のふりで始まる")
	await _turn(&"sword")
	_check(_form() == &"mimic", "ミミックは最初のターンで正体を現す")
	await _turn(&"seven")
	_check(_form() == &"mimic", "ミミックは筐体の姿に戻らない")
	main.presenter.reset()
	_check(_form() == (&"mimic_box" if mimic.hp == mimic.max_hp and main.game.battle.turn <= 1 else &"mimic"), "途中で並べ直しても正体のまま")

	var mol := await _start("mol")
	_check(_form() == &"mol", "モルは第 1 形態で始まる")
	mol.hp = mol.max_hp * 52 / 100
	await _turn(&"sword")
	_check(mol.phase > 0, "モルの段階が進む（HP %d / %d）" % [mol.hp, mol.max_hp])
	_check(_form() == &"mol_second", "モルが第 2 形態のモデルになる")
	await _start("mol")
	_check(_form() == &"mol", "次の戦闘では第 1 形態に戻る")

	var ordia := await _start("ordia")
	_check(_form() == &"ordia", "オルディアは第 1 の姿で始まる")
	ordia.hp = ordia.max_hp * 40 / 100 + 10
	await _turn(&"sword")
	_check(_form() == &"ordia_final", "オルディアが最終形態になる（HP %d / %d）" % [ordia.hp, ordia.max_hp])
	ordia.hp = ordia.max_hp / 2
	main.presenter.sync()
	_check(_form() == &"ordia_final", "オルディアは回復しても最終形態のまま")

	await _start("gear_rat")
	_check(_form() == &"gear_rat", "次の敵のモデルに替わる")
	print("enemy_forms_check: %d checks, %d failed" % [_count, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _form() -> StringName:
	return main.stage.field.enemies[0].form()


func _start(id: String) -> EnemyUnit:
	var pack: RefCounted = preload("res://tests/enemies_look.gd").Pack.new()
	pack.list.append(load("res://data/enemies/%s.tres" % id))
	main.game.start_battle(pack.list[0], pack)
	main.presenter.reset()
	main.hud.sync(main.game.battle)
	await frames(2)
	return main.game.battle.units[0]


func _turn(role: StringName) -> void:
	var game: SlotGame = main.game
	game.battle.player_hp = game.battle.player_max_hp
	for i in 3:
		var a := SpinAction.new()
		a.grades = [2, 2, 2]
		a.line_multipliers = PackedInt32Array([1])
		a.bolt_count = 1
		a.wins.assign([{"symbol": role, "line": 1, "multiplier": 1}])
		game.stock.add(a)
	game.pass_turn()
	var left := 60.0
	var n := 0
	while left > 0.0 and (main.presenter.active or not game.phase in [SlotGame.Phase.PLAYER_READY, SlotGame.Phase.VICTORY, SlotGame.Phase.DEFEAT]):
		if out.is_empty():
			main.presenter.skip()
		elif n % 6 == 0:
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			if RenderInfo.linear_canvas(get_viewport()):
				img.convert(Image.FORMAT_RGBAH)
				img.linear_to_srgb()
			img.convert(Image.FORMAT_RGB8)
			img.save_jpg("%s/%s_%03d.jpg" % [out, game.battle.enemy.id, _shot], 0.9)
			_shot += 1
		n += 1
		await get_tree().process_frame
		left -= get_process_delta_time()
	_check(left > 0.0, "ターンが終わる")
	await frames(2)


func _check(ok: bool, what: String) -> void:
	_count += 1
	if not ok:
		_fails += 1
		push_error("NG " + what)
		print("NG " + what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

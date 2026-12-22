extends Node
## 敵の表示の確認: 並び（1〜3 体）・頭上の表示・狙う相手・予告と説明・ブレイク・1 体ずつの行動と撃破。
## 使い方: godot --path . --fixed-fps 20 --resolution 1920x1080 res://tests/enemies_look.tscn -- <出力先> <敵のid,…> [役,役,役] [何コマおき] [slot]
## slot を付けると筐体の画面だけ撮る。

var main: Node
var out := "/tmp/enemies"


## SlotGame.start_battle に渡す、敵の並びだけのラン。
class Pack extends RefCounted:
	var hp := 0
	var list: Array[EnemyData] = []

	func enemy_start_index(_e: EnemyData) -> int:
		return 0

	func other_enemies(_e: EnemyData) -> Array[EnemyData]:
		var o: Array[EnemyData] = []
		o.assign(list.slice(1))
		return o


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
	var pack := Pack.new()
	for id in (args[1] if args.size() > 1 else "gear_rat,gear_rat,lamp_wisp").split(","):
		pack.list.append(load("res://data/enemies/%s.tres" % id))
	var game: SlotGame = main.game
	game.start_battle(pack.list[0], pack)
	main.presenter.reset()
	main.hud.sync(game.battle)
	main._update_turn_ui()
	await frames(6)
	await shot("a_slot")
	if game.battle.units.size() > 1:
		main._cycle_target(1)
		await frames(4)
		await shot("b_target")
		_check(game.battle.target == 1 and main.stage.field.focus == 1, "狙う敵を替えると、構図の中心も替わる")
		# 頭上の表示をマウスで押す
		var plate: EnemyPlate = main.hud._plates[0]
		for down in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = down
			click.position = get_viewport().get_screen_transform() * plate.get_global_rect().get_center()
			click.global_position = click.position
			get_viewport().push_input(click)
			await frames(2)
		_check(game.battle.target == 0, "頭上の表示を押すと、その敵を狙う")
		main._cycle_target(1)
	main.hud.toggle_info()
	await frames(4)
	await shot("c_info")
	main.hud.toggle_info()
	if args.has("slot"):
		get_tree().quit()
		return
	var roles := (args[2] if args.size() > 2 else "sword,bolt,skull").split(",")
	for r in roles:
		var s := SpinAction.new()
		s.grade_percent = 120
		s.line_bonus = 1
		s.grades = [0, 0, 1]
		s.line_multipliers = PackedInt32Array([1])
		s.bolt_count = 1
		s.wins.assign([{"symbol": StringName(r), "line": 1, "multiplier": 1}])
		game.stock.add(s)
	game.pass_turn()
	var n := 0
	var every := maxi(1, int(args[3])) if args.size() > 3 else 4
	while game.phase != SlotGame.Phase.PLAYER_READY and n < 200 and game.battle.outcome == Battle.Outcome.ONGOING or main.presenter.active and n < 200:
		if main.presenter.director.in_field():
			await shot("t%03d" % n)
			n += 1
		await frames(every)
	await frames(4)
	await shot("z_end")
	for u in game.battle.units:
		_check(main.presenter._hp[u.index] == u.hp, "%s の HP の表示が計算と一致（%d）" % [u.data.display_name, u.hp])
		_check(main.stage.field.enemies[u.index].visible == u.alive() or not u.alive(), "生きている敵が見えている")
	get_tree().quit()


func _check(ok: bool, what: String) -> void:
	print("%s %s" % ["ok  " if ok else "FAIL", what])


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg(out.path_join(name + ".jpg"), 0.92)

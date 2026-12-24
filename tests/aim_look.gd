extends Node
## 目押しの見え方の静止画: 回転中（刻印あり・なし）、停止直後の判定の札、設定メニュー。
## 使い方: godot --path . --resolution 1920x1080 res://tests/aim_look.tscn -- <出力先> [spin,grade,menu] [絵柄 ID]
## 筐体の時計を止め、決めた位置を渡して撮る（描画の速さによらず同じ絵になる）。

var _out := "/tmp/aim"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	var want := (args[1] if args.size() > 1 else "spin,grade,menu").split(",")
	var symbol := StringName(args[2] if args.size() > 2 else "sword")
	DirAccess.make_dir_recursive_absolute(_out)
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.seed_value = 20261221
	main.play_intro = false
	add_child(main)
	_run.call_deferred(main, want, symbol)


func _run(main: Node, want: PackedStringArray, symbol: StringName) -> void:
	var cab: Cabinet3D = main.stage.cabinet
	await _frames(6)
	cab.set_process(false)
	if want.has("spin"):
		for s: StringName in [symbol, &""]:
			main.marking.clear()
			if s != &"":
				main.marking.toggle(s)
			for pos: float in [0.3, 1.75]:
				await _hold(cab, pos, cab.machine.koma_per_sec())
				await _shot("spin_%s_%d" % [s if s != &"" else &"off", int(pos)])
		main.marking.toggle(symbol)
		await _hold(cab, 0.0, 0.0)
		await _shot("stop_%s" % symbol)
	if want.has("grade"):
		main.marking.clear()
		main.marking.toggle(symbol)
		var ms := [8, -42, 76]
		for i in 3:
			main._on_reel_aimed({"reel": i, "grade": i, "grade_name": RULES.aim_grade_name(i), "aim_symbol": symbol,
				"error_mk": -ms[i] * 18, "cruise_speed": 18000, "passed_koma": [1, 0, 2][i]})
		await _frames(1)
		await _shot("grade")
	if want.has("menu"):
		main.pause_menu.open()
		await _frames(2)
		await _shot("menu")
	get_tree().quit()


const RULES := preload("res://data/game_rules.tres")


func _hold(cab: Cabinet3D, pos: float, speed: float) -> void:
	for i in 5:
		for r in 3:
			cab.reel_views[r].display(pos + r * 0.45, speed)
		await get_tree().process_frame


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("%s/%s.jpg" % [_out, shot_name], 0.93)
	print("shot ", shot_name)

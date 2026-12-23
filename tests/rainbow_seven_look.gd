extends Node
## 虹 7 だけの見た目の静止画: 停止中（流れる虹の 2 つの時刻）・回転中・刻印あり・停止の粒・テンパイ・揃ったコマ。
## 使い方: godot --path . --fixed-fps 6 --resolution 1920x1080 res://tests/rainbow_seven_look.tscn -- <出力先> [still,spin,mark,grain,reach,win]
## 筐体の時計を止め、決めた位置を渡して撮る。配列は確認用に書き換えるだけで、抽選は通さない。

const RAINBOW := &"rainbow_seven"

var _out := "/tmp/rainbow_seven"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	var want := (args[1] if args.size() > 1 else "still,spin,mark,grain,reach,win").split(",")
	DirAccess.make_dir_recursive_absolute(_out)
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.seed_value = 20261221
	main.play_intro = false
	add_child(main)
	_run.call_deferred(main, want)


func _run(main: Node, want: PackedStringArray) -> void:
	var cab: Cabinet3D = main.stage.cabinet
	await _frames(3)
	# 中段に 虹7・虹7・赤7、ほかの段はいつもの絵柄。左の下段には赤 7 を置いて見比べる
	for r in 3:
		cab.reel_views[r].strip.symbols[cab.strip_index_at(r, 0)] = RAINBOW if r < 2 else &"seven"
		cab.reel_views[r].clear_highlights()
	cab.reel_views[0].strip.symbols[cab.strip_index_at(0, 1)] = &"seven"
	cab.reel_views[2].strip.symbols[cab.strip_index_at(2, -1)] = RAINBOW
	if want.has("still"):
		await _shot("still_0")
		await _frames(9)
		await _shot("still_1")
	if want.has("spin"):
		cab.set_process(false)
		for i in 5:
			for r in 3:
				cab.reel_views[r].display(cab.machine.reels[r].stopped_index() + 0.25 * r, cab.machine.koma_per_sec())
			await get_tree().process_frame
		await _shot("spin")
		cab.set_process(true)
		await _frames(3)
	if want.has("mark"):
		main.marking.toggle(RAINBOW)
		await _frames(4)
		await _shot("mark")
		main.marking.clear()
		await _frames(4)
	if want.has("grain"):
		cab.machine.reel_stopped.emit(0, 0)
		for i in 3:
			await _frames(2)
			await _shot("grain_%d" % i)
	if want.has("reach"):
		main.win_fx.set_reach(true, true)
		await _frames(5)
		await _shot("reach")
		main.win_fx.set_reach(false)
		await _frames(3)
	if want.has("win"):
		cab.reel_views[2].strip.symbols[cab.strip_index_at(2, 0)] = RAINBOW
		main.stage.director.play_win([{"line": 1, "symbol": RAINBOW}])
		await _frames(7)
		await _shot("win")
	get_tree().quit()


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

extends Node
## 役が揃ったときのモニターの演出の確認。結果を作って見せる（抽選は通さない）。演出の途中を撮り、次の回転で消えることも確かめる。
## 使い方: godot --path . --fixed-fps 30 --resolution 960x540 res://tests/monitor_role_look.tscn -- <出力先> [役/役/…]（同時に揃った役は , で並べる。末尾の ! は大きい当たり）

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/monitor"
	DirAccess.make_dir_recursive_absolute(out)
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.seed_value = 5
	add_child(main)
	await _frames(12)
	var cab: Cabinet3D = main.stage.cabinet
	for name: String in (args[1] if args.size() > 1 else "sword/shield/heart/bolt/skull/gem/wild/sword,shield,bolt!").split("/"):
		var wins: Array = []
		for role in name.trim_suffix("!").split(","):
			var line := [1, 0, 2][wins.size()] as int
			for r in 3:
				cab.reel_views[r].strip.symbols[cab.strip_index_at(r, cab.config.paylines[line].rows[r])] = StringName(role)
			wins.append({"line": line, "symbol": StringName(role)})
		main.stage.director.play_win(wins)
		main.monitor_fx.play(wins, name.ends_with("!"))
		if name.ends_with("!"):
			main.win_fx._show_banner("3 LINES!", Color(1.0, 0.9, 0.6), 92, 1.1)
		var f := 0
		for at: int in [8, 20]:
			await _frames(at - f)
			f = at
			await _shot("%s/%s_%02d.jpg" % [out, name.replace(",", "_").trim_suffix("!"), at])
		await _frames(18)
	var again: Array = [{"line": 1, "symbol": &"bolt"}]
	main.monitor_fx.play(again)
	await _frames(8)
	main.monitor_fx.finish()
	var left := 0
	while main.monitor_fx.playing and left < 60:
		await get_tree().process_frame
		left += 1
	print("monitor_role_look: 次の回転から %d コマで消えた" % left)
	get_tree().quit(0 if left <= 6 else 1)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg(path, 0.9)

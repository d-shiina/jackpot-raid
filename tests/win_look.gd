extends Node
## 役が揃ったときのライン演出の確認。決まった結果を Cabinet3D.play_win に渡して見せる（抽選は通さない）。
## 静止画: godot --path . --resolution 1920x1080 --fixed-fps 60 res://tests/win_look.tscn -- <出力先>
## 動画: --write-movie <出力.avi> を足し、出力先を movie にする。

const CASES := [
	["sword", [[1, &"sword"]]],
	["seven", [[1, &"seven"]]],
	["multi", [[0, &"shield"], [3, &"bolt"], [4, &"gem"]]],
	["marked", [[1, &"seven"]]],   # マーキング中の絵柄が揃ったとき
]
## 静止画を撮る時刻（秒）。走っている途中・点火・全点灯・落ち着いたあと。
const TIMES := [0.12, 0.22, 0.34, 0.9]

var _out := "/tmp/win"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.seed_value = 20261221
	main.play_intro = false
	add_child(main)
	_run.call_deferred(main)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _run(main: Node) -> void:
	var movie := _out == "movie"
	if not movie:
		DirAccess.make_dir_recursive_absolute(_out)
	var cab: Cabinet3D = main.stage.cabinet
	await _frames(30)
	for c: Array in CASES:
		cab.line_overlay.clear()
		for v in cab.reel_views:
			v.clear_highlights()
		var wins: Array = []
		for w: Array in c[1]:
			# 見本の役の絵柄を、そのラインの位置へ書き込む（配列は確認用に書き換えるだけ）
			for r in 3:
				var strip := cab.reel_views[r].strip
				strip.symbols[cab.strip_index_at(r, cab.config.paylines[w[0]].rows[r])] = w[1]
			wins.append({"line": w[0], "symbol": w[1]})
		for v in cab.reel_views:
			v.clear_highlights()
		main.marking.clear()
		if c[0] == "marked":
			main.marking.toggle(&"seven")
		await _frames(24)
		main.stage.director.play_win(wins)
		var shot := 0
		for f in 120 if movie else 60:
			await get_tree().process_frame
			if not movie and shot < TIMES.size() and f >= int(TIMES[shot] * 60.0):
				await RenderingServer.frame_post_draw
				var img := get_viewport().get_texture().get_image()
				if RenderInfo.linear_canvas(get_viewport()):
					img.convert(Image.FORMAT_RGBAH)
					img.linear_to_srgb()
				img.convert(Image.FORMAT_RGB8)
				img.save_png("%s/%s_%d.png" % [_out, c[0], shot])
				shot += 1
	get_tree().quit()

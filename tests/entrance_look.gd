extends Node
## 隠しキャラの登場シーンの確認と静止画（D-121）。最後まで流して、終わったらタイトルへ戻るかを見る。
## 使い方: godot --path . --fixed-fps 20 --resolution 1280x720 res://tests/entrance_look.tscn -- <出力先> [lead|main]（--headless なら確認だけ。lead は落ちてくる前、main はそのあとだけ撮る）
## 動画: --write-movie <出力.avi> --fixed-fps 30 を付け、-- movie で呼ぶ（最後まで描くだけ）

const TIMES := [-9.3, -8.7, -7.7, -7.2, -6.2, -5.45, -3.4, -2.3, -1.2, 1.2, 2.05, 2.3, 3.4, 4.1, 5.1, 6.1, 7.2, 7.9, 8.8, 9.6, 10.5, 11.2, 12.5]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 and args[0] != "movie" else "/tmp/entrance"
	DirAccess.make_dir_recursive_absolute(out)
	var scene := SecretEntrance.new()
	var over := [false]
	add_child(scene)
	scene.finished.connect(func() -> void: over[0] = true)
	var movie := args.has("movie")
	var shown := DisplayServer.get_name() != "headless"
	for i in (0 if movie else TIMES.size()):
		if args.has("lead") and TIMES[i] > 0.0 or args.has("main") and TIMES[i] < 0.0:
			continue
		while scene._t < TIMES[i]:
			RenderingServer.render_loop_enabled = scene._t > TIMES[i] - 0.45   # 撮る少し前だけ描く（粒を育てるため）
			await get_tree().process_frame
		if shown:
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			if RenderInfo.linear_canvas(get_viewport()):
				img.linear_to_srgb()
			img.convert(Image.FORMAT_RGB8)
			img.save_jpg("%s/entrance_%02d.jpg" % [out, i], 0.92)
	RenderingServer.render_loop_enabled = movie
	while scene._t < SecretEntrance.LENGTH - 0.01 and not over[0]:
		await get_tree().process_frame
	for i in 3:
		await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	print("ok" if over[0] else "FAIL", "  最後まで流れて終わる")
	get_tree().quit(0 if over[0] else 1)

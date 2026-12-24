extends Node
## 祝福演出の各瞬間の静止画（見た目の確認用）。プレビュー画面を使い、時刻を指定して撮る。
## 使い方: godot --path . --resolution 1920x1080 res://tests/celebration_look.tscn -- <出力先> [演出の番号,…] [解放からの秒数,…] [ui] [soft]
## soft を付けると「フラッシュを減らす」設定で撮る。
## 秒数は解放の瞬間を 0 とする（負は解放の前）。


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "/tmp/celebration"
	var which := args[1].split(",") if args.size() > 1 else PackedStringArray(["0", "1", "2", "3", "5", "7", "8"])
	var times := args[2].split(",") if args.size() > 2 else PackedStringArray(["-1.4", "-0.4", "-0.1", "0.05", "0.3", "1.2", "2.2", "3.4"])
	DirAccess.make_dir_recursive_absolute(out)
	var view: CelebrationPreview = (load("res://scenes/celebration_preview.tscn") as PackedScene).instantiate()
	add_child(view)
	view._ui.visible = args.has("ui")
	if args.has("soft"):
		FxSettings.reduce_flashing = true
	if args.has("ui"):
		view.director.voices.set_solo(&"beam", true)   # 押したボタンの見え方も撮る
	for i in 3:
		await get_tree().process_frame
	for w in which:
		var index := int(w)
		view.select(index)
		view.play()
		view.director.set_paused(true)
		await get_tree().process_frame
		var release := view.director.score.release if index > 0 else 0.0
		for t in times:
			var at := release + float(t)
			if at < 0.0 or at > view.director.score.end:
				continue
			view.scrub(at)
			for i in 2:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			if RenderInfo.linear_canvas(get_viewport()):
				img.convert(Image.FORMAT_RGBAH)
				img.linear_to_srgb()
			img.convert(Image.FORMAT_RGB8)
			img.save_png("%s/%d_%s.png" % [out, index, t])
	print("done")
	get_tree().quit(0)

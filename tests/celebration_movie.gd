extends Node
## 祝福演出を音つきの動画に書き出す（映像と音の同期の確認にも使う）。
## 実行: godot --path . --resolution 1280x720 --write-movie <出力.avi> --fixed-fps 30 res://tests/celebration_movie.tscn -- <演出の番号,…>
## 番号は CelebrationPreview.ENTRIES の並び。


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var which := args[0].split(",") if args.size() > 0 else PackedStringArray(["5"])
	var view: CelebrationPreview = (load("res://scenes/celebration_preview.tscn") as PackedScene).instantiate()
	add_child(view)
	view._ui.visible = false
	await get_tree().create_timer(0.8).timeout
	for w in which:
		view.select(int(w))
		await get_tree().create_timer(0.4).timeout
		print("start frame=%d release=%.3f" % [Engine.get_process_frames(), view.director.score.release])
		view.director.released.connect(func() -> void: print("released frame=%d" % Engine.get_process_frames()), CONNECT_ONE_SHOT)
		view.play()
		await view.director.finished
		await get_tree().create_timer(0.9).timeout
	get_tree().quit(0)

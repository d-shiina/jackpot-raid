extends Node
## 「狙え！」の表示の静止画。告知済みのフラグを持ち越した回転を本物の流れで始めて撮る。
## 使い方: godot --path . --fixed-fps 20 --resolution 1920x1080 res://tests/aim_callout_look.tscn -- <出力先> [seven,bar,rainbow_seven]

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/aim_callout"
	DirAccess.make_dir_recursive_absolute(out)
	for name: String in (args[1] if args.size() > 1 else "seven,bar,rainbow_seven").split(","):
		var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
		main.run_enabled = false
		main.play_intro = false
		add_child(main)
		await _frames(12)
		main.marking.toggle(&"sword")
		main.game.bonus_flag = StringName(name)
		main.game.announcer.announced = true
		main.stage.cabinet.pull_lever()
		var f := 0
		for at: int in [2, 5, 14, 40]:
			await _frames(at - f)
			f = at
			await _shot("%s/%s_%02d.jpg" % [out, name, at])
		main.queue_free()
		await _frames(3)
	get_tree().quit()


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

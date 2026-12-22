extends Node
## 設定メニューの静止画と、画面に収まっているかの確認。
## 使い方: godot --path . --resolution 1920x1080 res://tests/menu_look.tscn -- <出力ファイル.jpg>


func _ready() -> void:
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	add_child(main)
	await get_tree().process_frame
	var menu: PauseMenu = main.find_children("*", "PauseMenu", true, false)[0]
	menu.show_new_run = true
	menu.open()
	for i in 3:
		await get_tree().process_frame
	var r := (menu.get_child(0) as Control).get_global_rect()
	var fits := get_viewport().get_visible_rect().encloses(r)
	print("%s 設定メニューが画面に収まる（%s）" % ["ok  " if fits else "FAIL", r])
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if RenderInfo.linear_canvas(get_viewport()):
			img.convert(Image.FORMAT_RGBAH)
			img.linear_to_srgb()
		img.convert(Image.FORMAT_RGB8)
		img.save_jpg(args[0])
	get_tree().quit(0 if fits else 1)

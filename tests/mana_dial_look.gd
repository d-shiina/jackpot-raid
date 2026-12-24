extends Node
## 魔力の計器の見え方（空・途中・発動できる・満タン・解放中）の静止画。
## 使い方: godot --path . --fixed-fps 15 --resolution 1920x1080 res://tests/mana_dial_look.tscn -- <出力先>

const STATES := {
	"empty": {"mana": 0, "ready": false, "active": false, "streak": 0},
	"half": {"mana": 4, "ready": false, "active": false, "streak": 2},
	"ready": {"mana": 7, "ready": true, "active": false, "streak": 0},
	"full": {"mana": 10, "ready": true, "active": false, "streak": 0},
	"active": {"mana": 0, "ready": false, "active": true, "streak": 0, "release_left": 2},
}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "/tmp/mana_dial"
	DirAccess.make_dir_recursive_absolute(out)
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.save_path = ""
	add_child(main)
	for i in 12:
		await get_tree().process_frame
	for id: String in STATES:
		var s: Dictionary = main.game.gauge.snapshot()
		s.merge(STATES[id], true)
		main.gauge_hud.apply(s)
		for i in 9:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if RenderInfo.linear_canvas(get_viewport()):
			img.convert(Image.FORMAT_RGBAH)
			img.linear_to_srgb()
		img.convert(Image.FORMAT_RGB8)
		img.save_jpg("%s/dial_%s.jpg" % [out, id], 0.92)
	get_tree().quit()

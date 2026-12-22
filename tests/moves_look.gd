extends Node3D
## 戦闘の体の動きの連続写真（主人公と武器だけ）。
## 使い方: godot --path . --resolution 1600x900 res://tests/moves_look.tscn -- <出力先> [slash_a,cast,…] [mage] [hammer]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/moves"
	DirAccess.make_dir_recursive_absolute(out)
	PlayerCharacter3D.selected = 1 if args.has("mage") else 0
	var cam := Camera3D.new()
	add_child(cam)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 4.6
	cam.look_at_from_position(Vector3(5.0, 2.2, 7.5), Vector3(0, 1.1, 0))
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 20, 0)
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.16, 0.2, 0.24)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.7
	add_child(env)
	var right := cam.global_basis.x
	var ids: PackedStringArray = args[1].split(",") if args.size() > 1 else PackedStringArray(BattleMoves.moves().keys())
	for id in ids:
		var row: Array[Node] = []
		for i in 7:
			var c := PlayerCharacter3D.create(1.2)
			add_child(c)
			c.position = right * (i - 3) * 1.15
			c.hold((load("res://assets/models/weapons/%s.glb" % ("skull_hammer" if args.has("hammer") else "fate_sword")) as PackedScene).instantiate())
			var a := StringName("battle/" + id)
			c._anim.play(a)
			c._anim.seek(c._anim.get_animation(a).length * [0.0, 0.12, 0.22, 0.32, 0.45, 0.62, 1.0][i] if id == "stance" else [0.0, 0.5, 0.92, 1.0, 1.25, 1.8, 2.6][i] * maxf(BattleMoves.hit_time(id), 0.05), true)
			c._anim.pause()
			row.append(c)
		for i in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if RenderInfo.linear_canvas(get_viewport()):
			img.convert(Image.FORMAT_RGBAH)
			img.linear_to_srgb()
		img.convert(Image.FORMAT_RGB8)
		img.get_region(Rect2i(0, img.get_height() / 4, img.get_width(), img.get_height() / 2)).save_jpg("%s/%s.jpg" % [out, id], 0.9)
		for c in row:
			c.free()
	get_tree().quit()

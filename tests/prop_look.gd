extends Node3D
## 小物の部品の一覧を撮る（1 枚に 12 個ずつ）。
## 使い方: godot --path . --resolution 1920x1080 res://tests/prop_look.tscn -- <出力先> [名前,名前,…]

const COLS := 4
const ROWS := 3


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/props"
	DirAccess.make_dir_recursive_absolute(out)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.42, 0.62, 0.66)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.84, 0.95)
	env.ambient_light_energy = 0.5
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_hdr_threshold = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -34, 0)
	sun.light_color = Color(1.0, 0.92, 0.76)
	sun.shadow_enabled = true
	add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 9.6
	cam.position = Vector3(0, 6.5, 20)
	add_child(cam)
	cam.look_at(Vector3.ZERO)
	var list: Array = Array(args[1].split(",")) if args.size() > 1 else PropLib.names()
	var page := 0
	while page * COLS * ROWS < list.size():
		var holder := Node3D.new()
		add_child(holder)
		for i in COLS * ROWS:
			var k := page * COLS * ROWS + i
			if k >= list.size():
				break
			var mi := PropLib.place(holder, StringName(list[k]), Vector3.ZERO, 22.0)
			var box := mi.get_aabb()
			var s := 2.5 / maxf(box.size.length() * 0.72, 0.01)
			mi.scale = Vector3.ONE * s
			var cell := Vector3((float(i % COLS) - 1.5) * 4.2, (1.0 - float(i / COLS)) * 3.1, 0)
			mi.position = cell - mi.basis * box.get_center()
			var l := Label3D.new()
			l.text = str(list[k])
			l.font_size = 40
			l.position = cell + Vector3(0, -1.35, 2.5)
			holder.add_child(l)
		for i in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if RenderInfo.linear_canvas(get_viewport()):
			img.linear_to_srgb()
		img.save_png("%s/props_%d.png" % [out, page])
		holder.queue_free()
		page += 1
	get_tree().quit()

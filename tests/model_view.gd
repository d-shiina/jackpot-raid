extends Node3D
## 筐体モデル単体の確認: 無地の背景に置いて、正面と斜めから撮る。
## 使い方: godot --path . --resolution 1920x1080 res://tests/model_view.tscn -- <出力先> [stone|sky|tripo|<assets/models からの GLB パス>]

var _out := "/tmp/model"
var _style: StringName = &"sky"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	if args.size() > 1:
		_style = StringName(args[1])
	DirAccess.make_dir_recursive_absolute(_out)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.66, 0.72)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.80, 0.95)
	env.ambient_light_energy = 0.70
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, 32.0, 0.0)
	sun.light_color = Color(1.0, 0.93, 0.78)
	sun.light_energy = 0.66
	sun.shadow_enabled = true
	add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(12, 12)
	floor_mesh.mesh = plane
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.66, 0.68, 0.70)
	floor_mesh.material_override = fm
	add_child(floor_mesh)
	if String(_style).ends_with(".glb"):
		# 受け取った GLB をそのまま置く（幅 1 のモデルを筐体の幅に合わせる）
		var scene: PackedScene = load("res://assets/models/" + String(_style))
		var model: Node3D = scene.instantiate()
		model.scale = Vector3.ONE * 2.2
		add_child(model)
		_style = StringName(String(_style).get_file().get_basename())
	else:
		var cab := Cabinet3D.new()
		cab.style = _style
		cab.input_enabled = false
		add_child(cab)
	var cam := Camera3D.new()
	cam.fov = 35.0
	add_child(cam)
	cam.make_current()
	_run.call_deferred(cam)


func _shot(name: String) -> void:
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_png("%s/%s.png" % [_out, name])
	print("shot ", name)


func _run(cam: Camera3D) -> void:
	var target := Vector3(0.0, 0.88, 0.2)
	for view: Array in [["front", Vector3(0.0, 1.25, 4.6)], ["oblique", Vector3(3.0, 1.9, 3.6)], ["oblique_left", Vector3(-2.6, 2.6, 3.4)], ["top", Vector3(0.0, 4.2, 2.6)], ["side", Vector3(5.2, 1.1, 0.4)]]:
		cam.position = view[1]
		if view[0] == "side" and get_child_count() > 0:
			# 側面: レバーを引いた状態にして、筐体や操作台とぶつからないかを見る
			for c in get_children():
				if c is Cabinet3D:
					(c as Cabinet3D).preview_lever(1.0)
		cam.look_at(target)
		await _shot("%s_%s" % [_style, view[0]])
	get_tree().quit()

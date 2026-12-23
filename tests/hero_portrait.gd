extends Node
## 主人公の顔（HUD のポートレート）を、ゲームの質感のまま、背景を抜いて撮る。
## 使い方: godot --path . res://tests/hero_portrait.tscn -- <出力.png> [主人公の番号] [顔の中心の高さ] [写す幅]

const SIZE := 512
const YAW := -28.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "/tmp/portrait.png"
	var middle := float(args[2]) if args.size() > 2 else 0.845
	var width := float(args[3]) if args.size() > 3 else 0.36
	var view := SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	view.size = Vector2i.ONE * SIZE * 2     # 倍で撮って縮め、縁をなめらかにする
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	var hero: PlayerCharacter3D = (load(PlayerCharacter3D.SCENE) as PackedScene).instantiate()
	hero.data = load(PlayerCharacter3D.ROSTER[int(args[1]) if args.size() > 1 else 0])
	hero.rotation_degrees.y = YAW
	view.add_child(hero)
	hero.play_idle()
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35.0, -30.0, 0.0)
	view.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = width
	cam.position = Vector3(0.0, middle, 3.0)
	view.add_child(cam)
	cam.current = true
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := view.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
	img.save_png(out)
	print("saved ", out)
	get_tree().quit()

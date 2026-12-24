extends Node
## マップの予兆に使う、幕の主の影（assets/art/omens/<敵の id>.png）を撮る。形だけを写し、縁を光らせるのは BossOmen。
## 使い方: godot --path . res://tests/boss_shadow.tscn -- <出力先の絶対パス>。そのあと --import

const SIZE := 384


func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var view := SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	view.size = Vector2i.ONE * SIZE * 2
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40.0, 140.0, 0.0)   # 後ろから当てて、縁だけを拾う
	view.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 1.45
	cam.position = Vector3(0.0, 0.62, 4.0)
	view.add_child(cam)
	cam.current = true
	var table: EncounterTable = load("res://data/encounters.tres")
	for act in [1, 2, 3]:
		for e in table.pool(act, &"boss", 0):
			var d: EnemyData = load("res://data/enemies/%s.tres" % e.enemy_ids[0])
			var b := Boss3D.new()
			b.height = 1.0
			b.rotation_degrees.y = -18.0
			view.add_child(b)
			b.set_model(d.model)
			b.set_regalia(d.id)
			b.set_look(d.tint, 1.0, d.glow)
			for i in 8:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := view.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			img.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
			img.save_png("%s/%s.png" % [out, d.id])
			print("saved ", d.id)
			b.queue_free()
			await get_tree().process_frame
	get_tree().quit()

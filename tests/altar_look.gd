extends Node3D
## 祭壇だけの静止画。使い方: tests/altar_look.tscn -- <出力先> [shrine,thunder,blood,bastion,mix] [close]

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "/tmp"
	var list := (args[1] if args.size() > 1 else "shrine,thunder,blood,bastion,mix").split(",")
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.05, 0.08, 0.10)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.68, 0.75)
	e.ambient_light_energy = 0.5
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	e.glow_intensity = 0.35
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, 28, 0)
	sun.light_energy = 1.2
	sun.light_color = Color(1.0, 0.92, 0.80)
	sun.shadow_enabled = true
	add_child(sun)
	var engine := FateEngine3D.new()
	add_child(engine)
	engine.scale = Vector3.ONE * 1.3
	engine.build()
	engine.core.ready_glow = true
	for b in engine.buttons:
		b.mode = StopCrystal3D.Mode.READY
	engine.rack.sync(5, FateShardRack3D.Why.SYNC)
	var cam := Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.86, 4.4), Vector3(0, 1.45, 0))
	cam.current = true
	for s in list:
		var looks := {}
		for i in FateEngine3D.SLOTS.size():
			looks[FateEngine3D.SLOTS[i]] = {"series": StringName(s) if s != "mix" else AltarLib.SERIES[i % 4], "tint": Color.WHITE}
		engine.apply_looks(looks, &"")
		engine.reset_awakening()
		await _wait(12)
		_save("%s/altar_%s.jpg" % [out, s])
		if args.has("close"):
			cam.look_at_from_position(Vector3(-0.75, 1.95, 2.3), Vector3(-0.75, 0.98, 0.7))
			await _wait(4)
			_save("%s/altar_%s_core.jpg" % [out, s])
			cam.look_at_from_position(Vector3(0.0, 1.85, 2.3), Vector3(0, 0.98, 0.7))
			engine.play_awakening(StringName(s) if s != "mix" else &"shrine")
			engine.perfect(1)
			await _wait(4)
			_save("%s/altar_%s_btn.jpg" % [out, s])
			cam.look_at_from_position(Vector3(0, 1.86, 4.4), Vector3(0, 1.45, 0))
			await _wait(30)
			_save("%s/altar_%s_awake.jpg" % [out, s])
	get_tree().quit()


func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw


func _save(path: String) -> void:
	get_viewport().get_texture().get_image().save_jpg(path, 0.9)
	print("saved ", path)

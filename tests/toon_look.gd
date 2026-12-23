extends Node
## 「今」と「アニメ調」の見比べ用の静止画。戦場（敵と主人公）と、主人公 2 人の寄り。
## 使い方: godot --path . --fixed-fps 10 --resolution 1920x1080 res://tests/toon_look.tscn -- <出力先> <on|off> [敵の id] [構図,…] [重さを測るコマ数]
## 構図は BattleStageConfig.shots の名前。「:mage」を付けると魔法使い。

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	DirAccess.make_dir_recursive_absolute(out)
	ToonLook.use(args[1] == "on")
	var stage := SlotStage3D.new()
	add_child(stage)
	stage.cabinet.visible = false
	stage.backdrop.visible = false
	stage.lcd.visible = false
	for layer: CanvasLayer in stage.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	var field := stage.field
	field.enemy.set_model(StringName(args[2] if args.size() > 2 else "fate_warden"))
	field.enemy.set_look(Color.WHITE, 1.0, Color(0, 0, 0, 0))
	var cam := stage.camera
	cam.environment = field.environment
	cam.set_dof(0.0, 7.0, 0.01)
	for n in (args[3] if args.size() > 3 else "WIDE,FACE,FACE:mage,ENEMY").split(","):
		var who := n.split(":")
		var pick := 1 if who.size() > 1 else 0
		if PlayerCharacter3D.selected != pick:
			PlayerCharacter3D.show_as(get_tree(), pick)
			field.reset_ally()
		var s := field.shot(StringName(who[0]))
		cam.set_home(s.pos, s.target, s.fov, 0.0)
		for i in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var rid := get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(rid, true)
		var times: Array[float] = []
		for i in int(args[4]) if args.size() > 4 else 0:
			await RenderingServer.frame_post_draw
			times.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		times.sort()
		print("toon %s %s: 描画命令 %d、三角形 %d、GPU 中央 %.1f ms" % [args[1], n,
			RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
			times[times.size() / 2] if not times.is_empty() else -1.0])
		var img := get_viewport().get_texture().get_image()
		if RenderInfo.linear_canvas(get_viewport()):
			img.convert(Image.FORMAT_RGBAH)
			img.linear_to_srgb()
		img.convert(Image.FORMAT_RGB8)
		img.save_jpg(out.path_join("%s_%s.jpg" % [n.to_lower().replace(":", "_"), args[1]]), 0.95)
	get_tree().quit()

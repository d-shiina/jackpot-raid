extends Node
## 主人公と敵の質感を、戦場の光で 1 体ずつ寄って撮る（材質とシェーダーの調整用）。
## 使い方: godot --path . --fixed-fps 10 --resolution 960x960 res://tests/surface_look.tscn -- <出力先> <名前,…> [plain]
## 名前: explorer / mage（全身）、explorer_face / mage_face（顔）、敵の id。plain を付けると標準の材質のまま（比較用）。

const HEROES := ["explorer", "mage"]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "/tmp/surface"
	var names := (args[1] if args.size() > 1 else "explorer,mage,gear_rat").split(",")
	DirAccess.make_dir_recursive_absolute(out)
	FigureLook.enabled = not args.has("plain")
	var stage := SlotStage3D.new()
	add_child(stage)
	stage.cabinet.visible = false
	stage.backdrop.visible = false
	stage._front_ui.visible = false
	var field := stage.field
	var cam := stage.camera
	cam.environment = field.environment
	cam.set_dof(0.0, 7.0, 0.01)
	for n in names:
		var hero := n.get_slice("_face", 0)
		if HEROES.has(hero):
			field.ally.visible = true
			PlayerCharacter3D.show_as(get_tree(), HEROES.find(hero))
			field.reset_ally()
			var tall: float = field.config.ally_height
			var face := n.ends_with("_face")
			var at := field.ally.global_position + Vector3(0.0, tall * (0.80 if face else 0.52), 0.0)
			var front := field.ally.global_basis.z.normalized().rotated(Vector3.UP, 0.45)
			cam.set_home(at + front * tall * (1.25 if face else 2.5) + Vector3(0, tall * 0.08, 0), at, 28.0, 0.0)
		else:
			field.ally.visible = false
			var data: EnemyData = load("res://data/enemies/%s.tres" % n)
			var e := field.enemy
			e.set_model(data.model)
			e.set_look(data.tint, data.scale, data.glow)
			e.set_charge(0.3)
			var at := field.enemy_center()
			var front := field.enemy_markers[0].global_basis.z
			cam.set_home(at + front.rotated(Vector3.UP, 0.45) * 10.5 + Vector3(0, 1.0, 0), at + front * 0.6, 34.0, 0.0)
		for i in 8:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if RenderInfo.linear_canvas(get_viewport()):
			img.convert(Image.FORMAT_RGBAH)
			img.linear_to_srgb()
		img.convert(Image.FORMAT_RGB8)
		img.save_jpg(out.path_join(n + ".jpg"), 0.92)
	get_tree().quit()

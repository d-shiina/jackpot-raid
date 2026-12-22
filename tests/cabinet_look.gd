extends Node
## 筐体のレバーとボタンの見え方の確認（戦闘画面の全体と、レバー・ボタンの拡大）。
## 使い方: godot --path . --resolution 1920x1080 res://tests/cabinet_look.tscn -- <出力先> [shrine|thunder|both] [raw]
## raw を付けると、3D の輪郭をなめらかにする設定を切って撮る（比較用）。


## 全部位が雷神の装備だと答える見た目確認用の装備。
class AllThunder extends Loadout:
	func equipped(slot: StringName) -> EquipmentData:
		var d := EquipmentData.new()
		d.id = &"thunder_eye_cabinet" if slot == &"cabinet" else (&"thunder_lever" if slot == &"lever" else &"thunder_button")
		return d


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/cabinet"
	var kinds: String = args[1] if args.size() > 1 else "both"
	var raw: bool = args.size() > 2 and args[2] == "raw"
	DirAccess.make_dir_recursive_absolute(out)
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.save_path = ""
	add_child(main)
	if raw:
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
		get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	for kind: String in (["shrine", "thunder"] if kinds == "both" else [kinds]):
		if kind == "thunder":
			main.stage.cabinet.apply_equipment(AllThunder.new())
		for i in 12:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if RenderInfo.linear_canvas(get_viewport()):
			img.linear_to_srgb()
		img.save_png("%s/%s.png" % [out, kind])
		var cam := get_viewport().get_camera_3d()
		var cab: Cabinet3D = main.stage.cabinet
		for part: String in ["Core_Crystal", "Core_Base", "Button_Cap_1"]:
			var c := cam.unproject_position((cab.parts[part] as Node3D).global_position)
			var r := Rect2i(Vector2i(c) - Vector2i(150, 110), Vector2i(300, 220)).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
			if r.has_area():
				var crop := img.get_region(r)
				crop.resize(r.size.x * 3, r.size.y * 3, Image.INTERPOLATE_NEAREST)
				crop.save_png("%s/%s_%s.png" % [out, kind, part])
		print("saved ", kind)
	get_tree().quit()

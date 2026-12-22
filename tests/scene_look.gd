extends Control
## 情景だけの静止画（UI なし。野営地・宝物庫・石碑・封印の間・整備台・鍛冶）。速い確認用。
## 使い方: godot --path . --resolution 1920x1080 res://tests/scene_look.tscn -- <出力先> [camp,vault,altar,gate,bench,forge]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/scene"
	var list := (args[1] if args.size() > 1 else "camp,vault,altar,gate,bench,forge").split(",")
	DirAccess.make_dir_recursive_absolute(out)
	var d := Diorama3D.new()
	add_child(d)
	for name in list:
		d.show_theme(StringName(name), name in ["camp", "vault", "altar", "gate"])
		for i in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if RenderInfo.linear_canvas(get_viewport()):
			img.linear_to_srgb()
		img.save_png("%s/%s.png" % [out, name])
		print("saved ", name)
	get_tree().quit()

extends Node3D
## 3D 戦場だけを、各構図で撮る（部品と構図の調整用）。
## 使い方: godot --path . --resolution 1920x1080 res://tests/battle_field_look.tscn -- <出力先> [構図 ...]

var out := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else "/tmp"
	var stage := SlotStage3D.new()
	add_child(stage)
	stage.cabinet.visible = false
	stage.backdrop.visible = false
	var field := stage.field
	var cam := stage.camera
	cam.environment = field.environment
	cam.set_dof(0.0, 7.0, 0.01)
	var names: Array = args.slice(1) if args.size() > 1 else field.config.shots.keys()
	for n: String in names:
		var s := field.shot(StringName(n))
		cam.set_home(s.pos, s.target, s.fov, 0.0)
		await get_tree().create_timer(0.4).timeout
		await shot("field_" + n.to_lower())
	get_tree().quit()


## 画面を保存する。Forward+ の HDR 2D は線形なので、見た目どおりの色へ直す。
func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg(out.path_join(name + ".jpg"), 0.92)

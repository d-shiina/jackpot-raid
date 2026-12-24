extends Node
## RUSH の見た目の確認: 通常時と各段階（STAGE 1〜5）、SECOND WIND、突入の途中を撮る。
## 実行: godot --path . --resolution 1920x1080 res://tests/rush_look.tscn -- <出力先> [quality]

var _out := "/tmp/rushlook"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	if args.size() > 1:
		FxSettings.vfx_quality = int(args[1])
	DirAccess.make_dir_recursive_absolute(_out)
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false   # 1 戦だけの確認（ランの画面を出さない）
	main.seed_value = 20261221
	main.play_intro = false
	add_child(main)
	_run.call_deferred(main)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_png("%s/%s.png" % [_out, name])


func _snap(chain: int, total: int, wind: int = 0) -> Dictionary:
	return {"active": true, "mode": 1, "rush_name": "SECOND WIND" if wind > 0 else "JACKPOT RUSH", "rank": 0, "continue_bp": 7000,
		"setting": 1, "chain": chain, "stock": 2, "stock_max": 5, "total_damage": total, "attack_percent": 200,
		"second_wind_available": true, "second_wind_left": wind}


func _run(main: Node) -> void:
	var world: RushWorldFx = main.rush_world
	var fx: RushFx = main.rush_fx
	await get_tree().create_timer(0.5).timeout
	await _shot("stage0_normal")
	var chains := [0, 2, 5, 7, 12, 21]
	for s in range(1, 6):
		world.set_stage(s, 0.0)
		fx.on_changed(_snap(chains[s], chains[s] * 45))
		for i in 6:
			await get_tree().process_frame
		await get_tree().create_timer(1.0).timeout
		await _shot("stage%d" % s)
	# SECOND WIND（魔力が消えた状態）
	world.set_stage(3, 0.0)
	world.play_fade()
	fx.on_changed(_snap(7, 312, 3))
	await get_tree().create_timer(3.0).timeout
	await _shot("second_wind")
	# 題字（突入の 1.0 秒の場面を止めて撮る）
	world.reset()
	world.set_stage(1, 0.0)
	fx.on_changed(_snap(0, 0))
	world._show_title("JACKPOT RUSH", 60.0)
	world._shockwave(1.0)
	await get_tree().create_timer(1.2).timeout
	await _shot("entry_title")
	get_tree().quit()

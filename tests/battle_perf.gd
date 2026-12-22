extends Node
## 戦闘画面の描画の重さを、画質の設定ごとに測る（1 フレームの平均ミリ秒）。目押しは 60fps を割ると不利になるため。
## 使い方: godot --path . --resolution 1920x1080 res://tests/battle_perf.tscn -- [1 設定あたりのフレーム数]
## 実機では垂直同期を切って測る。クラウドのソフトウェア描画では、設定どうしの比だけを見る。

const CASES: Array[Array] = [
	["いまの設定", Viewport.MSAA_4X, Viewport.SCREEN_SPACE_AA_SMAA, 3],
	["SMAA なし", Viewport.MSAA_4X, Viewport.SCREEN_SPACE_AA_DISABLED, 3],
	["MSAA なし", Viewport.MSAA_DISABLED, Viewport.SCREEN_SPACE_AA_SMAA, 3],
	["影だけ標準", Viewport.MSAA_4X, Viewport.SCREEN_SPACE_AA_SMAA, 2],
	["MSAA だけ・影は標準", Viewport.MSAA_4X, Viewport.SCREEN_SPACE_AA_DISABLED, 2],
	["以前の設定", Viewport.MSAA_DISABLED, Viewport.SCREEN_SPACE_AA_DISABLED, 2],
]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var frames := int(args[0]) if args.size() > 0 else 240
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.save_path = ""
	add_child(main)
	var vp := get_viewport()
	for i in 10:
		await get_tree().process_frame
	print("perf 画素数 ", vp.get_texture().get_size(), " / ", RenderingServer.get_video_adapter_name())
	for c in CASES:
		vp.msaa_3d = c[1]
		vp.screen_space_aa = c[2]
		RenderingServer.directional_soft_shadow_filter_set_quality(c[3])
		RenderingServer.positional_soft_shadow_filter_set_quality(c[3])
		for i in 4:
			await get_tree().process_frame
		var t := Time.get_ticks_usec()
		for i in frames:
			await get_tree().process_frame
		var ms := (Time.get_ticks_usec() - t) / 1000.0 / frames
		print("perf %s: %.2f ms (%.0f fps)" % [c[0], ms, 1000.0 / ms])
	get_tree().quit()

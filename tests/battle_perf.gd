extends Node
## 戦闘画面の描画の重さを、画質の設定ごとに測る（1 フレームのミリ秒の中央値と、遅いほうから 5% の値）。目押しは 60fps を割ると不利になるため。
## 使い方: godot --path . --resolution 1920x1080 res://tests/battle_perf.tscn -- [1 設定あたりのフレーム数]
## 1 設定は最長 20 秒で打ち切り、ウィンドウが隠れたときの外れ値は中央値で除く。
## 実機では垂直同期を切って測る。クラウドのソフトウェア描画では、設定どうしの比だけを見る。

const CASES: Array[Array] = [
	["いまの設定", Viewport.MSAA_4X, Viewport.SCREEN_SPACE_AA_SMAA, 2],
	["SMAA なし", Viewport.MSAA_4X, Viewport.SCREEN_SPACE_AA_DISABLED, 2],
	["MSAA なし", Viewport.MSAA_DISABLED, Viewport.SCREEN_SPACE_AA_SMAA, 2],
	["影のぼかしを高く", Viewport.MSAA_4X, Viewport.SCREEN_SPACE_AA_SMAA, 3],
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
	print("perf 画素数 ", get_window().size, " / ", RenderingServer.get_video_adapter_name())
	print("perf 3D を縮める比率 %.2f" % vp.scaling_3d_scale)
	for c in CASES:
		vp.msaa_3d = c[1]
		vp.screen_space_aa = c[2]
		RenderingServer.directional_soft_shadow_filter_set_quality(c[3])
		RenderingServer.positional_soft_shadow_filter_set_quality(c[3])
		for i in 4:
			await get_tree().process_frame
		var times: Array[float] = []
		var began := Time.get_ticks_usec()
		var last := began
		while times.size() < frames and last - began < 20_000_000:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			times.append((now - last) / 1000.0)
			last = now
		times.sort()
		var mid := times[times.size() / 2]
		print("perf %s: 中央 %.2f ms (%.0f fps)、遅い 5%% は %.2f ms、%d コマ" % [c[0], mid, 1000.0 / mid, times[mini(times.size() * 95 / 100, times.size() - 1)], times.size()])
	get_tree().quit()

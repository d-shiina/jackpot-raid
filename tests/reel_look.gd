extends Node
## リールの窓と刻印の見え方の確認（静止画）。同じ配列・同じ位置・同じ速さで、刻印の見せ方 A・B・C を比べる。
## 使い方: godot --path . --fixed-fps 15 --resolution 1920x1080 res://tests/reel_look.tscn -- <出力先> [sheet,stop,spin,lab,snap,win] [絵柄 ID] [sheet のときだけ: 大きさ,横幅,帯の R,G,B]
## 回転中の絵は筐体の時計を止め、決まった位置を直接描く（描画の速さによらず同じ位置になる）。

var out := "/tmp/reel_look"
var main: Node
var cab: Cabinet3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var want := (args[1] if args.size() > 1 else "stop,spin,snap,win").split(",")
	var symbol := StringName(args[2] if args.size() > 2 else "seven")
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.save_path = ""
	main.seed_value = 5
	add_child(main)
	await frames(16)
	cab = main.stage.cabinet
	var style := FxSettings.mark_style
	if "stop" in want:
		await shot("stop")
	cab.set_process(false)
	if "sheet" in want:   # いまの設定のまま: 停止・回転・すべての絵柄。末尾の引数で「絵柄の大きさ,横幅,帯の R,G,B」を変えて比べる
		if args.size() > 3:
			var v := args[3].split_floats(",")
			cab.fx_config.symbol_scale = v[0]
			cab.fx_config.symbol_wide = v[1]
			cab.fx_config.surface_colors[cab.fx_config.surface] = Color(v[2], v[3], v[4])
			cab.apply_fx_config()
		await hold(0.0, 0.0, 3)
		await shot("sheet_stop")
		await hold(0.3, cab.machine.koma_per_sec(), 3)
		await shot("sheet_spin")
		main.marking.clear()
		main.marking.toggle(symbol)
		await hold(0.0, 0.0, 5)
		await shot("sheet_mark")
		main.marking.clear()
		put_all_symbols(0)
		await hold(0.0, 0.0, 5)
		await shot("sheet_all0")
		await hold(0.3, cab.machine.koma_per_sec(), 3)
		await shot("sheet_all0_spin")
		put_all_symbols(1)
		await hold(0.0, 0.0, 3)
		await shot("sheet_all1")
		get_tree().quit()
		return
	main.marking.clear()
	main.marking.toggle(symbol)
	for s in 3:
		FxSettings.mark_style = s
		if "stop" in want:
			await hold(0.0, 0.0, 5)
			await shot("stop_%s" % "ABC"[s])
		if "spin" in want:
			await hold(0.3, cab.machine.koma_per_sec(), 5)
			await shot("spin_%s" % "ABC"[s])
	FxSettings.mark_style = style
	if "allsym" in want:   # 帯の素材ごとに、すべての絵柄が読めるか
		main.marking.clear()
		for page in 2:
			put_all_symbols(page)
			for f in ReelFxConfig.SURFACE_NAMES.size():
				cab.fx_config.surface = f as ReelFxConfig.Surface
				cab.apply_fx_config()
				await hold(0.0, 0.0, 3)
				await shot("all%d_%d" % [page, f])
	if "surface" in want or "paint" in want:   # 帯の素材の比較（停止・回転・刻印・成立）。paint は手描き風の石 3 案だけ
		for f in ReelFxConfig.SURFACE_NAMES.size():
			if "surface" not in want and f < ReelFxConfig.Surface.BLOCK:
				continue
			cab.fx_config.surface = f as ReelFxConfig.Surface
			cab.apply_fx_config()
			main.marking.clear()
			await hold(0.0, 0.0, 3)
			await shot("surface%d_stop" % f)
			await hold(0.3, cab.machine.koma_per_sec(), 3)
			await shot("surface%d_spin" % f)
			main.marking.toggle(symbol)
			await hold(0.0, 0.0, 5)
			await shot("surface%d_mark" % f)
	if "lab" in want:   # 開発用の比較パネル（F8）
		main._toggle_reel_lab()
		await hold(0.3, cab.machine.koma_per_sec(), 5)
		await shot("lab")
		main._toggle_reel_lab()
	if "snap" in want:
		await hold(0.0, 0.0, 6)
		cab.perfect(1)
		for i in 9:
			await frames(1)
			await shot("snap_%d" % i)
	if "rainbow" in want:   # 虹 7 と刻印が見分けられるか
		main.marking.clear()
		main.marking.toggle(&"seven")
		for r in 3:
			var i := cab.strip_index_at(r, 1 - r)
			cab.reel_views[r].strip.symbols[i] = &"rainbow_seven"
			cab.reel_views[r].rebuild_strip()
		for m: int in 2:
			await hold(0.0 if m == 0 else 0.2, 0.0 if m == 0 else cab.machine.koma_per_sec(), 5)
			await shot("rainbow_%d" % m)
	if "glass" in want:   # 陶板の帯での PERFECT と役の成立（snap・win と一緒に指定する）
		cab.fx_config.surface = ReelFxConfig.Surface.TILE
		cab.apply_fx_config()
	if "win" in want:
		cab.play_win([{"line": 1, "symbol": symbol}, {"line": 3, "symbol": &"bolt"}])
		for i in 6:
			await frames(3)
			await shot("win_%d" % i)
	get_tree().quit()


## 見えている 9 コマを、絵柄の一覧に差し替える（page 0 と 1 で全種類）。
func put_all_symbols(page: int) -> void:
	var kinds: Array[StringName] = [&"sword", &"shield", &"heart", &"bolt", &"gem", &"skull", &"seven", &"bar", &"blank", &"rainbow_seven", &"wild", &"sword"]
	for r in 3:
		for row in 3:
			cab.reel_views[r].strip.symbols[cab.strip_index_at(r, 1 - row)] = kinds[mini(page * 9 + row * 3 + r, kinds.size() - 1)]
		cab.reel_views[r].rebuild_strip()


func hold(offset: float, speed: float, n: int) -> void:
	for i in n:
		for r in 3:
			cab.reel_views[r].display(cab.machine.reels[r].stopped_index() + offset * (r + 1), speed)
		await get_tree().process_frame


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## 画面を保存する。Forward+ の HDR 2D は線形なので、見た目どおりの色へ直す。
func shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("%s/%s.jpg" % [out, shot_name], 0.92)
	print("shot ", shot_name)

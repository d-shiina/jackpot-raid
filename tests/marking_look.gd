extends Node
## マーキングの見た目の確認: 同じ場面をマーキングなし・ありで撮る（停止中・回転中・一覧の説明・解像度違い）。
## 使い方: godot --path . --resolution 1920x1080 res://tests/marking_look.tscn -- <出力先> [絵柄 ID ...]
## 回転中の絵は、実際のリール（ReelModel）を仮想の時計で動かして撮るので、描画の速さによらず同じ位置になる。

var _out := "/tmp/marking"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.seed_value = 20261221
	main.play_intro = false
	add_child(main)
	var symbols: Array[StringName] = []
	symbols.assign(args.slice(1) if args.size() > 1 else PackedStringArray(["seven", "sword"]))
	_run.call_deferred(main, symbols)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_png("%s/%s.png" % [_out, name])
	print("shot ", name)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _run(main: Node, symbols: Array[StringName]) -> void:
	var cab: Cabinet3D = main.stage.cabinet
	var marking: SymbolMarking = main.marking
	await _wait(1.0)
	await _shot("stop_off")
	for s in symbols:
		marking.clear()
		marking.toggle(s)
		await _wait(1.6)
		await _shot("stop_%s" % s)
	var bar: MarkingBar = main.marking_bar
	bar._set_cursor(bar.icons.find_custom(func(i: MarkingIcon) -> bool: return i.symbol == symbols[0]))
	await _wait(0.5)
	await _shot("tooltip")
	# 回転中（選んだ速さ、標準は 18 コマ/秒）。筐体の時計を止め、同じ位置で比べる
	bar._set_cursor(-1)
	cab.set_process(false)
	for s: StringName in [&""] + symbols:
		marking.clear()
		if s != &"":
			marking.toggle(s)
		for i in 12:
			for r in 3:
				cab.reel_views[r].display(0.3 + r * 0.25, cab.machine.koma_per_sec())
			await get_tree().process_frame
		await _shot("spin_%s" % (s if s != &"" else &"off"))
	# 何種類も指定した場合（将来の能力）と、同じ絵柄が並んだ場合の見分け。見た目だけをリールに渡す
	var many: Array[StringName] = [&"sword", &"shield", &"heart"]
	for v in cab.reel_views:
		v.set_marks(many)
	for speed: float in [cab.machine.koma_per_sec(), 0.0]:
		for i in 12:
			for r in 3:
				cab.reel_views[r].display(1.3 + r * 0.45 if speed > 0.0 else 2.0 + r, speed)
			await get_tree().process_frame
		await _shot("spin_many" if speed > 0.0 else "stop_many")
	# 成立の発光（中段）。絵柄が白く飛ばないこと
	var none: Array[StringName] = []
	for r in 3:
		cab.reel_views[r].set_marks(none)
		cab.reel_views[r].set_symbol_glow(2 + r, 1.0)
	await _wait(0.6)
	await _shot("stop_glow")
	get_tree().quit()

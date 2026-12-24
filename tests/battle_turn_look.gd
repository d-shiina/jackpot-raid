extends Node
## 1 ターンの流れ（筐体 → 3 スピンのストック → 液晶から 3D 戦闘 → 復帰）の静止画を撮る。
## 使い方: godot --path . --resolution 1920x1080 res://tests/battle_turn_look.tscn -- <出力先> [最大枚数] [間隔]

var main: Node
var out := "user://"
var _clock := 0.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.seed_value = 5
	add_child(main)
	main.game.phase_changed.connect(func(p: SlotGame.Phase) -> void: print("     %.2f 秒　%s" % [_clock, SlotGame.Phase.keys()[p]]))
	await wait(1.5)
	await shot("01_idle")
	for i in 3:
		if i == 2:
			await shot("02_stock2")
		await spin()
		while main.game.phase in [SlotGame.Phase.SPINNING, SlotGame.Phase.REEL_STOPPING, SlotGame.Phase.RESULT_RESOLVING, SlotGame.Phase.SPIN_RESULT]:
			await get_tree().process_frame
	# 描画が遅い環境では実時間で進めると要所を飛ばすので、コマごとに撮って並べる（1 コマおきに撮る）
	var n := 0
	var every := maxi(1, int(args[2])) if args.size() > 2 else 1   # 何コマおきに撮るか
	while main.game.phase != SlotGame.Phase.PLAYER_READY and n < int(args[1] if args.size() > 1 else "160"):
		await shot("t%02d_%s" % [n, String(SlotGame.Phase.keys()[main.game.phase]).to_lower()])
		n += 1
		for k in every:
			await get_tree().process_frame
	await wait(0.3)
	await shot("09_next_turn")
	print("ok   phase=%d turn=%d hp=%d/%d" % [main.game.phase, main.game.battle.turn, main.game.battle.player_hp, main.game.battle.enemy_hp])
	get_tree().quit()


func _process(delta: float) -> void:
	_clock += delta / maxf(Engine.time_scale, 0.01)


func spin() -> void:
	var cab: Cabinet3D = main.stage.cabinet
	cab.pull_lever()
	await wait(0.8)
	for r in 3:
		cab.press_stop(r)
	await wait(0.1)


func wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


## 画面を保存する。Forward+ の HDR 2D は線形なので、見た目どおりの色へ直す。
func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg(out.path_join(name + ".jpg"), 0.92)

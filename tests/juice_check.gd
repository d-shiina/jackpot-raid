extends Node
## 当たりの数字と文字（WinFx）の見た目の確認。大当たりの全画面演出は tests/celebration_look.tscn。作りものの結果を渡して、段階ごとに画面を撮る。結果のロジックは通らない。
## 使い方: godot --path . --resolution 1920x1080 res://tests/juice_check.tscn -- <スクリーンショットの出力先>

var _out := "/tmp/juice"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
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


func _result(symbol: StringName, lines: Array, dealt: int, grade: String, jackpot: bool) -> Dictionary:
	var wins: Array[Dictionary] = []
	var events: Array[Dictionary] = []
	for l: int in lines:
		wins.append({"symbol": symbol, "line": l})
		events.append({"type": &"damage_enemy", "amount": dealt / lines.size(), "blocked": 0, "symbol": symbol, "line": l})
	return {"wins": wins, "grade_percent": 100, "grade_name": grade, "line_bonus": 1, "jackpot": jackpot, "bonus": symbol if jackpot else &"",
			"player_events": events, "enemy_events": [] as Array[Dictionary]}


func _wait(seconds: float) -> void:
	# 演出はヒットストップで time_scale を変えるので、実時間で待つ
	await get_tree().create_timer(seconds, true, false, true).timeout


func _run(main: Node) -> void:
	await _wait(0.5)
	var fx: WinFx = main.win_fx
	fx.set_reach(true)
	await _wait(0.5)
	await _shot("01_reach")
	fx.on_result(_result(&"sword", [0], 9, "GOOD", false))
	await _wait(0.5)
	await _shot("02_hit")
	await _wait(1.5)
	fx.on_result(_result(&"bolt", [0, 3], 36, "PERFECT", false))
	await _wait(0.6)
	await _shot("03_big")
	await _wait(2.0)
	fx.on_result(_result(&"seven", [0], 80, "PERFECT", true))
	await _wait(0.5)
	await _shot("04_jackpot_count")
	await _wait(1.0)
	await _shot("05_jackpot_b")
	await _wait(3.5)
	await _shot("06_after")
	print("done  time_scale=%.2f" % Engine.time_scale)
	get_tree().quit(0)

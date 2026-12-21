extends Node
## RUSH 演出を通しで流す（動画の書き出し用）。突入 → 継続 4 種 → 段階 2〜5 → SECOND WIND → 復帰 → 終了。
## 実行: godot --path . --resolution 1280x720 --write-movie <出力.avi> --fixed-fps 24 res://tests/rush_movie.tscn


func _ready() -> void:
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false   # 1 戦だけの確認（ランの画面を出さない）
	main.seed_value = 20261221
	main.play_intro = false
	add_child(main)
	_run.call_deferred(main)


func _snap(chain: int, total: int, wind: int = 0) -> Dictionary:
	return {"active": true, "mode": 1, "rush_name": "SECOND WIND" if wind > 0 else "JACKPOT RUSH", "rank": 0, "continue_bp": 7000,
		"setting": 1, "chain": chain, "stock": 2, "stock_max": 5, "total_damage": total, "attack_percent": 200,
		"second_wind_available": true, "second_wind_left": wind}


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _run(main: Node) -> void:
	var world: RushWorldFx = main.rush_world
	var fx: RushFx = main.rush_fx
	await _wait(1.0)
	# 777 の確定（溜め → 衝撃 → 3 段 → 解放）から、RUSH 突入（溜め → 無音 → 衝撃 → 解決）へ
	main.win_fx.jackpot_brief = true
	main.win_fx._play_jackpot()
	await _wait(1.0)
	fx.on_changed(_snap(0, 0))
	world.play_entry(1)
	await _wait(3.5)
	if OS.get_cmdline_user_args().has("short"):
		get_tree().quit()
		return
	for i in 4:
		fx.on_changed(_snap(i + 1, (i + 1) * 40))
		world.play_continue(i + 1, false, i)
		if i == 3:
			world.set_stage(2, 0.8)
		await _wait(1.2)
	for step: Array in [[7, 3], [10, 4], [20, 5]]:
		fx.on_changed(_snap(step[0], step[0] * 45))
		world.set_stage(step[1], 0.8)
		world.play_continue(step[0], true)
		await _wait(3.0)
	world.set_stage(3, 0.5)
	await _wait(1.0)
	fx.on_changed(_snap(7, 315, 3))
	world.play_fade()
	await _wait(2.5)
	fx.on_changed(_snap(7, 315))
	world.play_revive(3)
	await _wait(2.5)
	fx.on_changed({})
	await _wait(2.0)
	get_tree().quit()

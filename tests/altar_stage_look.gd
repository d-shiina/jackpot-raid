extends Node
## 実際の戦闘画面での祭壇の確認。静止画を撮る。
## 使い方: godot --path . --fixed-fps 20 --resolution 1920x1080 res://tests/altar_stage_look.tscn -- <出力先> [idle,press,spin,stock,gain,shrine,thunder,blood,bastion,mix,awaken,push,dive,rush,gate,god,cel,kaisen] [sakai]

var main: Node
var out := "/tmp/altar"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var want := (args[1] if args.size() > 1 else "idle,press,spin,stock").split(",")
	if args.has("sakai"):
		PlayerCharacter3D.selected = 2
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.save_path = ""
	main.seed_value = 5
	add_child(main)
	await frames(16)
	var cab: Cabinet3D = main.stage.cabinet
	for w: String in want:
		match w:
			"idle":
				await shot("idle")
			"press":
				cab.pull_lever()
				for i in 6:
					await frames(1)
					await shot("press_%d" % i)
			"spin":
				if cab.machine.state == SlotMachine.State.IDLE:
					cab.pull_lever()
				await until(func() -> bool: return cab.machine.can_stop(0, cab.now_usec()))
				cab.press_stop(0)
				cab.engine.perfect(0)
				await frames(3)
				await shot("spin")
				for r in [1, 2]:
					cab.press_stop(r)
				await until(func() -> bool: return main.game.phase == SlotGame.Phase.PLAYER_READY)
			"stock":
				await frames(6)
				await shot("stock")
			"gain":
				main.game.free_spins += 2
				main._update_turn_ui()
				await frames(4)
				await shot("gain_a")
				await frames(10)
				await shot("gain_b")
			"awaken":
				cab.engine.play_awakening(cab.engine.looks[&"cabinet"].series)
				for i in 3:
					await frames(12)
					await shot("awaken_%d" % i)
			"push":
				cab.engine.core.set_push_prompt(true)
				await frames(14)
				await shot("push")
				cab.engine.core.set_push_prompt(false)
			"dive":
				main.presenter.director.dive()
				for i in 8:
					await frames(1)
					await shot("dive_%d" % i)
			"rush":
				for s in [1, 3, 5]:
					main.rush_world.set_stage(s, 0.0)
					main.rush_fx.on_changed({"active": true, "mode": 1, "rush_name": "JACKPOT RUSH", "rank": 0, "continue_bp": 7000, "setting": 1, "chain": 7, "stock": 2,
							"stock_max": 5, "total_damage": 312, "attack_percent": 200, "second_wind_available": true, "second_wind_left": 0})
					await frames(8)
					await shot("rush_%d" % s)
				main.rush_world.reset()
				main.rush_fx.reset()
			"gate", "god":
				# 上位 RUSH の変形（開いていく途中と、開ききった姿）
				var rank := 1 if w == "gate" else 2
				main.rush_world.domain = rank
				main.rush_world.set_stage(main.rush_world.stage_for(1, rank), 0.0)
				main.rush_fx.on_changed({"active": true, "mode": 1, "rush_name": ["天の門", "神域"][rank - 1], "rank": rank, "continue_bp": 7000, "setting": 1, "chain": 3, "stock": 2,
						"stock_max": 5, "total_damage": 312, "attack_percent": 200, "second_wind_available": true, "second_wind_left": 0})
				for i in 4:
					await frames(12)
					await shot("%s_%d" % [w, i])
				main.rush_world.reset()
				main.rush_fx.reset()
			"cel":
				var tier: StringName = CelebrationScore.TIERS[int(args[2]) if args.size() > 2 else 3]
				main.celebration.play(tier)
				main.celebration.set_paused(true)
				var s: CelebrationScore = main.celebration.score
				for i in 6:
					main.celebration.seek([s.release * 0.5, s.release * 0.95, s.release + 0.12, s.release + 0.7, lerpf(s.release, s.end, 0.5), lerpf(s.release, s.end, 0.9)][i])
					await frames(3)
					await shot("cel_%d" % i)
			_:
				var looks := {}
				for i in FateEngine3D.SLOTS.size():
					looks[FateEngine3D.SLOTS[i]] = {"series": StringName(w) if w != "mix" else AltarLib.SERIES[(i + 1) % 4], "tint": Color.WHITE}
				cab.engine.apply_looks(looks, &"")
				await frames(3)
				await shot("series_%s" % w)
	get_tree().quit()


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func until(cond: Callable) -> void:
	while not cond.call():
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

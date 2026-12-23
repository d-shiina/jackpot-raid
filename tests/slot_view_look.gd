extends Node
## 筐体の画面で、敵の全身がリールに隠れずに見えるかの確認。敵の組を続けて撮り、上の表示・リール・画面の端に掛かっていないかを数える。
## 使い方: godot --path . --fixed-fps 20 --resolution 960x540 res://tests/slot_view_look.tscn -- <出力先> [組/組/…]（組は敵の id を , で並べる。省くと全部）
const Pack := preload("res://tests/enemy_pack.gd")
const ALL := "mosslim/gear_rat/float_eye/moss_crab/lamp_wisp/scrap_golem/clock_bird/mimic/fate_warden/odds_eater/time_executor/mol/ordia/yoi_warden/gear_rat,mosslim/float_eye,clock_bird/gear_rat,gear_rat,lamp_wisp/moss_crab,mosslim,float_eye"

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/slot_view"
	DirAccess.make_dir_recursive_absolute(out)
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.seed_value = 5
	add_child(main)
	await _frames(3)
	main.game.set_character(CharacterKit.load_id(&"explorer"))   # 必殺技の札も出す
	main.game.start_run()
	main._on_character_changed(main.game.character_snapshot())
	var bad := 0
	for ids: String in (args[1] if args.size() > 1 else ALL).split("/"):
		var pack := Pack.make(ids.split(","))
		main.game.start_battle(pack.list[0], pack)
		main.presenter.reset()
		main.hud.sync(main.game.battle)
		main._update_turn_ui()
		await _frames(10)
		var field: BattleField3D = main.stage.field
		var screen := get_viewport().get_visible_rect().size
		var line := ""
		for i in field.count:
			var box := field.enemies[i].bounds()
			var r := Rect2()
			for k in 8:
				var at: Vector2 = main.stage.lcd.project(field.enemy_markers[i].global_transform * box.get_endpoint(k)) / screen
				r = Rect2(at, Vector2.ZERO) if k == 0 else r.expand(at)
			line += "  横 %.2f〜%.2f 縦 %.2f〜%.2f" % [r.position.x, r.end.x, r.position.y, r.end.y]
			if r.position.y < 0.14 or r.end.x > 1.0 or r.end.y > (0.71 if r.position.x > 0.66 else 0.51):
				bad += 1
				line += "（はみ出し）"
		print("%s  画角 %.1f%s" % [ids, rad_to_deg(atan(main.stage.lcd.camera().size * 0.5 / main.stage.lcd.camera().near) * 2.0), line])
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if RenderInfo.linear_canvas(get_viewport()):
			img.convert(Image.FORMAT_RGBAH)
			img.linear_to_srgb()
		img.convert(Image.FORMAT_RGB8)
		img.save_jpg("%s/%s.jpg" % [out, ids.replace(",", "_")], 0.9)
	print("slot_view_look: はみ出し %d" % bad)
	get_tree().quit(1 if bad > 0 else 0)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

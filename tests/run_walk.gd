extends Node
## ランを最後まで歩く確認（戦闘は勝ったことにして飛ばす）: マップ・報酬・ショップ・休憩・出来事・宝箱・ボス・幕の切り替え・踏破まで、
## 画面が実データで進むことを見る。各画面の最初の 1 枚を <出力先> に保存する。
## 実行: godot --path . --resolution 1920x1080 res://tests/run_walk.tscn -- <出力先>

var _out := "/tmp/runwalk"
var _fail := 0
var _seen := {}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.seed_value = 20261223
	main.play_intro = false
	main.show_title = false
	main.save_path = ""
	add_child(main)
	_run.call_deferred(main)


func _check(cond: bool, what: String) -> void:
	print("%s %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		_fail += 1


func _shot(name: String) -> void:
	if _seen.has(name):
		return
	_seen[name] = true
	for i in 2:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_png("%s/%s.png" % [_out, name])


func _run(main: Node) -> void:
	var game: SlotGame = main.game
	var run: RunState = main.run
	var ov: RunOverlay = main.run_overlay
	ov.map_instant = true
	await get_tree().process_frame
	var visits := {}
	var battles := 0
	var acts_seen := {}
	var want: Array[StringName] = [&"trial", &"workshop", &"event", &"shop", &"treasure", &"rest", &"elite", &"battle", &"boss"]
	for step in 600:
		if run.screen == RunState.Screen.RUN_WON or run.screen == RunState.Screen.RUN_LOST:
			break
		acts_seen[run.act] = true
		if not run.pending_reel_edit().is_empty():
			var op: StringName = run.pending_reel_edit().get("op", &"")
			await _shot("reel_pick_%s" % op)
			var done := false
			for idx in [3, 5, 8, 1]:
				ov._apply_edit(op, step % 3, idx)
				if run.pending_reel_edit().is_empty():
					done = true
					break
			if not done:
				run.cancel_reel_edit()
			visits["edit_" + String(op)] = int(visits.get("edit_" + String(op), 0)) + 1
			continue
		match run.screen:
			RunState.Screen.MAP:
				await _shot("map_act%d" % run.act)
				# まだ見ていない種類のマスを優先して選ぶ
				var next: Array = run.next_nodes()
				var pick := 0
				var best := 999
				for i in next.size():
					var score: int = int(visits.get(next[i].type, 0)) * 10 + want.find(next[i].type)
					if score < best:
						best = score
						pick = i
				visits[next[pick].type] = int(visits.get(next[pick].type, 0)) + 1
				if not ov.press_hotkey(pick):
					_check(false, "マップで選べない（%d 手目）" % step)
					break
			RunState.Screen.BATTLE:
				battles += 1
				await get_tree().process_frame
				if not _seen.has("battle_%s" % game.battle.enemy.tier):
					await get_tree().create_timer(0.5).timeout
				await _shot("battle_%s" % game.battle.enemy.tier)
				# 勝ったことにして飛ばす（戦闘そのものは run_check・play_check で確認する）
				game.battle.enemy_hp = 0
				game.battle.outcome = Battle.Outcome.WIN
				main._in_battle = false
				run.finish_battle(game)
			RunState.Screen.REWARD:
				await _shot("reward_%d" % mini(run.rewards().size(), 4))
				var took := false
				var list: Array = run.rewards()
				for i in list.size():
					if not list[i].get("taken", false):
						ov.press_hotkey(i)
						await get_tree().process_frame
						if ov._open_reward >= 0:
							await _shot("choice_%s" % list[i].kind)
							ov.press_hotkey(step % 3)
							if ov._open_reward >= 0:
								ov.press_hotkey(0)
						took = true
						break
				if not took:
					ov.press_enter()
			RunState.Screen.SHOP:
				await _shot("shop")
				if int(visits.get("bought", 0)) < 3 and ov.press_hotkey(int(visits.get("bought", 0))):
					visits["bought"] = int(visits.get("bought", 0)) + 1
					await _shot("shop_after_buy")
				else:
					visits["bought"] = 0
					ov.press_enter()
			RunState.Screen.REST:
				await _shot("rest")
				if not ov.press_hotkey(int(visits.get("rest", 0)) % 2) and not ov.press_hotkey(0):
					ov.press_enter()
			RunState.Screen.TRIAL:
				await _shot("trial")
				while not run.trial_view().done:
					run.record_trial_spin([0, 1, 0])
				ov.trial_screen.press_main()
			RunState.Screen.WORKSHOP:
				await _shot("workshop")
				if not ov.press_hotkey(int(visits.get("workshop", 0)) % 3):
					ov.press_hotkey(0)
			RunState.Screen.EVENT:
				var ev: Dictionary = run.event_view()
				if str(ev.get("result_text", "")) != "":
					await _shot("event_result")
					ov.press_enter()
				else:
					await _shot("event")
					if not ov.press_hotkey(0) and not ov.press_hotkey(1) and not ov.press_hotkey(2):
						ov.press_enter()
		await get_tree().process_frame
	print("     訪れたマス: %s　戦闘 %d 回　幕 %s　HP %d/%d　ゴールド %d　レリック %d" % [visits, battles, acts_seen.keys(), run.hp, run.max_hp, run.gold, run.relics().size()])
	_check(run.screen == RunState.Screen.RUN_WON or run.screen == RunState.Screen.RUN_LOST, "ランの終わりまで画面が進む")
	_check(acts_seen.size() >= 2 or run.screen == RunState.Screen.RUN_LOST, "ボスのあと次の幕へ進む")
	await _shot("end_%s" % ("won" if run.screen == RunState.Screen.RUN_WON else "lost"))
	for i in 3:
		print("     左中右リール: %d / %d / %d コマ" % [game.build.length(0), game.build.length(1), game.build.length(2)])
		break
	_check(ov.press_enter(), "終わりの画面から新しいランを始められる")
	ov.character_screen.confirm()
	await get_tree().process_frame
	# ボスの素材を持っていると、出発の準備（制作と持ち込み）を挟む
	if ov._prep:
		ov._depart(&"")
		await get_tree().process_frame
	_check(main.run.screen == RunState.Screen.REWARD and main.run.act == 1, "新しいランは第 1 幕の最初の装備選びから")
	print("%d 件の失敗" % _fail)
	get_tree().quit(_fail)

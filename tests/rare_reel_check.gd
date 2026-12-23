extends "res://tests/reel_edit_check.gd"
## レア改造の画面の確認: 報酬の一覧 → 整列 → 移植（2 段）→ 共鳴刻印 → 黄金化 → 賢者の瞳 → ショップ。
## 出力先を渡すと静止画も撮る。実行: godot --path . --resolution 1920x1080 res://tests/rare_reel_check.tscn -- [出力先] [接尾辞]


func _rare(run: RunState, op: StringName) -> void:
	run._pending_edit = run._rare_offer(op, &"")
	run._pending_edit["source"] = &"battle_reward"
	run.changed.emit()


func _ready_to_pick(scr: ReelEditScreen) -> bool:
	return await _until(func() -> bool: return not scr.suggestions.is_empty(), 90.0)


func _run(main: Node) -> void:
	var run: RunState = main.run
	var game: SlotGame = main.game
	var scr: ReelEditScreen = main.run_overlay.reel_screen
	run.skip_rewards()
	run.current_id = 3
	run._rewards = []
	run._offer_rare(100)
	run.screen = RunState.Screen.REWARD
	run.changed.emit()
	await _wait(0.3)
	_check(run.rewards().size() == 1, "レア改造の報酬が並ぶ")
	await _shot("rare_00_reward")
	run.screen = RunState.Screen.MAP
	run._rewards = []
	# 整列
	_rare(run, &"align")
	_check(await _ready_to_pick(scr), "整列の候補が出る")
	await _wait(0.5)
	await _shot("rare_01_align")
	var c: Dictionary = scr.suggestions[0]
	_check(scr.place(c) and scr.views[c.reel].fresh >= 0, "整列を置ける")
	scr.burst.stop()
	_check(await _until(func() -> bool: return not scr._buttons[&"confirm"].disabled or scr.session.check_state() == &"bad"), "検査が終わる")
	_check(scr.session.check_state() == &"ok", "整列した配列は使える %s" % [scr.session.problems()])
	await _shot("rare_02_align_placed")
	scr.confirm()
	_check(not scr.visible and run.pending_reel_edit().is_empty(), "整列を確定できる")
	# 移植: 抜くコマ → 入れる場所
	_rare(run, &"transplant")
	_check(await _ready_to_pick(scr) and scr._advisor.op == &"take", "まず抜くコマを選ぶ")
	await _wait(0.5)
	await _shot("rare_03_take")
	scr.place(scr.suggestions[0])
	_check(not scr._origin.is_empty() and not scr.session.is_changed(), "抜いただけでは下書きは変わらない")
	scr.undo()
	_check(scr._origin.is_empty(), "元に戻すで選び直せる")
	await _ready_to_pick(scr)
	scr.place(scr.suggestions[0])
	var from: int = scr._origin.from_reel
	_check(await _ready_to_pick(scr) and scr._advisor.op == &"transplant" and scr.suggestions.all(func(x: Dictionary) -> bool: return x.reel != from), "次に別のリールの場所を選ぶ")
	await _wait(0.5)
	await _shot("rare_04_transplant")
	_check(scr.place(scr.suggestions[0]) and scr.session.is_changed(), "移植を置ける")
	scr.burst.stop()
	scr.undo()
	scr.redo()
	_check(scr.session.is_changed() and scr._placed.has("changes"), "移植をやり直せる")
	await _until(func() -> bool: return scr.session.check_state() != &"checking")
	_check(scr.session.check_state() == &"ok", "移植した配列は使える %s" % [scr.session.problems()])
	scr.confirm()
	_check(run.pending_reel_edit().is_empty(), "移植を確定できる")
	# 共鳴刻印・黄金化
	for op: StringName in [&"engrave", &"gild"]:
		_rare(run, op)
		_check(await _ready_to_pick(scr), "%s の候補が出る" % op)
		if op == &"engrave":
			await _wait(0.4)
			await _shot("rare_05_engrave")
		scr.place(scr.suggestions[0])
		scr.burst.stop()
		await get_tree().process_frame
		await get_tree().process_frame
		scr.confirm()
		_check(run.pending_reel_edit().is_empty(), "%s を確定できる" % op)
	var golden := 0
	var sealed := 0
	for r in 3:
		for i in game.build.length(r):
			golden += int(game.build.cell_at(r, i).golden)
			sealed += int(game.build.cell_at(r, i).seal > 0)
	_check(golden == 1 and sealed == 3, "本物のリールに残る 黄金 %d 刻印 %d" % [golden, sealed])
	# 賢者の瞳（見るだけの画面でも、共鳴にできる場所が光る）
	run._gain_relic(&"sage_eye")
	game.battle_mods.resonance_sight = true
	for i in game.build.length(2):   # 同じ絵柄が 2 つだけ並ぶリールを用意する
		(game.build.reels[2][i] as ReelCell).symbol_id = &"heart" if i in [3, 4] else [&"shield", &"gem", &"bolt"][i % 3]
	main.run_overlay._viewing_reels = true
	main.run_overlay.refresh()
	for r in 3:
		for i in game.build.length(r):
			if game.build.cell_at(r, i).seal > 0:
				scr.views[r].scroll_to(i, true)
	await _wait(0.4)
	_check(scr.views.any(func(v: ReelStripView) -> bool: return not v.goal_slots.is_empty()), "賢者の瞳で場所が光る")
	await _shot("rare_06_sage")
	await _key(KEY_BACKSPACE)
	# ショップ
	run.current_id = 5
	run.gold = 500
	run.screen = RunState.Screen.SHOP
	run._make_shop()
	run.changed.emit()
	await _wait(0.6)
	_check(run.shop_items().any(func(x: Dictionary) -> bool: return x.get("rare", false)), "ショップにレア改造が並ぶ")
	await _shot("rare_07_shop")
	print("%s" % ("すべて通過" if _fail == 0 else "失敗 %d" % _fail))
	get_tree().quit(1 if _fail > 0 else 0)

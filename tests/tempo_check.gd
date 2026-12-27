extends Node
## 戦闘が終わってから、次の戦闘でレバーを引けるまでの時間と、必要な操作の回数を測る（D-133）。
## 選ぶ時間は 0（画面が受け付けたらすぐ押す）なので、演出と遷移だけの待ち時間になる。人が遊ぶ時間ではない。
## 実行: godot --headless --path . res://tests/tempo_check.tscn -- [戦闘の数]
## run_overlay.press_hotkey などの、以前の版にもある入口だけを使う（同じ台本で前後を比べられる）。

var main: Node
var game: SlotGame
var run: RunState
var ov: RunOverlay
var presses := 0


func _ready() -> void:
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.seed_value = 77
	main.show_title = false
	main.save_path = ""
	add_child(main)
	_run.call_deferred()


func _frame() -> void:
	await get_tree().process_frame


func _screen() -> String:
	return RunState.Screen.keys()[run.screen]


## いまの画面で、進むための操作を 1 つする。
func _act() -> bool:
	if not run.pending_reel_edit().is_empty():
		var d: AutoPlaceDialog = ov.place_dialog
		if d.visible:
			d.accept()
		else:
			run.cancel_reel_edit()
		return true
	match run.screen:
		RunState.Screen.MAP:
			# 戦闘のマスを優先し、無ければ先頭
			var next: Array = run.next_nodes()
			var pick := 0
			for i in next.size():
				if next[i].type in [&"battle", &"elite", &"boss"]:
					pick = i
			return ov.press_hotkey(pick)
		RunState.Screen.REWARD:
			var list: Array = run.rewards()
			if ov._open_reward >= 0:
				return ov.press_hotkey(0)
			for i in list.size():
				if not list[i].get("taken", false):
					return ov.press_hotkey(0 if list.size() == 1 else i)
			return ov.press_enter()
		RunState.Screen.BATTLE:
			return false
	run.leave()
	return true


func _run() -> void:
	game = main.game
	run = main.run
	ov = main.run_overlay
	var args := OS.get_cmdline_user_args()
	var count := int(args[0]) if args.size() > 0 else 12
	var rows := {}
	while run.screen != RunState.Screen.BATTLE:   # 最初の戦闘まで
		_act()
		await _frame()
	for n in count:
		var limit := Time.get_ticks_msec() + 30000
		while not (game.can_play() and not main.presenter.active and not main._intro_playing) and Time.get_ticks_msec() < limit:
			await _frame()
		var tier := String(game.battle.enemy.tier)
		run.hp = run.max_hp
		game.battle.player_hp = game.battle.player_max_hp
		for u in game.battle.units:
			u.hp = 0
		game.battle.enemy_hp = 0
		game.battle.outcome = Battle.Outcome.WIN
		var t0 := Time.get_ticks_msec()
		var at := {}
		var clicks := 0
		var others := 0
		var last := ""
		main._finish_run_battle(true)
		while main._in_battle:
			await _frame()
		at.result = Time.get_ticks_msec() - t0
		var idle := 0
		var skipped := 0   # 戦闘以外のマスにいた時間は数えない
		while not main._in_battle and Time.get_ticks_msec() - t0 < 60000:
			if run.screen in [RunState.Screen.RUN_WON, RunState.Screen.RUN_LOST]:
				break
			var s := _screen()
			if s != last and s not in ["REWARD", "MAP"]:
				others += 1
			last = s
			var walking: bool = ov._map.visible and ov._map._busy
			if not walking and _act() and s in ["REWARD", "MAP"]:
				clicks += 1
			await _frame()
		if not main._in_battle:
			break
		at.map = Time.get_ticks_msec() - t0
		while main._intro_playing or not game.can_play() or main.presenter.active:
			await _frame()
		at.ready = Time.get_ticks_msec() - t0
		if others == 0:
			if not rows.has(tier):
				rows[tier] = []
			rows[tier].append([at.result, at.map, at.ready, clicks])
		print("%d %s 結果 %d 次の戦闘へ %d レバー %d ms　操作 %d　別のマス %d" % [n, tier, at.result, at.map, at.ready, clicks, others])
	for t: String in rows:
		var sum := [0, 0, 0, 0]
		for r: Array in rows[t]:
			for i in 4:
				sum[i] += int(r[i])
		var c: int = rows[t].size()
		print("平均 %s（%d 回）: 結果まで %.2f 秒、次の戦闘まで %.2f 秒、レバーまで %.2f 秒、操作 %.1f 回" % [t, c, sum[0] / 1000.0 / c, sum[1] / 1000.0 / c, sum[2] / 1000.0 / c, float(sum[3]) / c])
	get_tree().quit()

extends "res://tests/release_look.gd"
## 狙い撃ち（PERFECT で止めたのに役が揃わなかった回転の効果）の静止画と、札・待ち時間の確認。
## 使い方: godot --path . --resolution 1920x1080 res://tests/snipe_look.tscn -- <出力先>


func _run(main: Node) -> void:
	var game: SlotGame = main.game
	var cab: Cabinet3D = main.stage.cabinet
	main.marking.toggle(&"sword")
	await _wait(0.4)
	var seen := {}
	var bad := 0
	for n in 12:
		while not game.can_play():
			await _wait(0.1)
		var got := [{}]
		var on_res := func(r: Dictionary) -> void: got[0] = r
		game.turn_resolved.connect(on_res)
		cab.forced_slip = 0   # 引き込みを止めて、早い・遅いのままの位置で止める（段がずれて揃わない）
		cab.pull_lever()
		await _wait(0.9)
		# 早い・遅いを混ぜる（揃わない ALL PERFECT を作る）。偶数回は 1 本だけ外す
		var offs := [350, -350, 350] if n % 2 == 1 else [350, -350, 2600]
		for r in 3:
			await _stop(main, r, offs[r])
		while got[0].is_empty():
			await get_tree().process_frame
		game.turn_resolved.disconnect(on_res)
		var s: Dictionary = got[0].snipe
		print("spin ", n, " ", got[0].reel_grades, " wins ", got[0].wins.map(func(w: Dictionary) -> StringName: return w.symbol), " snipe ", s)
		if s.is_empty() or seen.has(s.full):
			continue
		seen[s.full] = true
		for k in 3:
			await _wait(0.25)
			await _shot("snipe_%s_%d" % ["full" if s.full else "half", k])
		if not (main.stage.stock_panel.entries[-1].action as SpinAction).title().contains("狙い撃ち"):
			bad += 1
			printerr("FAIL: 札の見出し")
		if seen.size() == 2:
			break
	if seen.size() < 2:
		bad += 1
		printerr("FAIL: 2 種類の狙い撃ちが出なかった")
	print("snipe_look: %d failed" % bad)
	get_tree().quit(1 if bad > 0 else 0)

extends Node
## リールの窓の構造（上から 0.5・1・1・1・0.5 コマ）を、実際のカメラから見た画面の座標で確かめる。
## 描画はいらない: godot --headless --path . res://tests/reel_window_check.tscn

var failed := 0


func _ready() -> void:
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.save_path = ""
	add_child(main)
	for i in 20:
		await get_tree().process_frame
	var cab: Cabinet3D = main.stage.cabinet
	var cam: Camera3D = main.stage.camera
	var rise := cab.position.y
	for r in SlotMachine.REEL_COUNT:
		var view := cab.reel_views[r]
		var x := (r - 1) * Cabinet3D.LCD_PITCH
		var top := cam.unproject_position(cab.to_global(Vector3(x, Cabinet3D.LCD_Y + Cabinet3D.LCD_WINDOW.y, Cabinet3D.LCD_Z))).y
		var bottom := cam.unproject_position(cab.to_global(Vector3(x, Cabinet3D.LCD_Y - Cabinet3D.LCD_WINDOW.y, Cabinet3D.LCD_Z))).y
		var h := bottom - top
		var at := func(k: float) -> float: return (cam.unproject_position(view.to_global(_on(view, k))).y - top) / h
		check(absf(at.call(0.0) - 0.5) < 0.01, "リール %d: 中段の中心が窓の中央（%.3f）" % [r, at.call(0.0)])
		check(absf(at.call(-2.0)) < 0.015, "リール %d: 上の半コマは中央で切れる（%.3f）" % [r, at.call(-2.0)])
		check(absf(at.call(2.0) - 1.0) < 0.015, "リール %d: 下の半コマは中央で切れる（%.3f）" % [r, at.call(2.0)])
		check(absf(at.call(-1.5) - (1.0 - at.call(1.5))) < 0.01, "リール %d: 上下の半コマの高さが同じ（%.3f / %.3f）" % [r, at.call(-1.5), 1.0 - at.call(1.5)])
		# 判定する 3 段の位置と、描いている 3 段の位置が一致する
		for row in [-1, 0, 1]:
			var judged := cam.unproject_position(cab.cell_position(r, row)).y
			check(absf((judged - top) / h - at.call(float(row))) < 0.002, "リール %d: 段 %d の表示と判定の位置が同じ" % [r, row])
	# 役の判定に使うのは 3 段だけ。半コマはその隣の実際の配列
	var rows: Array = cab.machine.visible_symbols()
	for r in rows.size():
		check((rows[r] as Array).size() == 3, "リール %d: 判定する段は 3 つ" % r)
		for row in [-1, 0, 1]:
			check(rows[r][row + 1] == cab.config.strips[r].symbol_at(cab.strip_index_at(r, row)), "リール %d: 段 %d の絵柄が配列と同じ" % [r, row])
	for line: Payline in cab.config.paylines:
		for row in line.rows:
			check(row >= -1 and row <= 1, "有効ラインは中央の 3 段だけ")
	print("結果: ", "合格" if failed == 0 else "失敗 %d" % failed, "（筐体の高さ %.2f）" % rise)
	get_tree().quit(0 if failed == 0 else 1)


## 中段から下へ k コマの面の上の点（リールの座標）。
func _on(view: Reel3D, k: float) -> Vector3:
	var a := -k * view.koma_angle()
	return Vector3(0.0, view.radius * sin(a), view.radius * cos(a))


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
	print("  OK  " if ok else "  NG  ", what)

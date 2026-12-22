extends Node
## 絵柄マーキングの画面側の自動確認（実際のマウス・キー・ゲームパッドの入力で操作する）。
## 使い方: godot --path . --resolution 1920x1080 res://tests/marking_check.tscn（要ディスプレイ。クリック位置を画面座標で送るので基準解像度で）

var _fail := 0


func _ready() -> void:
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.seed_value = 20261221
	main.play_intro = false
	add_child(main)
	if "fast" in OS.get_cmdline_user_args():
		FastRender.apply(main)   # 3D を粗く描いて速くする（進行だけの確認）
	_run.call_deferred(main)


func _check(cond: bool, what: String) -> void:
	print(("ok   " if cond else "FAIL ") + what)
	if not cond:
		_fail += 1


func _send(ev: InputEvent) -> void:
	for pressed in [true, false]:
		ev = ev.duplicate()
		ev.set("pressed", pressed)
		Input.parse_input_event(ev)
		await get_tree().process_frame
	await get_tree().process_frame


func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	await _send(ev)


func _pad(button: JoyButton) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	await _send(ev)


func _move(pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	Input.parse_input_event(ev)
	await get_tree().process_frame
	await get_tree().process_frame


func _click(pos: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	await _move(pos)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.position = pos
	ev.global_position = pos
	await _send(ev)


## 帯のテクスチャで、強調の対象になっている位置の絵柄。
func _marked_ok(view: Reel3D, symbols: Array[StringName]) -> bool:
	for i in view.strip.length():
		if (view._strip_image.get_pixel(i, 0).a > 0.5) != symbols.has(view.strip.symbols[i]):
			return false
	return true


func _run(main: Node) -> void:
	var cab: Cabinet3D = main.stage.cabinet
	var bar: MarkingBar = main.marking_bar
	var marking: SymbolMarking = main.marking
	var m := cab.machine
	await get_tree().create_timer(0.6).timeout
	var at := {}
	for i in bar.icons:
		at[i.symbol] = i.get_global_rect().get_center()
	_check(bar.mode == MarkingBar.Mode.EDITABLE and bar.icons.size() == 11 and marking.is_empty(), "リールにある 11 種類が並び、初期状態は未指定")
	var screen := get_viewport().get_visible_rect()
	_check(screen.encloses(bar.get_global_rect()), "一覧が画面に収まる")
	await _move(at[&"sword"])
	_check(bar.tooltip.visible and bar.tooltip._name.text == "剣", "ホバーで説明が出る")
	_check(bar.tooltip.get_global_rect().position.y > 765.0, "説明がリール窓に重ならない（上端 %.0f）" % bar.tooltip.get_global_rect().position.y)
	await _click(at[&"sword"])
	_check(marking.has_mark(&"sword") and m.state == SlotMachine.State.IDLE, "左クリックで指定（レバーは引かれない）")
	await get_tree().process_frame
	_check(cab.reel_views.all(func(v: Reel3D) -> bool: return _marked_ok(v, [&"sword"] as Array[StringName])), "3 本すべてで、剣の全位置だけが対象になる")
	await _click(at[&"seven"])
	_check(marking.has_mark(&"seven") and not marking.has_mark(&"sword"), "別の絵柄で切り替わる")
	await _click(at[&"seven"])
	_check(marking.is_empty(), "再クリックで解除")
	await _click(at[&"bar"])
	await _click(at[&"gem"], MOUSE_BUTTON_RIGHT)
	_check(marking.is_empty(), "右クリックで解除")
	await _move(Vector2(960, 300))
	_check(not bar.tooltip.visible, "離れると説明が消える")
	# キーボード・ゲームパッド
	await _key(KEY_RIGHT)
	await _key(KEY_RIGHT)
	await _key(KEY_UP)
	_check(marking.has_mark(bar.icons[1].symbol) and m.state == SlotMachine.State.IDLE, "← → と ↑ で指定")
	await _key(KEY_DOWN)
	_check(marking.is_empty(), "↓ で解除")
	await _pad(JOY_BUTTON_DPAD_LEFT)
	await _pad(JOY_BUTTON_DPAD_UP)
	_check(marking.has_mark(bar.icons[0].symbol), "十字キーで指定")
	# リール改造で絵柄が消える
	await _click(at[&"skull"])
	var strips := []
	for s in cab.config.strips:
		strips.append(s.symbols.map(func(x: StringName) -> StringName: return &"sword" if x == &"skull" else x))
	var before := cab.config.strips.map(func(s: ReelStrip) -> Array: return s.symbols.duplicate())
	_set_strips(main, strips)
	_check(marking.is_empty() and bar.icons.size() == 10, "対象が消えたら自動で解除し、一覧からも消える")
	_set_strips(main, before)
	_check(bar.icons.size() == 11, "戻すと一覧にも戻る")
	await get_tree().process_frame
	# 回転中
	await _click(at[&"seven"])
	await _key(KEY_SPACE)
	_check(m.state != SlotMachine.State.IDLE, "一覧を触ったあとも SPACE でレバーオン")
	await get_tree().create_timer(1.0).timeout
	_check(bar.mode == MarkingBar.Mode.LOCKED and not bar.tooltip.visible, "回転中は一覧が固定され、説明も出ない")
	for i in bar.icons:   # 停止ボタンの当たり判定に重なるアイコンも含めて、全部押してみる
		await _click(at[i.symbol])
	await _key(KEY_UP)
	await _key(KEY_DOWN)
	_check(marking.has_mark(&"seven") and m.reels.all(func(r: ReelModel) -> bool: return r.state == ReelModel.State.RUNNING), "回転中のクリックとキーでは変わらず、リールも止まらない")
	_check(cab.reel_views.all(func(v: Reel3D) -> bool: return _marked_ok(v, [&"seven"] as Array[StringName]) and v._mark_mix == 1.0), "回転中も表示を維持")
	await _key(KEY_J)
	await _key(KEY_K)
	await _key(KEY_L)
	await get_tree().create_timer(0.6).timeout
	_check(m.state == SlotMachine.State.IDLE and marking.has_mark(&"seven"), "J / K / L で止まり、指定は残る")
	for i in 100:
		if bar.mode == MarkingBar.Mode.EDITABLE:
			break
		await get_tree().create_timer(0.1).timeout
	await _click(at[&"heart"])
	_check(marking.has_mark(&"heart"), "全停止のあとは変更できる")
	get_tree().quit(_fail)


## リール構成を差し替えて、画面に知らせる（改造の確定と同じ経路）。
func _set_strips(main: Node, strips: Array) -> void:
	var g: SlotGame = main.game
	for r in 3:
		for i in g.build.length(r):
			(g.build.reels[r][i] as ReelCell).symbol_id = strips[r][i]
	g.machine.config = ReelBuildEditor.new(g.build_rules, g.rules, g.base_config).config_of(g.build)
	g.machine.rebuild_reels()
	g.reel_build_changed.emit(g.build)

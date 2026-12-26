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
## 通常の絵柄を狙っているときは、代わりになるワイルドも光る（D-128）。
func _marked_ok(view: Reel3D, symbols: Array[StringName]) -> bool:
	if symbols.any(func(s: StringName) -> bool: return not s in [&"bar", &"seven", &"rainbow_seven", &"blank"]):
		symbols = symbols + ([&"wild"] as Array[StringName])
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
	if "rush" in OS.get_cmdline_user_args():   # RUSH とパッドの分だけ
		await _rush_checks(main, at)
		get_tree().quit(_fail)
		return
	_check(bar.mode == MarkingBar.Mode.EDITABLE and bar.icons.size() == 11 and marking.is_empty(), "リールにある 11 種類が並び、初期状態は未指定")
	var screen := get_viewport().get_visible_rect()
	_check(screen.encloses(bar.get_global_rect()), "一覧が画面に収まる")
	await _move(at[&"sword"])
	_check(bar.tooltip.visible and bar.tooltip._name.text == "剣", "ホバーで説明が出る")
	_check(bar.tooltip.get_global_rect().position.y > 765.0, "説明がリール窓に重ならない（上端 %.0f）" % bar.tooltip.get_global_rect().position.y)
	await _click(at[&"sword"])
	_check(marking.has_mark(&"sword") and m.state == SlotMachine.State.IDLE, "左クリックで指定（レバーは引かれない）")
	await get_tree().process_frame
	_check(cab.reel_views.all(func(v: Reel3D) -> bool: return _marked_ok(v, [&"sword"] as Array[StringName])), "3 本すべてで、剣とワイルドの全位置だけが対象になる")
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
	await _spinning_checks(main, at)
	get_tree().quit(_fail)


func _running(m: SlotMachine) -> bool:
	return m.reels.all(func(r: ReelModel) -> bool: return r.state == ReelModel.State.RUNNING)


## 次の回転を始められるまで待つ。戦闘の見せ場は飛ばす。
func _wait_turn(main: Node) -> void:
	var m: SlotMachine = main.stage.cabinet.machine
	for i in 1200:
		if main.game.can_play() and main.marking_bar.mode == MarkingBar.Mode.EDITABLE and m.state == SlotMachine.State.IDLE and main._can_pull_lever():
			break
		main.game.battle.enemy_hp = main.game.battle.enemy_max_hp   # 確認の途中で戦闘が終わらないように
		main.game.battle.player_hp = main.game.battle.player_max_hp
		if i % 100 == 99:
			print("     待ち: 段階 %s、回転 %s、演出 %s、離し待ち %s、一覧 %s" % [main.game.phase, main.game.can_play(), main.presenter.active, main._need_release, main.marking_bar.mode])
		if main.presenter.active:
			main.presenter.skip()
		await get_tree().create_timer(0.1).timeout


## SPACE（または button）で回し、停止を受け付けるまで待つ。
func _start(main: Node, button: JoyButton = JOY_BUTTON_INVALID) -> void:
	var m: SlotMachine = main.stage.cabinet.machine
	await _wait_turn(main)
	if button == JOY_BUTTON_INVALID:
		await _key(KEY_SPACE)
	else:
		await _pad(button)
	for i in 100:
		if m.state == SlotMachine.State.READY:
			break
		await get_tree().create_timer(0.05).timeout


func _finish(m: SlotMachine) -> void:
	for code: Key in [KEY_J, KEY_K, KEY_L]:
		await _key(code)
	for i in 100:
		if m.state == SlotMachine.State.IDLE:
			return
		await get_tree().create_timer(0.05).timeout


func _spinning_checks(main: Node, at: Dictionary) -> void:
	var cab: Cabinet3D = main.stage.cabinet
	var bar: MarkingBar = main.marking_bar
	var marking: SymbolMarking = main.marking
	var game: SlotGame = main.game
	var m := cab.machine
	var aims := []
	game.reel_aimed.connect(func(a: Dictionary) -> void: aims.append(a.duplicate()))
	# 通常時
	await _click(at[&"seven"])
	await _start(main)
	_check(_running(m) and bar.mode == MarkingBar.Mode.EDITABLE, "通常時: 回転中も一覧を操作できる")
	var clicked := 0
	for i in bar.icons:   # 停止結晶の当たり判定の近くも含めて、全部押してみる
		await _click(at[i.symbol])
		clicked += 1 if marking.symbols_for(0) == ([i.symbol] as Array[StringName]) or i.symbol == &"seven" else 0
	_check(clicked == bar.icons.size() and _running(m), "通常時: クリックで替えられて、リールは止まらない")
	_check(not bar.tooltip.visible, "回転中は説明を出さない（リールと停止結晶をふさがない）")
	var r := bar.get_global_rect()
	for x in 9:
		for y: float in [-12.0, r.size.y * 0.5, r.size.y + 12.0]:
			await _click(r.position + Vector2(lerpf(-14.0, r.size.x + 14.0, x / 8.0), y))
	_check(_running(m), "一覧のすき間とまわりを外してクリックしても止まらない")
	marking.clear()
	await _click(at[&"bar"])
	await _click(at[&"bar"], MOUSE_BUTTON_RIGHT)
	_check(marking.is_empty() and _running(m), "通常時: 右クリックで解除できる")
	await _key(KEY_X)
	await _key(KEY_X)
	await _key(KEY_S)
	_check(marking.has_mark(bar.icons[1].symbol) and _running(m), "通常時: Z・X・S で替えられる")
	await _key(KEY_LEFT)
	await _key(KEY_UP)
	_check(marking.has_mark(bar.icons[0].symbol) and _running(m), "通常時: ← と ↑ で替えられる")
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	await _pad(JOY_BUTTON_DPAD_UP)
	_check(marking.has_mark(bar.icons[1].symbol) and _running(m), "通常時: 十字キーで替えられる")
	await get_tree().process_frame
	_check(cab.reel_views.all(func(v: Reel3D) -> bool: return _marked_ok(v, [bar.icons[1].symbol] as Array[StringName])), "回転中に替えた絵柄が 3 本に付く")
	await _finish(m)
	_check(m.state == SlotMachine.State.IDLE and marking.has_mark(bar.icons[1].symbol), "J / K / L で止まり、替えた指定が残る")
	# 狙え
	await _click(at[&"sword"])
	game.bonus_flag = &"bar"
	game.announcer.announced = true
	await _start(main)
	await get_tree().process_frame
	_check(marking.is_auto() and cab.reel_views.all(func(v: Reel3D) -> bool: return _marked_ok(v, [&"bar"] as Array[StringName])), "狙え: BAR が自動で付く")
	_check(main.aim_callout.is_showing() and main.aim_callout.symbol == &"bar", "狙え: 絵柄と文字の表示が出る")
	_check(game.aim_target == &"sword", "狙え: 評価の基準は元の刻印のまま")
	await _click(at[&"seven"])
	_check(marking.has_mark(&"seven") and game.aim_target == &"seven" and _running(m), "狙え: 自分で替えられる")
	await _finish(m)
	_check(marking.symbols_for(0) == ([&"sword"] as Array[StringName]) and game.aim_target == &"sword", "狙え: 全停止で元の剣へ戻る")
	_check(not main.aim_callout.is_showing(), "狙え: 全停止で表示が消える")
	FxSettings.auto_mark = false
	game.bonus_flag = &"bar"
	game.announcer.announced = true
	await _start(main)
	_check(not marking.is_auto() and marking.has_mark(&"sword"), "設定が OFF なら自動で付かない")
	await _finish(m)
	FxSettings.auto_mark = true
	# 複数リール停止済み
	game.bonus_flag = &""
	game.announcer.announced = false
	await _start(main)
	aims.clear()
	await _key(KEY_J)
	await _key(KEY_K)
	await get_tree().create_timer(0.5).timeout
	var before := str(aims)
	var idx := [m.reels[0].stopped_index(), m.reels[1].stopped_index()]
	await _click(at[&"gem"])
	_check(marking.has_mark(&"gem") and m.reels[2].state == ReelModel.State.RUNNING, "2 本停止済み: 替えられて、残りは回り続ける")
	_check(aims.size() == 2 and str(aims) == before and idx == [m.reels[0].stopped_index(), m.reels[1].stopped_index()], "2 本停止済み: 止まったリールの評価と位置はそのまま")
	await _key(KEY_L)
	_check(aims.size() == 3 and aims[2].aim_symbol == aims[0].aim_symbol, "2 本停止済み: 3 本目の評価の基準も変わらない")
	await get_tree().create_timer(0.6).timeout
	await _rush_checks(main, at)


## RUSH 中と、ゲームパッドだけの 1 回転。
func _rush_checks(main: Node, at: Dictionary) -> void:
	var m: SlotMachine = main.stage.cabinet.machine
	var marking: SymbolMarking = main.marking
	var game: SlotGame = main.game
	await _wait_turn(main)
	game.rush_phase.begin([0])
	game.rush.enter(0, &"debug")
	await _start(main)
	_check(game.rush.is_active() and _running(m), "RUSH 中: 回転が始まる")
	await _click(at[&"bolt"])
	_check(marking.has_mark(&"bolt") and _running(m), "RUSH 中: クリックで替えられて、止まらない")
	await _finish(m)
	# ゲームパッドだけで 1 回転
	await _start(main, JOY_BUTTON_RIGHT_SHOULDER)
	_check(_running(m), "パッド: RB で回る")
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	await _pad(JOY_BUTTON_DPAD_UP)
	_check(not marking.has_mark(&"bolt") and _running(m), "パッド: 十字キーで替えても止まらない")
	for i in 3:
		await _pad([JOY_BUTTON_X, JOY_BUTTON_A, JOY_BUTTON_B][i])
		_check(m.reels[i].state != ReelModel.State.RUNNING, "パッド: %s で %d 本目が止まる" % ["XAB"[i], i + 1])


## リール構成を差し替えて、画面に知らせる（改造の確定と同じ経路）。
func _set_strips(main: Node, strips: Array) -> void:
	var g: SlotGame = main.game
	for r in 3:
		for i in g.build.length(r):
			(g.build.reels[r][i] as ReelCell).symbol_id = strips[r][i]
	g.machine.config = ReelBuildEditor.new(g.build_rules, g.rules, g.base_config).config_of(g.build)
	g.machine.rebuild_reels()
	g.reel_build_changed.emit(g.build)

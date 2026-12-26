extends Node
## 図柄の進化・3 スピンの組み合わせの案内・真覚醒の見え方の静止画と、案内が計算と合うかの確認。
## 使い方: godot --path . --fixed-fps 12 --resolution 1920x1080 res://tests/evolution_look.tscn -- <出力先> [guide,edit,finisher,awaken] [シリーズの id …] [sakai]   （--headless なら確認だけ）

var main: Node
var _out := ""
var _fail := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var what: PackedStringArray = ["guide", "edit", "finisher", "awaken"]
	if args.size() > 0:
		_out = args[0]
		DirAccess.make_dir_recursive_absolute(_out)
	if args.size() > 1:
		what = args[1].split(",")
	if args.has("sakai"):
		PlayerCharacter3D.selected = 2
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.save_path = ""
	main.seed_value = 5
	add_child(main)
	await _wait(1.0)
	for w in what:
		await call("_" + w)
	print("%d failed" % _fail)
	get_tree().quit(1 if _fail > 0 else 0)


func _check(cond: bool, text: String) -> void:
	print("%s %s" % ["ok  " if cond else "FAIL", text])
	_fail += int(not cond)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func _shot(name: String) -> void:
	if _out == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("%s/%s.jpg" % [_out, name], 0.92)


## 役が 1 ライン成立した行動。
func _action(role: StringName, symbol: StringName = &"") -> SpinAction:
	var g: SlotGame = main.game
	var a := SpinAction.new()
	a.line_multipliers = PackedInt32Array([1, 1, 1, 1, 1])
	a.bolt_count = 3
	a.grades = [1, 1, 1]
	if role != &"":
		a.wins = [{"line": 0, "symbol": role}] as Array[Dictionary]
		var eff := SymbolEffects.cell_effect(ReelCell.make(1, symbol if symbol != &"" else role), g.catalog, 25)
		a.line_mods = [SymbolEffects.line_mods([eff])]
		a.triggers = [{"cell": 1, "effect": eff, "symbol": role, "lines": [0]}]
	return a


func _stock(role: StringName, symbol: StringName = &"") -> void:
	var g: SlotGame = main.game
	var a := _action(role, symbol)
	g.stock.add(a)
	g.spins_left -= 1
	main.presenter.on_spin_stocked({"action": a, "player_events": g.stock.preview_action(g.battle, a)})
	main._update_turn_ui()


func _guide() -> void:
	var panel: StockPanel = main.stage.stock_panel
	_check(panel.hinted_roles().is_empty(), "最初は案内を出さない")
	_stock(&"shield")
	await _wait(0.6)
	_check(not panel.hinted_roles().is_empty(), "1 回目のあと、狙いの印が出る（%s）" % str(panel.hinted_roles().keys()))
	await _shot("guide_1")
	_stock(&"shield")
	await _wait(0.6)
	_check(panel.hinted_roles().has(&"sword"), "盾 → 盾 のあとは攻撃役に印")
	await _shot("guide_2")


func _edit() -> void:
	var g: SlotGame = main.game
	for r in 2:
		for i in g.build.length(r):
			var c := g.build.cell_at(r, i)
			if c.symbol_id == &"sword":
				c.symbol_id = &"twin_blade" if r == 0 else &"chase_blade"
			elif c.symbol_id == &"bolt":
				c.symbol_id = &"storm_core"
	g.reel_build_changed.emit(g.build)
	await _wait(0.6)
	await _shot("reel")


## 締めの一撃と真覚醒の一撃: 表示の HP が計算と合うか、静止画の見え方。
func _finisher() -> void:
	await _play_turn([[&"shield", &"bastion_shield"], [&"shield", &""], [&"sword", &"chase_blade"]], "finisher")


func _awaken() -> void:
	var only := Array(OS.get_cmdline_user_args().slice(2)).filter(func(a: String) -> bool: return a != "sakai")
	for id: String in only if not only.is_empty() else ["thunder_legacy", "blood_pact", "maw_feast", "orrery_core", "kaisen_don"]:
		var st: AwakenStyleData = load("res://data/equipment/sets/%s.tres" % id).style
		main.game.battle.awaken = AwakenStyleData.pack(st, null, &"")
		main.game.battle.awaken_gauge = st.cap
		main._update_turn_ui()
		await _play_turn([[&"sword", &""], [&"bolt", &"storm_core"], [&"skull", &""]], "awaken_" + id)
		_check(main.game.battle.awaken_bursts > 0, id + "　一撃が出た")
		main.game.battle.awaken_bursts = 0


## 3 回ぶんの行動を貯め、戦闘を最後まで見る。着弾の前後を撮る。
func _play_turn(rolls: Array, name: String) -> void:
	var g: SlotGame = main.game
	for u in g.battle.units:   # 途中で決着しないように
		u.max_hp = 4000
		u.hp = 4000
	g.battle.player_max_hp = 500
	g.battle.player_hp = 400
	main.presenter.sync()
	main.hud.sync(g.battle)
	for r: Array in rolls:
		_stock(r[0], r[1])
	await _shot(name + "_stock")
	var shown := [[]]
	main.presenter.before_sync = func(where: String) -> void:
		if where == "自分たちの番":
			shown[0] = [main.presenter._hp.duplicate(), g.battle.units.map(func(u: EnemyUnit) -> int: return u.hp), main.presenter._player_hp, g.battle.player_hp]
	g.spins_left = 0
	g._start_player_battle()
	var n := 0
	var t := Time.get_ticks_msec()
	while (shown[0] as Array).is_empty() and Time.get_ticks_msec() - t < 240000:
		await get_tree().process_frame
		# 撮らない間は描かない（--fixed-fps が前提。GPU の粒を撮るところでは必ず描く）
		RenderingServer.render_loop_enabled = main.presenter.finishers.busy or _out == ""
		if main.presenter.finishers.busy:
			n += 1
			if n % 2 == 1 and n < 40:
				await _shot("%s_%02d" % [name, n])
	RenderingServer.render_loop_enabled = true
	var s: Array = shown[0]
	_check(not s.is_empty() and s[0] == s[1] and s[2] == s[3], "%s　表示の HP が計算と合う %s" % [name, str(s)])
	t = Time.get_ticks_msec()
	while g.phase != SlotGame.Phase.PLAYER_READY and Time.get_ticks_msec() - t < 60000:
		await get_tree().process_frame
	_check(g.phase == SlotGame.Phase.PLAYER_READY, name + "　次のターンへ戻る")

extends Node
## デバッグルームの自動確認（画面なしで動く）。指定したとおりになるか、終わったあと本番の状態へ戻るか、正式版で開けないか。
## 使い方: godot --headless --path . res://tests/debug_room_check.tscn
##   ボスの登場と段階の変化を撮る: 出力先のあとに boss [敵の id]
##   画面を撮る: godot --path . --fixed-fps 12 --resolution 1920x1080 res://tests/debug_room_check.tscn -- <出力先>

var room: DebugRoom
var _fails := 0
var _count := 0
var _out := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else ""
	if _out != "":
		DirAccess.make_dir_recursive_absolute(_out)
	room = (load("res://scenes/debug_room.tscn") as PackedScene).instantiate()
	add_child(room)
	await _frames(4)
	if _out != "":
		if args.has("boss"):
			await _look_boss(args[2] if args.size() > 2 else "mol")
		else:
			await _look()
		get_tree().quit()
		return
	await _battle()
	await _slot()
	await _views()
	await _boss_intro()
	await _locked()
	print("debug_room_check: %d checks, %d failed" % [_count, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _battle() -> void:
	var g := room.game
	room.lineup = [{"id": &"mol", "mutations": []}, {"id": &"gear_rat", "mutations": [&"iron"]}]
	room.party_size = 4
	room.start_battle()
	await _frames(3)
	_ok(g.battle.units.size() == 2 and g.battle.units[0].data.id == &"mol", "選んだ編成で始まる")
	_ok(g.battle.units[1].barrier > 0, "変異（鉄壁）が効いている")
	_ok(g.party != null and g.party.size() == 4, "4 人で始まる")
	_ok(room.set_enemy_hp(0, 80) and g.battle.units[0].hp == g.battle.units[0].max_hp * 80 / 100, "敵の HP を変えられる")
	_ok(room.presenter._hp[0] == g.battle.units[0].hp, "見せている HP も変わる")
	_ok(room.next_phase(0) and g.battle.units[0].phase == 1, "ボスを第 2 形態へ移せる")
	_ok(room.add_status(false, 0, &"poison") and g.battle.units[0].statuses.has(&"poison"), "敵に状態異常を付けられる")
	_ok(room.add_status(true, 0, &"burn") and g.battle.player_status.has(&"burn"), "自分に状態異常を付けられる")
	_ok(room.break_enemy(0) and g.battle.units[0].broken > 0, "ブレイクさせられる")
	_ok(not room.break_enemy(0), "ブレイク中は重ねられない")
	room.party_size = 1
	room.lineup = [{"id": &"fate_warden", "mutations": []}]
	room.start_battle()
	await _frames(3)
	_ok(g.party == null and g.battle.units.size() == 1, "1 人・1 体へ戻せる")
	_ok(room.break_part(0) and g.battle.units[0].phase == 1, "番人の盾を壊すと次の段階になる")
	# 同じ種・同じ役なら、同じ結果
	var ends := []
	for k in 2:
		room.set_seed(77)
		await _frames(2)
		_ok(room.play_roles([&"sword", &"bolt", &"shield"], 1), "3 回分の役で戦闘へ進む")
		_ok(g.phase != SlotGame.Phase.PLAYER_READY and not room.set_enemy_hp(0, 10), "演出の間は状態を変えられない")
		await _turn_end()
		ends.append([g.battle.units[0].hp, g.battle.player_hp, g.battle.player_block, g.battle.turn])
	_ok(ends[0] == ends[1], "同じ種と役なら結果が同じ %s" % [ends])
	_ok(room.log_lines.size() > 3, "出来事が記録される（%d 行）" % room.log_lines.size())


func _slot() -> void:
	var g := room.game
	room.lineup = [{"id": &"ordia", "mutations": []}]
	room.start_battle()
	await _frames(3)
	var got := []
	g.turn_resolved.connect(func(r: Dictionary) -> void: got.append(r))
	for role: StringName in [&"sword", &"bolt", &"heart"]:
		var n := got.size()
		_ok(room.spin_role(role), "%s を指定して回せる" % role)
		await _until(func() -> bool: return got.size() > n and not room.auto_spinning())
		var hit := got.size() > n and (got[-1].wins as Array).any(func(w: Dictionary) -> bool: return w.symbol == role)
		_ok(hit, "%s が成立する" % role)
		_ok(room.stage.cabinet.game_slip == g.provide_slip, "止め終わったら本番のリール制御に戻る")
		await _until(func() -> bool: return g.phase == SlotGame.Phase.PLAYER_READY and not room.presenter.active)
	room.start_battle()
	await _frames(3)
	var before := got.size()
	_ok(room.spin_role(&"seven"), "赤 7 を指定して回せる")
	await _until(func() -> bool: return got.size() > before)
	_ok(got[-1].bonus == &"seven" and g.rush.is_active(), "赤 7 が発動し、RUSH に入る")
	await _until(func() -> bool: return g.phase == SlotGame.Phase.PLAYER_READY and not room.auto_spinning(), 60.0)
	room.start_battle()
	await _frames(3)
	_ok(not g.rush.is_active(), "始め直すと RUSH は残らない")
	_ok(room.start_rush(2) and g.rush.state.rank == 2, "最上位の RUSH から始められる")
	room.start_battle()
	await _frames(3)
	var hp := g.player_max_hp()
	room.equip(&"cabinet", &"maw_cabinet")
	_ok(room.stage.cabinet.engine.looks[&"cabinet"].series == &"maw", "筐体の見た目が替わる")
	room.equip(&"cabinet", &"")
	_ok(g.player_max_hp() == hp and g.equipment_effects.is_empty(), "外すと効果も消える（HP %d → %d、効果 %d）" % [hp, g.player_max_hp(), g.equipment_effects.size()])


func _views() -> void:
	var d := room.presenter.director
	var hp := room.game.battle.units[0].hp
	_ok(room.play_transition(true), "筐体 → 戦場を再生できる")
	await _until(func() -> bool: return d.in_field())
	_ok(d.in_field() and not room.inputs().lever, "戦場を見ている間はレバーを引けない")
	_ok(room.play_transition(false), "戦場 → 筐体を再生できる")
	await _until(func() -> bool: return not room.viewing)
	_ok(d.view == BattleCameraDirector.View.SLOT and room.inputs().lever, "筐体へ戻るとレバーを引ける")
	for id: StringName in DebugRoom.VFX:
		_ok(room.play_vfx(id), "エフェクト %s" % id)
		await _frames(1)
	var config := room.stage.BATTLE_CONFIG
	var keep: Dictionary = config.shots[&"WIDE"]
	room.view_shot(&"WIDE")
	room.edit_shot(&"WIDE", Vector3(1, 2, 3), Vector3.ZERO, 50.0)
	_ok(is_equal_approx(room.stage.camera.home_fov, 50.0), "構図の値をその場で変えられる")
	room.edit_shot(&"WIDE", keep.pos, keep.target, keep.fov)
	room.end_view()
	_ok(room.game.battle.units[0].hp == hp and room.inputs().lever, "演出の再生で戦闘は変わらない")
	for t in 4:
		room.panel.show_tab(t)
		await _frames(2)


## ボスの登場: 最後まで流れて筐体へ戻る。途中で飛ばしても、暗いままにならない。
func _boss_intro() -> void:
	room.lineup = [{"id": &"mol", "mutations": []}]
	for cut in [false, true]:
		room.start_battle(true)
		await _frames(2)
		_ok(room.presenter.active and room.presenter.director.in_field() and not room.inputs().lever, "ボスの登場の間はレバーを引けない")
		if cut:
			room.main._skip_intro()
		await _until(func() -> bool: return not room.main._intro_playing and not room.presenter.active)
		await _frames(2)
		_ok(room.presenter.director.view == BattleCameraDirector.View.SLOT and room.inputs().lever, "登場が終わると筐体へ戻る（飛ばす %s）" % cut)
		await get_tree().create_timer(0.8).timeout
		_ok(room.stage.field._dim < 0.01, "登場のあと、戦場の明るさが戻る（飛ばす %s）" % cut)


## 正式版と同じ「デバッグ無効」では、F キーで何も起きない。
func _locked() -> void:
	var main := room.main
	room.game.debug_enabled = false
	for key: Key in [KEY_F1, KEY_F3]:
		var e := InputEventKey.new()
		e.physical_keycode = key
		e.pressed = true
		main._unhandled_input(e)
	_ok(not main._debug.visible and not room.game.force_jackpot, "デバッグ無効なら F1・F3 は効かない")
	_ok(not room.game.debug_enter_rush(0) and not room.game.rush.is_active(), "デバッグ無効なら RUSH を呼び出せない")
	room.game.debug[&"omen"] = &"hot"
	_ok(room.game._debug_take(&"omen") == &"", "デバッグ無効なら予告の指定は無視される")
	room.game.debug_enabled = true


func _look() -> void:
	room.lineup = [{"id": &"moss_crab", "mutations": []}, {"id": &"lamp_wisp", "mutations": []}]
	room.start_battle()
	for t in 4:
		room.panel.show_tab(t)
		if t == 2:
			room.view_shot(&"ENEMY")
		if t == 3:
			room.end_view()
			room.play_roles([&"sword", &"bolt", &"shield"])
			await _turn_end()
		await _frames(6)
		await _shot("tab%d" % t)
	room.play_roles([&"sword", &"sword", &"sword"])
	await _until(func() -> bool: return room.presenter.director.in_field())
	await _frames(10)
	await _shot("battle")


func _look_boss(id: String) -> void:
	room.panel.visible = false
	room.lineup = [{"id": StringName(id), "mutations": []}]
	room.start_battle(true)
	var n := 0
	while room.presenter.active and n < 24:
		await _shot("intro%02d" % n)
		n += 1
		await _frames(2)
	var u := room.game.battle.units[0]
	if u.data.phase_hp_percent > 0:
		u.hp = u.max_hp * u.data.phase_hp_percent / 100 + 1
	elif not u.part_hp.is_empty():
		u.part_hp[0] = 1
	room.refresh()
	room.play_roles([&"sword"])
	n = 0
	while room.presenter.active and n < 40:
		if room.presenter.director.in_field():
			await _shot("phase%02d" % n)
			n += 1
		await _frames(2)


func _shot(name_: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg(_out.path_join(name_ + ".jpg"), 0.92)


func _turn_end() -> void:
	await _until(func() -> bool:
		room.presenter.skip()
		return not room.presenter.active and room.game.phase in [SlotGame.Phase.PLAYER_READY, SlotGame.Phase.VICTORY, SlotGame.Phase.DEFEAT])


func _until(done: Callable, limit: float = 30.0) -> bool:
	var left := limit
	while left > 0.0 and not done.call():
		await get_tree().process_frame
		left -= get_process_delta_time()
	if left <= 0.0:
		_ok(false, "時間切れ")
	return left > 0.0


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _ok(ok: bool, what: String) -> void:
	_count += 1
	if not ok:
		_fails += 1
		printerr("NG: " + what)

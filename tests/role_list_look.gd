extends Node
## 役の一覧（左の小さな表と、Y のくわしい表）の確認と静止画。
## 使い方: godot --headless --path . res://tests/role_list_look.tscn（操作の確認だけ、数秒）
##         godot --path . --fixed-fps 6 --resolution 1920x1080 res://tests/role_list_look.tscn -- <出力先> [explorer|mage] [normal,boost,sheet,rush,party]

var _out := ""
var _fail := 0
var main: Node


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var who := args[1] if args.size() > 1 else "explorer"
	if args.size() > 0:
		_out = args[0]
		DirAccess.make_dir_recursive_absolute(_out)
	if DisplayServer.get_name() == "headless":
		get_window().size = Vector2i(1920, 1080)
	PlayerCharacter3D.selected = maxi(0, PackedStringArray(["explorer", "mage"]).find(who))
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.seed_value = 20261221
	add_child(main)
	main.game.set_character(CharacterKit.load_id(who))
	_run.call_deferred(args[2] if args.size() > 2 else "normal,boost,sheet,rush", who)


func _run(want: String, who: String) -> void:
	await _frames(8)
	var g: SlotGame = main.game
	_check(main.role_list.visible and main.role_list.rows.size() == RoleTable.roles(g).size(), "一覧が出ている（%d 役）" % main.role_list.rows.size())
	_no_overlap("ふだん")
	if want.contains("normal"):
		await _shot(who + "_normal")
	g.battle.gem_stacks = 2
	g.battle.role_power_bonus = {&"sword": 30, &"heart": -20}
	g.battle.sealed = {"role": &"shield", "turns": 2, "unit": 0}
	main._update_turn_ui()
	await _frames(4)
	_check(main.role_list.rows[0].value > 6, "強くなった数字に変わる（剣 %d）" % main.role_list.rows[0].value)
	if want.contains("boost"):
		await _shot(who + "_boost")
	await _key(KEY_Y)
	_check(main.role_sheet.is_open(), "Y で開く")
	if want.contains("sheet"):
		await _shot(who + "_sheet")
	await _key(KEY_ESCAPE)
	_check(not main.role_sheet.is_open() and not main.pause_menu.visible, "Esc で表だけ閉じる")
	await _click(main.role_list)
	_check(main.role_sheet.is_open(), "一覧を押して開く")
	await _key(KEY_Y)
	_check(not main.role_sheet.is_open(), "Y で閉じる")
	await _key(KEY_Y)
	await _key(KEY_SPACE)
	_check(not main.role_sheet.is_open() and g.phase != SlotGame.Phase.PLAYER_READY, "レバーを引くと閉じて回り始める")
	await _key(KEY_Y)
	_check(not main.role_sheet.is_open(), "回転中は開かない")
	main._restart()
	await _frames(8)
	for i in 600:   # 回り終わるのを待つ
		if g.phase == SlotGame.Phase.PLAYER_READY:
			break
		if g.phase in [SlotGame.Phase.SPINNING, SlotGame.Phase.REEL_STOPPING]:
			for k in [KEY_J, KEY_K, KEY_L]:
				await _key(k)
		await _frames(1)
	g.debug_enter_rush(0)
	main._update_turn_ui()
	await _frames(20)
	_check(main.role_list.position.y > main.rush_fx.left_bottom(), "RUSH の表示の下へ動く")
	_no_overlap("RUSH")
	if want.contains("rush"):
		await _shot(who + "_rush")
	await _in_run(who, want)
	print("失敗 %d" % _fail)
	get_tree().quit(1 if _fail > 0 else 0)


## ランの中: マップでは出ず、戦闘に入ると出る。仲間がいるときは、その列の下（入らなければ隠れる）。
func _in_run(who: String, want: String) -> void:
	main.queue_free()
	await _frames(3)
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.play_intro = false
	main.show_title = false
	main.save_path = ""
	main.seed_value = 20261224
	add_child(main)
	await _frames(8)
	_check(not main.role_list.visible, "マップでは出ない")
	await _key(KEY_Y)
	_check(not main.role_sheet.is_open(), "マップでは Y でも開かない")
	for allies in [0, 1, 3]:
		main.run_overlay.party_size = allies + 1
		main._new_run()
		await _frames(3)
		main.run.screen = RunState.Screen.BATTLE
		main._begin_run_battle()
		main.run_overlay.visible = false
		await _frames(10)
		_check(main.role_list.visible == (allies < 3), "仲間 %d 人（実際 %d 人）の戦闘: %s" % [allies, main.game.party.allies.size() if main.game.party != null else 0, main.role_list.get_global_rect() if main.role_list.visible else "隠れる"])
		if main.role_list.visible:
			_no_overlap("仲間 %d 人" % allies)
			_check(main.role_list.position.y >= main.presenter.party.panel.column_bottom(), "仲間の列と重ならない")
		if want.contains("party"):
			await _shot("%s_party%d" % [who, allies])
		await _key(KEY_Y)
		_check(main.role_sheet.is_open(), "Y で開く")
		await _key(KEY_ESCAPE)


## 左の列のほかの表示と重ならない。
func _no_overlap(what: String) -> void:
	var r: Rect2 = main.role_list.get_global_rect()
	for c: Control in [main.ultimate_hud, main.awaken_hud, main.hud._player]:
		_check(not c.visible or not r.intersects(c.get_global_rect()), "%s: 重ならない %s %s" % [what, r, c.get_global_rect()])


func _check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		_fail += 1


func _frames(n: int = 3) -> void:
	for i in n:
		await get_tree().process_frame


func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await get_tree().process_frame
	await _frames()


func _click(c: Control) -> void:
	var at := get_viewport().get_screen_transform() * c.get_global_rect().get_center()
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		Input.parse_input_event(e)
		await get_tree().process_frame
	await _frames()


func _shot(shot_name: String) -> void:
	if _out == "":
		return
	await _frames(6)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_png("%s/%s.png" % [_out, shot_name])
	print("shot ", shot_name)

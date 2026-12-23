extends Node
## Esc が「取り消し・戻る」だけに働き、設定メニューは「メニュー」のボタンで開くことを、実際のキーとクリックで確かめる（D-083）。
## 使い方: godot --headless --path . res://tests/cancel_check.tscn [-- <静止画の出力先>（要ディスプレイ）]

var _out := ""
var _fail := 0
var main: Node
var ov: RunOverlay
var run: RunState


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
		DirAccess.make_dir_recursive_absolute(_out)
	if DisplayServer.get_name() == "headless":
		get_window().size = Vector2i(1920, 1080)
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.seed_value = 20261224
	main.play_intro = false
	main.save_path = ""
	main.show_title = false
	add_child(main)
	_run.call_deferred()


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


func _shot(name: String) -> void:
	if _out == "":
		return
	await _frames(4)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.linear_to_srgb()
	img.save_jpg("%s/%s.jpg" % [_out, name], 0.9)


func _go(screen: int) -> void:
	run.screen = screen
	run.changed.emit()
	await _frames()


## ボタンのクリックで開き、Esc で閉じる。
func _menu_opens(where: String) -> void:
	await _click(main.menu_button)
	_check(main.pause_menu.visible, "%s: ボタンのクリックで設定メニューが開く" % where)
	await _key(KEY_ESCAPE)
	_check(not main.pause_menu.visible, "%s: Esc で設定メニューを閉じる" % where)


func _run() -> void:
	await _frames(5)
	ov = main.run_overlay
	run = main.run
	ov.character_id = CharacterKit.DEFAULT   # 必殺技の確認のため、主人公を決めて始める
	main._new_run()
	await _frames()
	# 最初の装備選び: Esc で捨てない
	_check(run.screen == RunState.Screen.REWARD, "最初は装備の 3 択")
	await _key(KEY_ESCAPE)
	_check(run.screen == RunState.Screen.REWARD and not main.pause_menu.visible, "報酬は Esc で捨てず、メニューも開かない")
	await _shot("reward")
	await _menu_opens("報酬")
	ov._skip_rewards()
	await _frames()
	# マップ
	await _shot("map")
	await _key(KEY_ESCAPE)
	_check(run.screen == RunState.Screen.MAP and not main.pause_menu.visible, "マップで Esc を押してもメニューは開かない")
	await _menu_opens("マップ")
	await _key(KEY_P)
	await _key(KEY_ESCAPE)
	_check(ov._map.tool == RunMap3D.Tool.HAND, "Esc でペンを置く")
	await _key(KEY_M)
	_check(ov._map.is_overview(), "M で全体表示")
	await _key(KEY_ESCAPE)
	_check(not ov._map.is_overview(), "Esc で全体表示をやめる")
	ov._viewing_equipment = true
	ov.refresh()
	await _frames()
	_check(not main.menu_button.visible, "整備台の石板の間はボタンを隠す")
	await _key(KEY_ESCAPE)
	_check(ov._map.visible and not ov._viewing_equipment, "Esc で整備台からマップへ戻る")
	ov._viewing_reels = true
	ov.refresh()
	await _shot("reels")
	await _menu_opens("リール")
	await _key(KEY_C)
	_check(ov.reel_screen.codex.visible and not main.menu_button.visible, "図鑑の間はボタンを隠す")
	await _key(KEY_ESCAPE)
	_check(not ov.reel_screen.codex.visible and ov.reel_screen.visible, "Esc で図鑑だけ閉じる")
	await _key(KEY_ESCAPE)
	_check(not ov.reel_screen.visible and ov._map.visible, "Esc でリールからマップへ戻る")
	# 店
	await _go(RunState.Screen.SHOP)
	await _shot("shop")
	await _menu_opens("店")
	await _key(KEY_ESCAPE)
	_check(run.screen == RunState.Screen.SHOP, "店は 1 回の Esc では出ない")
	if _out != "":
		await _shot("shop_ask")
		await _key(KEY_ESCAPE)   # 撮影で 3 秒を過ぎるので、確認を出し直す
	await _key(KEY_ESCAPE)
	await get_tree().create_timer(0.8).timeout
	_check(run.screen == RunState.Screen.MAP, "2 回目の Esc で店を出る")
	# 野営地
	run._rest_done = false
	await _go(RunState.Screen.REST)
	await _menu_opens("野営地")
	_check(run.screen == RunState.Screen.REST, "メニューを閉じる Esc で野営地を立ち去らない")
	await _key(KEY_ESCAPE)
	_check(run.screen == RunState.Screen.REST, "野営地は 1 回の Esc では立ち去らない")
	await _shot("camp_ask")
	await _key(KEY_ESCAPE)
	_check(run.screen == RunState.Screen.MAP, "2 回目の Esc で立ち去る")
	# 戦闘
	ov.map_instant = true
	ov.press_hotkey(0)
	for i in 600:
		await get_tree().process_frame
		if main._in_battle and main.game.can_play() and not main.presenter.active and not main._intro_playing:
			break
	await _frames()
	_check(main._in_battle and main.game.can_play(), "戦闘に入る")
	await _shot("battle")
	await _key(KEY_ESCAPE)
	_check(not main.pause_menu.visible, "戦闘で Esc を押してもメニューは開かない")
	await _menu_opens("戦闘")
	await _key(KEY_E)
	_check(main.hud.info_pinned(), "E で敵の説明")
	await _key(KEY_ESCAPE)
	_check(not main.hud.info_pinned(), "Esc で敵の説明をしまう")
	main.game.gauge.mana = main.game.gauge.rules.gauge_max
	await _key(KEY_V)
	_check(main.game.stock.pending != null, "V で必殺技を予約")
	await _key(KEY_ESCAPE)
	_check(main.game.stock.pending == null and main.game.gauge.mana == main.game.gauge.rules.gauge_max, "Esc で予約を取り消し、魔力が戻る")
	await _key(KEY_SPACE)
	_check(main.stage.cabinet.machine.state != SlotMachine.State.IDLE and main.menu_button.disabled, "回転中はボタンを押せない")
	await _click(main.menu_button)
	await _key(KEY_ESCAPE)
	_check(not main.pause_menu.visible, "回転中はメニューが開かない")
	print("失敗 %d" % _fail)
	get_tree().quit(1 if _fail else 0)

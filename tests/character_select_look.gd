extends Node
## 主人公を選ぶ画面の操作の確認と静止画。タイトル → 選ぶ → 切り替え → 必殺技のプレビュー → 出発（HP・リール・主人公が変わったか）。
## 使い方: godot --path . --fixed-fps 20 --resolution 1920x1080 res://tests/character_select_look.tscn -- <出力先> <接尾辞> [quick|sakai]

var _out := "/tmp/select"
var _tag := ""
var _failed := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	if args.size() > 1:
		_tag = args[1]
	DirAccess.make_dir_recursive_absolute(_out)
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.seed_value = 20261223
	main.play_intro = false
	main.save_path = ""
	main.show_title = true
	add_child(main)
	_run.call_deferred(main, args.has("quick"))


func _check(ok: bool, text: String) -> void:
	print(("ok  " if ok else "FAIL ") + text)
	if not ok:
		_failed += 1


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
	await _frames(3)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("%s/%s%s.jpg" % [_out, name, _tag], 0.92)


## 必殺技の見せ場を連続で撮り、見せ終わったかを確かめる。
func _film(s: CharacterStage3D, name: String) -> void:
	var n := 0
	while s.showing and n < 160:
		if n % 8 == 0:
			await _shot("%s_%02d" % [name, n / 8])
		await get_tree().process_frame
		n += 1
	_check(not s.showing and s.heroes[s.picked].position.is_equal_approx(CharacterStage3D.FRONT), "%s のプレビューが終わり、もとの場所へ戻る（%d コマ）" % [name, n])


func _run(main: Node, quick: bool) -> void:
	await _frames(6)
	var overlay: RunOverlay = main.run_overlay
	if OS.get_cmdline_user_args().has("sakai"):
		await _secret(main, overlay)
		return
	await _key(KEY_ENTER)
	get_viewport().disable_3d = true   # 後ろに隠れている筐体を描かない（撮影を速くするだけ）
	var screen: CharacterSelectScreen = overlay.character_screen
	_check(screen.visible and screen.index == 0, "はじめる で主人公の選択が開く")
	await _frames(12)
	await _shot("select_explorer")
	var panel_end := screen._info.get_combined_minimum_size().y
	_check(panel_end <= screen._info.size.y + 0.5 and screen._panel.get_global_rect().end.y < screen.size.y - 100, "剣士の説明が枠に収まる（%d / %d）" % [panel_end, screen._info.size.y])
	if not quick:
		await _key(KEY_V)
		await _film(screen.stage, "preview_explorer")
	var own := screen.collection
	_check(own != null, "所持品が渡っている")
	await _key(KEY_C)
	_check(own.chosen_gear(&"explorer", CharacterGear.WEAPON).id == &"ruin_sword", "解放前の武器は見るだけで、付かない")
	await _shot("select_locked")
	own.gear.append(&"twin_fang")
	own.gear.append(&"closing")
	await _key(KEY_Z)
	await _key(KEY_C)
	await _key(KEY_DOWN)
	await _key(KEY_C)
	_check(own.chosen_gear(&"explorer", CharacterGear.WEAPON).id == &"twin_fang" and own.chosen_gear(&"explorer", CharacterGear.CREED).id == &"closing", "解放した武器と心得を選べる")
	await _shot("select_gear")
	_check(screen._info.get_combined_minimum_size().y <= screen._info.size.y + 0.5, "装備を替えても枠に収まる（%d / %d）" % [screen._info.get_combined_minimum_size().y, screen._info.size.y])
	await _key(KEY_RIGHT)
	_check(screen.index == 1, "→ で魔法使いに替わる")
	await _frames(7)
	await _shot("select_mage")
	_check(screen._info.get_combined_minimum_size().y <= screen._info.size.y + 0.5 and screen._panel.get_global_rect().end.y < screen.size.y - 100, "魔法使いの説明が枠に収まる")
	var staffs := CharacterGearTable.table().list(&"mage", CharacterGear.WEAPON)
	for g in staffs:
		if not own.gear.has(g.id):
			own.gear.append(g.id)
	for i in staffs.size():
		screen.cycle_gear(CharacterGear.WEAPON, 1)
		await _frames(4)
		_check(screen._info.get_combined_minimum_size().y <= screen._info.size.y + 0.5 and screen._panel.get_global_rect().end.y < screen.size.y - 100, "魔法使いの武器を替えても枠に収まる（%s）" % own.chosen_gear(&"mage", CharacterGear.WEAPON).id)
		await _shot("select_mage_gear%d" % i)
	if not quick:
		await _frames(14)
		_check(screen.stage.showing, "選ぶと必殺技のプレビューが始まる")
		await _film(screen.stage, "preview_mage")
	await _key(KEY_BACKSPACE)
	_check(not screen.visible and overlay._title_shown, "Backspace でタイトルへ戻る")
	await _key(KEY_ENTER)
	await _key(KEY_LEFT)
	_check(screen.index == 1, "← は端から反対側へ回る")
	await _key(KEY_ENTER)
	await _frames(4)
	_check(not screen.visible and main.run.character_id == &"mage" and main.run.max_hp == 50 and main.run.hp == 50, "決めると魔法使いのラン（HP 50）が始まる")
	_check(PlayerCharacter3D.selected == 1 and main.stage.field.ally.is_magic(), "戦場の主人公も魔法使いになる")
	var bolts := 0
	for r: ReelStrip in main.stage.cabinet.machine.config.strips:
		bolts += r.symbols.count(&"bolt")
	_check(bolts == 12, "筐体のリールが魔法使いの配列になる（雷 %d）" % bolts)
	print("character_select: %d failed" % _failed)
	get_tree().quit(1 if _failed > 0 else 0)


## 隠しキャラ: パスワードで現れ、選んで出発できる。
func _secret(main: Node, overlay: RunOverlay) -> void:
	var was := PlayerCharacter3D.secret_open
	PlayerCharacter3D.secret_open = false
	overlay.title_screen.secret_entered.emit()
	await _frames(3)
	_check(overlay.entrance != null, "パスワードのあと、登場シーンが流れる")
	await _frames(20)
	await _key(KEY_ENTER)
	_check(overlay.entrance == null and overlay.title_screen.visible, "何か押すと飛ばせて、タイトルへ戻る")
	await _shot("title_secret")
	await _key(KEY_ENTER)
	get_viewport().disable_3d = true
	var screen: CharacterSelectScreen = overlay.character_screen
	await _frames(12)
	_check(screen.visible and screen.index == 2, "コマンドのあとは坂井孝信が選ばれている")
	await _shot("select_sakai")
	_check(screen._info.get_combined_minimum_size().y <= screen._info.size.y + 0.5, "説明が枠に収まる")
	await _key(KEY_V)
	await _film(screen.stage, "preview_sakai")
	await _key(KEY_ENTER)
	await _frames(4)
	_check(main.run.character_id == &"sakai" and main.run.max_hp == 60, "坂井孝信のランが始まる")
	_check(main.stage.field.ally.is_gunner(), "戦場の主人公も銃を持っている")
	PlayerCharacter3D.secret_open = was
	print("character_select: %d failed" % _failed)
	get_tree().quit(1 if _failed > 0 else 0)

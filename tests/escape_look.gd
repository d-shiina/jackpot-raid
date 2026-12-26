extends Node
## 隠し脱出ゲームを、タイトルのコマンドからクリアまで通しで操作する確認と静止画。
## 使い方: godot --headless --path . --fixed-fps 20 res://tests/escape_look.tscn              … 操作だけ（約 30 秒）
##         godot --path . --fixed-fps 10 --resolution 1920x1080 res://tests/escape_look.tscn -- <出力先> [room|play|end]   … 静止画つき（room は部屋の全体だけ、play はタイトルを省く、end は扉から）

var _fail := 0
var _out := ""
var _room: EscapeRoom


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() != "headless" and args.size() > 0:
		_out = args[0]
		DirAccess.make_dir_recursive_absolute(_out)
	if args.size() > 1 and args[1] == "room":
		_room = (load("res://scenes/escape_room.tscn") as PackedScene).instantiate()
		add_child(_room)
		await _wait(1.2)
		await _shot("room")
		get_tree().quit()
		return
	if args.size() > 1 and args[1] == "end":
		await _end()
		get_tree().quit(_fail)
		return
	if args.size() < 2 or args[1] != "play":
		await _command()
	await _play()
	print("escape_look: %d failed" % _fail)
	get_tree().quit(_fail)


## 本物のタイトルでパスワードを入れ、脱出ゲームへ移る合図が出るかを見る。
func _command() -> void:
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.play_intro = false
	main.save_path = ""
	add_child(main)
	FastRender.apply(main)
	var ov: RunOverlay = main.run_overlay
	var asked := [0, 0]
	ov.escape_requested.disconnect(main.open_escape)   # 場面が替わると、この確認も消えるため
	ov.escape_requested.connect(func() -> void: asked[0] += 1)
	ov.bestiary_requested.connect(func() -> void: asked[1] += 1)
	await _wait(1.0)
	for k: Key in [KEY_UP, KEY_UP, KEY_DOWN, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_LEFT, KEY_RIGHT]:
		await _key(k)
	_check(ov.entrance == null, "以前のコマンドでは、もう出ない")
	var pw := ov.title_screen.password_screen
	pw.open()
	for k: Key in [KEY_K, KEY_I, KEY_ENTER]:
		await _key(k)
	_check(pw.visible and pw.word.text == "" and not PlayerCharacter3D.secret_open, "違うパスワードでは、消えて入れ直しになる")
	for k: Key in [KEY_K, KEY_I, KEY_B, KEY_O, KEY_U]:
		await _key(k)
	_check(pw.word.text == "キボウ", "ローマ字で打てる")
	await _key(KEY_ESCAPE)
	_check(not pw.visible and ov.title_screen.visible and not main.pause_menu.visible, "Esc でタイトルへ戻る")
	pw.open()
	for kana in "キボウ":
		for x in SecretPassword.COLUMNS.size():
			var y := SecretPassword.COLUMNS[x].find(kana)
			while y >= 0 and pw.at.x != x:
				await _key(KEY_RIGHT)
			while y >= 0 and pw.at.y != y:
				await _key(KEY_DOWN if pw.at.y < y else KEY_UP)
		await _key(KEY_ENTER)
	_check(pw.word.text == "キボウ", "矢印と Enter で選べる: %s" % pw.word.text)
	pw.submit()
	await _wait(3.0)
	_check(asked == [0, 0], "パスワードだけでは、ほかの画面へ移らない（図鑑も開かない）")
	_check(PlayerCharacter3D.secret_open and ov.character_id == &"sakai", "パスワードで隠しキャラを選べるようになる")
	_check(ov.entrance != null, "登場シーンが流れる")
	ov.entrance.skip()
	await _wait(0.2)
	var menu := ov.title_screen.items.map(func(i: TitleMenuItem) -> String: return i.text)
	_check(menu.has("脱出ゲーム"), "タイトルに脱出ゲームが足される")
	ov.title_screen.items[menu.find("脱出ゲーム")].pressed.emit()
	_check(asked[0] == 1, "選ぶと脱出ゲームへ")
	PlayerCharacter3D.secret_open = false
	_check(ov.title_screen.visible, "パスワードの途中で、ほかの画面へ移らない")
	main.queue_free()
	await _wait(0.2)


func _play() -> void:
	_room = (load("res://scenes/escape_room.tscn") as PackedScene).instantiate()
	add_child(_room)
	await _wait(1.0)
	await _shot("01_room")
	for id in _room.stage.spots:
		var c := _room.stage.screen_rect(id).get_center()
		_check(get_viewport().get_visible_rect().has_point(c), "画面の中にある: %s %s" % [id, c])
		var hit := _room.stage.pick(c)
		_check(hit == id, "真ん中を指すと選べる: %s（%s）" % [id, hit])
	var placed := {&"vase": EscapeStage3D.VASES.size(), &"crate": EscapeStage3D.CRATES.size(), &"barrel": EscapeStage3D.BARRELS.size(), &"gear": EscapeStage3D.GEARS.size()}
	_check(placed == EscapeLogic.COUNTS, "部屋の物の数が、宝箱の答えと合う")
	await _goto(&"door")
	_check(_room.panel == null and _room.message().contains("3 枚足りない"), "メダルがないと扉は開かない")
	await _goto(&"mural")
	_check(_room.panel == null, "暗い壁画は見えない")
	await _goto(&"stele")
	await _panel("02_stele")
	await _key(KEY_ESCAPE)
	await _wait(0.2)
	_check(_room.panel == null, "Esc で窓が閉じる")
	# スロット機
	await _goto(&"dials")
	await _key(KEY_ENTER)
	_check(_room.panel != null and _room.logic.medals() == 0, "間違いのままレバーを引いても開かない")
	await _dial(EscapeLogic.DIAL_ANSWER)
	await _panel("03_machine")
	await _key(KEY_ENTER)
	await _wait(0.8)
	_check(_room.logic.medals() == 1 and _room.panel == null, "絵柄をそろえると金のメダル")
	await _shot("04_medal")
	await _wait(1.8)
	# 宝箱
	await _goto(&"memo")
	await _panel("05_memo")
	await _key(KEY_ENTER)
	await _goto(&"chest")
	await _dial(EscapeLogic.code())
	await _panel("06_chest")
	await _key(KEY_ENTER)
	await _wait(2.6)
	_check(_room.logic.medals() == 2, "番号を合わせると銀のメダル")
	# ランタンと壁画と水晶
	await _goto(&"lantern")
	await _goto(&"mural")
	_check(_room.panel == null, "火のないランタンでは見えない")
	await _goto(&"brazier_l")
	await _shot("07_lantern")
	await _goto(&"mural")
	await _panel("08_mural")
	await _key(KEY_ESCAPE)
	await _key(KEY_H)
	_check(_room.message().begins_with("ヒント"), "H でヒント")
	for i in EscapeLogic.CRYSTAL_ANSWER:
		await _goto(EscapeStage3D.crystal_id(i))
	await _wait(0.6)
	await _shot("09_crystals")
	_check(_room.logic.medals() == 3, "水晶の順で銅のメダル")
	await _wait(2.0)
	await _door()


## 3 枚そろったところから始めて、扉だけを確かめる。
func _end() -> void:
	_room = (load("res://scenes/escape_room.tscn") as PackedScene).instantiate()
	add_child(_room)
	for t: StringName in [EscapeLogic.DIALS, EscapeLogic.CHEST, EscapeLogic.CRYSTALS]:
		_room.logic.solved[t] = true
	for m: EscapeRoom.Medal in _room._medal_icons:
		m.got = true
	await _wait(0.5)
	await _door()


func _door() -> void:
	await _goto(&"door")
	await _wait(1.0)
	await _dial(EscapeLogic.NAME_ANSWER)
	await _panel("10_door")
	await _key(KEY_ENTER)
	for i in 8:
		await _wait(0.9)
		await _shot("11_escape_%d" % i)
	for i in 100:
		if _room.cleared:
			break
		await _wait(0.1)
	await _wait(1.2)
	_check(_room.cleared and _room.panel != null, "クリアの画面が出る")
	await _shot("12_clear")


## その場所をマウスで押し、着くまで待つ。
func _goto(id: StringName) -> void:
	var shown := [false]
	var on := func(got: StringName) -> void: shown[0] = shown[0] or got == id
	_room.stage.arrived.connect(on)
	var p := get_viewport().get_screen_transform() * _room.stage.screen_rect(id).get_center()
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = p
		ev.global_position = p
		Input.parse_input_event(ev)
		await get_tree().process_frame
	for i in 100:
		if shown[0]:
			break
		await _wait(0.1)
	_check(shown[0], "歩いて着く: %s" % id)
	_room.stage.arrived.disconnect(on)
	await _wait(0.4)


## 開いている文字盤を、キーで want に合わせる。
func _dial(want: Array[int]) -> void:
	var w := _room.panel.wheels
	for i in want.size():
		while w.values[i] != want[i]:
			await _key(KEY_DOWN)
		if i < want.size() - 1:
			await _key(KEY_RIGHT)


func _panel(shot: String) -> void:
	_check(_room.panel != null, "窓が開く: %s" % shot)
	await _wait(0.3)
	await _shot(shot)


func _check(cond: bool, what: String) -> void:
	print("%s %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		_fail += 1


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _key(code: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = down
		Input.parse_input_event(ev)
		await get_tree().process_frame
	await get_tree().process_frame


func _shot(shot: String) -> void:
	if _out == "":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("%s/%s.jpg" % [_out, shot], 0.92)

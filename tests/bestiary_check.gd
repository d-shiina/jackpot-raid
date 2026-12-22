extends Node
## 敵の図鑑の確認（開く・選ぶ・回す・寄る・変異の姿・閉じる）と静止画。
## 使い方: godot --path . --resolution 1920x1080 res://tests/bestiary_check.tscn -- <出力先>

var main: Node
var out := ""
var fails := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
		DirAccess.make_dir_recursive_absolute(out)
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.seed_value = 5
	main.show_title = true
	add_child(main)
	await frames(4)
	await shot("title")
	# 記録を差し替える（保存はしない）
	var c := Collection.new()
	c.record_enemy(&"mosslim", true, 86, [&"iron", &"frenzy", &"giant"], [], 2)
	c.record_enemy(&"gear_rat", true, 40, [&"golden", &"charged"], [], 0)
	c.record_enemy(&"fate_warden", true, 120, [&"regen"], [&"shield"], 1)
	c.record_enemy(&"ordia", false, 310, [], [&"red"], 0)
	c.record_enemy(&"mol", true, 254, [], [], 3)
	c.record_enemy(&"golden_rat", true, 77, [], [], 0)
	c.add_material(&"moss_core", 4)
	main.run.collection = c
	_key(KEY_B)
	await frames(6)
	var b: BestiaryScreen = main.bestiary
	_check(b.is_open(), "タイトルで B を押すと開く")
	_check(b.enemies.size() == main.run.all_enemies().size(), "すべての敵が載っている（%d）" % b.enemies.size())
	_check(b.known(b.enemies[b.selected]), "はじめは、出会った敵が選ばれている")
	await shot("a_first")
	for id: StringName in [&"mosslim", &"fate_warden", &"mol", &"ordia"]:
		b.select(b.enemies.find_custom(func(e: EnemyData) -> bool: return e.id == id))
		await frames(6)
		await shot("b_%s" % id)
	b.select(b.enemies.find_custom(func(e: EnemyData) -> bool: return e.id == &"mosslim"))
	b.wear(&"iron")
	await frames(12)
	_check(b._aura.shell_visible(), "見つけた変異の姿に着替えられる")
	await shot("c_iron")
	b.wear(&"iron")
	_check(not b._aura.shell_visible(), "もう一度押すと素の姿に戻る")
	# ドラッグとホイール
	var yaw := b._yaw
	var dist := b._dist
	var at := Vector2(860, 480)
	_mouse(at, MOUSE_BUTTON_LEFT, true)
	var move := InputEventMouseMotion.new()
	move.relative = Vector2(120, 20)
	move.position = get_viewport().get_screen_transform() * (at + Vector2(120, 20))
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(move)
	_mouse(at, MOUSE_BUTTON_LEFT, false)
	_check(absf(b._yaw - yaw) > 0.5, "ドラッグで回る")
	for i in 5:
		_mouse(at, MOUSE_BUTTON_WHEEL_UP, true)
	_check(b._dist < dist, "ホイールで寄る")
	await frames(4)
	await shot("d_near")
	var before := b.selected
	_key(KEY_DOWN)
	await frames(3)
	_check(b.selected == before + 1, "↓ で次の敵")
	var hidden := b.enemies.find_custom(func(e: EnemyData) -> bool: return not b.known(e))
	b.select(hidden)
	await frames(6)
	_check(b._rows[hidden].text == "？？？" and b._chips.get_child_count() == 0, "出会っていない敵は名前を伏せる")
	await shot("e_hidden")
	for i in b.enemies.size():   # どの敵でも崩れない
		b.select(i)
		await frames(1)
	_key(KEY_ESCAPE)
	await frames(3)
	_check(not b.is_open() and not main.run_overlay.input_blocked and not main.pause_menu.visible, "Esc で閉じ、設定メニューは開かない")
	print("失敗 %d" % fails)
	get_tree().quit(1 if fails > 0 else 0)


func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)


func _mouse(at: Vector2, button: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	e.position = get_viewport().get_screen_transform() * at
	e.global_position = e.position
	get_viewport().push_input(e)


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func shot(name: String) -> void:
	if out == "":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("%s/%s.jpg" % [out, name], 0.92)


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
	print(("ok   " if ok else "FAIL ") + what)

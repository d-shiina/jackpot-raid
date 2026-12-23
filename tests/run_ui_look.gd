extends Node
## ランの画面（マップ・報酬・ショップ・休憩・イベント・リール改造・終わり）の静止画を撮る。
## 使い方: godot --path . --resolution 1920x1080 res://tests/run_ui_look.tscn -- <出力先>

var _out := "/tmp/runui"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.seed_value = 20261222
	main.play_intro = false
	main.save_path = ""
	add_child(main)
	_run.call_deferred(main)


func _shot(name: String) -> void:
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.linear_to_srgb()
	img.save_png("%s/%s.png" % [_out, name])
	print("saved ", name)


func _run(main: Node) -> void:
	var run: RunState = main.run
	await _shot("title")
	main.run_overlay.press_enter()
	main.run_overlay.character_screen.confirm()
	run = main.run
	main.pause_menu.open()
	await _shot("menu")
	main.pause_menu.close()
	var names := ["map", "battle", "reward", "shop", "rest", "event", "won", "lost"]
	for s in [RunState.Screen.MAP, RunState.Screen.REWARD, RunState.Screen.SHOP, RunState.Screen.REST, RunState.Screen.EVENT, RunState.Screen.RUN_WON, RunState.Screen.RUN_LOST]:
		run.screen = s
		run.changed.emit()
		await _shot(names[s])
	run.screen = RunState.Screen.MAP
	main.run_overlay._viewing_reels = true
	run.changed.emit()
	await _shot("reels")
	main.run_overlay._viewing_reels = false
	main.run_overlay._viewing_equipment = true
	run.changed.emit()
	await _shot("equipment")
	# 装備を持っている状態で、付け替えと部位強化を画面の関数から通す
	var ov: RunOverlay = main.run_overlay
	var a: int = run.loadout.add_item(&"thunder_button")
	var b: int = run.loadout.add_item(&"thunder_lever")
	run.loadout.add_item(&"fang_button")
	run.changed.emit()
	await _shot("equipment_items")
	ov._equip(a, &"button_left")
	ov._equip(b, &"lever")
	print("check equip button_left=", run.loadout.equipped(&"button_left") != null, " lever=", run.loadout.equipped(&"lever") != null)
	run.screen = RunState.Screen.SHOP
	run.gold = 999
	run.changed.emit()
	ov._upgrade_slot(&"button_left")
	print("check upgrade button_left=", int(run.loadout.upgrades[&"button_left"]), " gold=", run.gold)
	await _shot("equipment_shop")
	run.screen = RunState.Screen.MAP
	ov._unequip(&"lever")
	print("check unequip lever=", run.loadout.equipped(&"lever") == null)
	# 出発の準備（制作と持ち込み）
	run.collection.add_material(&"thunder_core", 3)
	run.collection.add_material(&"blood_crystal", 1)
	run.collection.blueprints.append(&"thunder_button")
	run.collection.blueprints.append(&"blood_lever")
	ov._viewing_equipment = false
	ov._start_new()
	ov.character_screen.confirm()
	await _shot("prep")
	ov._craft(&"thunder_button")
	print("check craft owned=", int(run.collection.owned.get(&"thunder_button", 0)), " core=", int(run.collection.materials[&"thunder_core"]))
	await _shot("prep_crafted")
	ov._depart(&"thunder_button")
	for i in 6:
		await get_tree().process_frame
	print("check bring screen=", run.screen == RunState.Screen.MAP, " equipped=", run.loadout.equipped(&"button_left") != null or run.loadout.equipped(&"button_center") != null)
	await _shot("after_bring")
	get_tree().quit()

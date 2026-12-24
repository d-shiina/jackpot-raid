extends Node
## 立体マップの静止画（出発前・数歩進んだあと・ボス手前）。
## 使い方: godot --path . --resolution 1920x1080 res://tests/map_look.tscn -- <出力先>

var _out := "/tmp/maplook"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.seed_value = 20261222
	main.play_intro = false
	main.save_path = ""
	main.show_title = false
	add_child(main)
	_run.call_deferred(main)


func _shot(name: String) -> void:
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.linear_to_srgb()
	img.save_png("%s/%s.png" % [_out, name])
	print("saved ", name)


func _run(main: Node) -> void:
	var run: RunState = main.run
	run.skip_rewards()
	var only_shop := OS.get_cmdline_user_args().size() > 1 and OS.get_cmdline_user_args()[1] == "shop"   # 店だけを撮る
	if not only_shop:
		await _walk(run)
	# ショップ（商品を並べ直して撮る）
	run.gold = 120
	run.screen = RunState.Screen.SHOP
	run._make_shop()
	if only_shop:
		var ids := [&"thunder_lever", &"blood_lever", &"thunder_button", &"iron_lever"]
		for i in mini(ids.size(), run._shop.size()):
			run._shop[i] = {"kind": &"equipment", "id": ids[i], "label": run.loadout.catalog.get_item(ids[i]).display_name, "price": 50, "sold": false}
	run.changed.emit()
	for i in 10:
		await get_tree().process_frame
	await _shot("shop")
	main.run_overlay.press_hotkey(0)
	for i in 2:
		await get_tree().process_frame
	await _shot("shop_bought")
	main.run_overlay._shop.select(4)
	for i in 6:
		await get_tree().process_frame
	await _shot("shop_select")
	get_tree().quit()


func _walk(run: RunState) -> void:
	await _shot("map_start")
	# 戦闘を飛ばして数歩進める（見た目の確認だけ）
	for step in 4:
		var nxt: Array = run.next_nodes()
		if nxt.is_empty():
			break
		var n: Dictionary = nxt[mini(step % 2, nxt.size() - 1)]
		run.visited.append(int(n.id))
		run.current_id = int(n.id)
		run.changed.emit()
	await _shot("map_mid")
	var guard := 0
	while guard < 30:
		guard += 1
		var nxt: Array = run.next_nodes()
		if nxt.is_empty() or nxt[0].type == &"boss":
			break
		run.visited.append(int(nxt[0].id))
		run.current_id = int(nxt[0].id)
	run.changed.emit()
	for i in 20:
		await get_tree().process_frame
	await _shot("map_boss")

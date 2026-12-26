extends Node
## マップのマスの札（種類の印と名前・説明）の静止画。立体は撮るときだけ描く。
## 使い方: godot --path . --resolution 1920x1080 res://tests/map_tags_look.tscn -- <出力先>
## 画面なしの環境（xvfb とソフトウェア描画）では、3 枚保存したあと終了処理が固まることがある。timeout を付けて起動する。

var _out := "/tmp/map_tags"
var _main: Node
var _map: RunMap3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	_main.seed_value = 20261222
	_main.play_intro = false
	_main.save_path = ""
	_main.show_title = false
	add_child(_main)
	_run.call_deferred()


func _shot(name: String) -> void:
	_map._snap = true
	await get_tree().process_frame
	_map._vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_map._vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.linear_to_srgb()
	img.save_jpg("%s/%s.jpg" % [_out, name], 0.92)
	print("saved ", name)


func _run() -> void:
	var run: RunState = _main.run
	run.skip_rewards()
	_map = _main.run_overlay._map
	for i in 5:
		await get_tree().process_frame
	_map._vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	await _shot("1_start")
	for step in 4:
		var nxt: Array = run.next_nodes()
		var n: Dictionary = nxt[mini(step % 2, nxt.size() - 1)]
		run.visited.append(int(n.id))
		run.current_id = int(n.id)
	run.changed.emit()
	await get_tree().process_frame
	_map._focus = _map._player.position
	await _shot("2_mid")
	for id: int in _map._rooms:   # まだ進めない部屋にマウスを乗せたとき
		if _map._by_id(id).type == &"elite" and _map._ahead.has(id):
			_map._hover = id
	_map.toggle_overview()
	await _shot("3_all")
	get_tree().quit()

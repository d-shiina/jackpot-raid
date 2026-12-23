extends Node
## 画面をふさぐ情景（マップ・図鑑・報酬）が出ている間だけ奥の 3D が休み、戦闘へ戻ると必ず描かれるかの確認。
## 使い方: godot --headless --path . res://tests/scene_rest_check.tscn（描画ありで出力先を渡すと静止画も撮る）

var main: Node
var out := ""
var _fail := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
		DirAccess.make_dir_recursive_absolute(out)
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.play_intro = false
	main.show_title = true
	main.save_path = ""
	main.seed_value = 5
	add_child(main)
	_run.call_deferred()


func _check(cond: bool, what: String) -> void:
	print(("ok   " if cond else "FAIL ") + what)
	if not cond:
		_fail += 1


func _resting() -> bool:
	return get_tree().root.disable_3d


func _drawing(v: SceneView3D) -> bool:
	return v._vp.render_target_update_mode != SubViewport.UPDATE_DISABLED


func _shot(name: String) -> void:
	for i in 6:
		await get_tree().process_frame
	if out == "":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.linear_to_srgb()
	img.save_png("%s/%s.png" % [out, name])


func _run() -> void:
	var over: RunOverlay = main.run_overlay
	var run: RunState = main.run
	_check(_resting() and _drawing(over.title_screen.stage), "タイトルの間は、タイトルの 3D だけを描く")
	await _shot("title")
	over._title_shown = false
	run.skip_rewards()
	over.refresh()
	_check(over._map.is_visible_in_tree() and _resting() and _drawing(over._map), "マップの間は戦闘の 3D が休む")
	await _shot("map")
	main.open_bestiary()
	_check(_resting() and _drawing(main.bestiary) and not _drawing(over._map), "図鑑を重ねると、図鑑だけを描く")
	await _shot("bestiary")
	main.bestiary.close()
	_check(_resting() and _drawing(over._map), "図鑑を閉じると、マップへ戻る")
	run.screen = RunState.Screen.BATTLE
	over.refresh()
	_check(not _resting(), "戦闘に入ると 3D が戻る")
	await _shot("battle")
	run.screen = RunState.Screen.MAP
	over.refresh()
	_check(_resting() and _drawing(over._map), "もう一度マップを開くと休む")
	main.queue_free()
	await main.tree_exited
	_check(not _resting(), "画面を捨てると元へ戻る")
	print("結果: %s" % ("すべて通過" if _fail == 0 else "%d 件の失敗" % _fail))
	get_tree().quit(_fail)

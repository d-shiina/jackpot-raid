extends Node
## マップのスクロール・全体表示・書き込みの操作を、実際のマウスとキーの入力で確かめる。
## 使い方: godot --headless --path . --resolution 1920x1080 res://tests/map_route_check.tscn [-- <静止画の出力先>（要ディスプレイ） [duel] [only=名前,…]]
## duel を付けると、行き先のじゃんけんの画面だけを撮る。

var _out := ""
var _fail := 0
var _count := 0
var main: Node
var map: RunMap3D


func ok(cond: bool, what: String) -> void:
	_count += 1
	if not cond:
		_fail += 1
		printerr("FAIL: ", what)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
		DirAccess.make_dir_recursive_absolute(_out)
	if DisplayServer.get_name() == "headless":
		get_window().size = Vector2i(1920, 1080)   # 画面なしの起動は --resolution が効かない
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.seed_value = 20261222
	main.play_intro = false
	main.save_path = "user://map_route_check.dat"
	main.show_title = false
	add_child(main)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## カメラが止まるまで待つ。
func _settle() -> void:
	for i in 300:
		await get_tree().process_frame
		if map._view.distance_to(map._view_target) < 0.02 and is_equal_approx(map._zoom, map._zoom_target):
			break


func _shot(name: String) -> void:
	var only := Array(OS.get_cmdline_user_args()).slice(1).filter(func(a: String) -> bool: return a.begins_with("only="))
	if _out == "" or not only.is_empty() and not name in String(only[0]).trim_prefix("only=").split(","):
		return
	map._vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await _frames(3)
	await RenderingServer.frame_post_draw
	map._vp.render_target_update_mode = SubViewport.UPDATE_DISABLED   # 撮るとき以外は描かない（ソフトウェア描画だと遅い）
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.linear_to_srgb()
	img.save_jpg("%s/%s.jpg" % [_out, name], 0.92)


func _button(at: Vector2, b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = get_viewport().get_screen_transform() * at
	e.global_position = e.position
	e.button_index = b
	e.pressed = down
	Input.parse_input_event(e)
	await _frames(1)


func _move(from: Vector2, to: Vector2, held: MouseButtonMask) -> void:
	var e := InputEventMouseMotion.new()
	var x := get_viewport().get_screen_transform()
	e.position = x * to
	e.global_position = e.position
	e.relative = x.basis_xform(to - from)
	e.button_mask = held
	Input.parse_input_event(e)
	await _frames(1)


func _drag(points: Array, b: MouseButton) -> void:
	var mask := MOUSE_BUTTON_MASK_LEFT if b == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
	await _button(points[0], b, true)
	for i in range(1, points.size()):
		for k in 6:
			await _move(points[i - 1].lerp(points[i], k / 6.0), points[i - 1].lerp(points[i], (k + 1) / 6.0), mask)
	await _button(points[-1], b, false)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(1)


func _room(id: int) -> Vector2:
	return map.screen_of(map._rooms[id].pos)


## 出発点からボスまでの 1 本道（いつも最初の枝）。
func _path() -> Array[int]:
	var out: Array[int] = [map.order_ids[0]]
	while true:
		var links: Array = map._by_id(out[-1]).links
		if links.is_empty():
			return out
		out.append(int(links[0]))
	return out


func _run() -> void:
	var run: RunState = main.run
	run.skip_rewards()
	main._save_hold = false
	map = main.run_overlay._map
	await _frames(5)
	if _out != "":
		map._vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if OS.get_cmdline_user_args().has("duel"):
		await _duel()
		get_tree().quit(1 if _fail > 0 else 0)
		return
	await _settle()
	await _shot("1_start")
	var ahead: Array = map._rooms.keys().filter(func(id: int) -> bool: return Rect2(Vector2.ZERO, map.size).has_point(_room(id)))
	ok(ahead.size() > 8 and ahead.all(func(id: int) -> bool: return map.ink._tags.has(id)), "近くで見ても、見えている部屋すべてに種類の札が付く")
	ok(RunMap3D.TYPE_NAMES.keys().all(func(t: StringName) -> bool: return RunMap3D.TYPE_NOTES.has(t) and MapInk.TYPE_TINTS.has(t) and GameTheme.icon("map_%s" % t) != null), "どの種類にも、印と色と説明がある")
	var start := map._view
	await _button(size_mid(), MOUSE_BUTTON_WHEEL_UP, true)
	await _settle()
	ok(map._view.y < start.y - 3.0, "ホイールで奥へ進む")
	for i in 40:
		await _button(size_mid(), MOUSE_BUTTON_WHEEL_UP, true)
	await _settle()
	var boss: int = run.map.boss_id
	ok(Rect2(Vector2.ZERO, map.size).has_point(_room(boss)), "端までスクロールするとボスが見える")
	await _shot("2_boss")
	await _key(KEY_C)
	await _settle()
	ok(map._view.distance_to(start) < 0.1, "C でいまの場所へ戻る")
	var grabbed := map.floor_at(Vector2(960, 500))
	await _drag([Vector2(960, 500), Vector2(960, 800)], MOUSE_BUTTON_LEFT)
	ok(map.floor_at(Vector2(960, 800)).distance_to(grabbed) < 0.3, "つかんだ床がマウスについてくる")
	ok(run.current_id == -1 and not map._busy, "ドラッグでは進まない")
	await _key(KEY_M)
	await _settle()
	var inside := Rect2(Vector2.ZERO, map.size).grow(-10.0)
	ok(map._rooms.keys().all(func(id: int) -> bool: return inside.has_point(_room(id))), "全体を見ると、全部の部屋が画面に入る")
	await _shot("3_all")
	# 右ドラッグで、ボスまでの道に線を引く
	var path := _path()
	await _drag(path.map(_room), MOUSE_BUTTON_RIGHT)
	var mine := run.sketch.of_seat(1, 0)
	ok(mine.size() == 1 and mine[0].points.size() > 20, "右ドラッグで線が 1 本引ける")
	var last: Vector2 = mine[0].points[-1]
	ok(map.screen_of(RunMap3D._floor(last)).distance_to(_room(path[-1])) < 12.0, "線がなぞった所に付く")
	ok(run.current_id == -1, "線を引いても進まない")
	# 仲間の線
	for s in [1, 2]:
		var p := PackedVector2Array()
		for id in path.slice(0, 7):
			p.append(Vector2(map._rooms[id].pos.x + 1.1 * s, map._rooms[id].pos.z))
		run.sketch.apply(s, {"op": "add", "act": 1, "id": 1, "p": p})
	main.run_overlay.show_votes({1: {"node": path[0], "name": "あお"}, 2: {"node": map.order_ids[-1], "name": "きい"}})
	await _shot("4_all_lines")
	await _key(KEY_M)
	await _settle()
	await _shot("5_near_lines")
	ok(run.sketch.of_seat(1, 0)[0].points[-1] == last, "拡大しても線の位置は変わらない")
	# セーブと読み直し
	ok(main._load_run(), "書き込みのあとのセーブを読める")
	run = main.run
	await _frames(3)
	ok(run.sketch.of_seat(1, 0).size() == 1 and run.sketch.of_seat(1, 0)[0].points[-1] == last, "線がセーブに残る")
	# ペンと消しゴム
	await _key(KEY_P)
	await _drag([Vector2(700, 400), Vector2(1200, 420)], MOUSE_BUTTON_LEFT)
	ok(run.sketch.of_seat(1, 0).size() == 2, "ペンでは左ドラッグで線を引く")
	await _shot("6_pen")
	await _key(KEY_E)
	await _drag([Vector2(950, 350), Vector2(950, 470)], MOUSE_BUTTON_LEFT)
	ok(run.sketch.of_seat(1, 0).size() == 1, "なぞった線だけ消える")
	await _key(KEY_E)
	ok(map.tool == RunMap3D.Tool.HAND, "もう一度押すと手に戻る")
	await _key(KEY_Z)
	ok(run.sketch.of_seat(1, 0).is_empty(), "1 つ戻す")
	run.sketch.apply(1, {"op": "add", "act": 1, "id": 9, "p": PackedVector2Array([Vector2.ZERO, Vector2(1, -1)])})
	var others := run.sketch.of_seat(1, 1).size()
	map.clear_sketch()
	ok(others > 0 and run.sketch.of_seat(1, 1).size() == others, "全部消しても仲間の線は残る")
	ok(not run.sketch.apply(0, {"op": "add", "act": 1, "id": 2, "p": [1, 2]}) and not run.sketch.apply(0, {"op": "add", "act": 1, "id": 2, "p": PackedVector2Array([Vector2(NAN, 0)])}), "おかしな値は受け取らない")
	# クリックで進む
	await _key(KEY_C)
	await _settle()
	var goal := map.order_ids[0]
	var at: Vector2 = (map.ink._tags[goal] as Rect2).get_center()   # 札を押しても進める
	await _button(at, MOUSE_BUTTON_LEFT, true)
	await _button(at, MOUSE_BUTTON_LEFT, false)
	var limit := Time.get_ticks_msec() + 60000   # ソフトウェア描画では 1 コマに数秒かかることがある
	while run.current_id != goal and Time.get_ticks_msec() < limit:
		await get_tree().process_frame
	ok(run.current_id == goal, "クリックした部屋へ進む")
	DirAccess.remove_absolute("user://map_route_check.dat")
	print("map_route_check: %d checks, %d failed" % [_count, _fail])
	get_tree().quit(1 if _fail > 0 else 0)


## 部屋の知らせを手で作って、画面と手の選び方だけを見る（通信と勝敗は net_session_check）。
func _duel() -> void:
	var s: NetSession = main.online.session
	s.state = NetSession.State.RUN
	s.roster = {}
	for i in 3:
		s.roster[i] = NetSession._entry(["ダイキ", "ミナ", "そら"][i], "mage" if i == 1 else "explorer")
	s.votes = {0: map.order_ids[0], 1: map.order_ids[1], 2: map.order_ids[3]}
	s.votes_changed.emit()
	var base := {"phase": "pick", "seats": [0, 1, 2], "round": 1, "done": [1]}
	s.duel = base
	s.duel_changed.emit()
	var panel: RouteDuel = main.online.duel
	await _frames(4)
	await _shot("duel_1_pick")
	await _key(KEY_2)
	ok(panel._mine == 1 and run_votes_same(s), "数字キーで手を選び、票は変わらない")
	await _key(KEY_1)
	ok(panel._mine == 1, "手は 1 回だけ")
	s.duel = {"phase": "show", "seats": [0, 1, 2], "round": 1, "done": [0, 1, 2], "hands": {0: 1, 1: 2, 2: 2}, "auto": [2], "win": [0], "node": map.order_ids[0], "lot": -1}
	s.duel_changed.emit()
	await _frames(6)
	await _shot("duel_2_win")
	s.duel = {}
	s.duel_changed.emit()
	ok(not panel.visible, "決まると画面が消える")
	print("map_route_check duel: %d checks, %d failed" % [_count, _fail])


func run_votes_same(s: NetSession) -> bool:
	return s.votes[0] == map.order_ids[0]


func size_mid() -> Vector2:
	return map.size * 0.5

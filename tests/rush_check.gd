extends Node
## RUSH を画面で通す確認: F3 → 赤 7 を狙って突入 → HUD と文字が出る → RUSH 中は残りスピンが減らず敵が動かない
## → RUSH が終わると表示が消えて通常の進行へ戻る。スクリーンショットを <出力先> に保存する。
## 実行: godot --path . --resolution 1920x1080 res://tests/rush_check.tscn -- <出力先>

var _out := "/tmp/rush"
var _fail := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	var main: Node = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.seed_value = 20261221
	main.play_intro = false
	add_child(main)
	_run.call_deferred(main)


func _check(cond: bool, what: String) -> void:
	print("%s %s" % ["ok  " if cond else "FAIL", what])
	if not cond:
		_fail += 1


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.convert(Image.FORMAT_RGBAH)
		img.linear_to_srgb()
	img.convert(Image.FORMAT_RGB8)
	img.save_png("%s/%s.png" % [_out, name])


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await get_tree().process_frame


func _wait_ready(game: SlotGame, limit: float = 15.0) -> void:
	var waited := 0.0
	while not game.can_play() and game.battle.outcome == Battle.Outcome.ONGOING and waited < limit:
		await get_tree().create_timer(0.1).timeout
		waited += 0.1


## いま止めれば aim が有効ラインのどこかに止まるか。
func _lined(game: SlotGame, reel: int, t: int, aim: StringName) -> bool:
	var model := game.machine.reels[reel]
	var strip: ReelStrip = game.machine.config.strips[reel]
	var pos := model.pos_mk_at(t)
	var base := posmod((pos + ReelModel.MK - 1) / ReelModel.MK, model.strip_len)
	var target := base + game.provide_slip(reel, pos, base)
	for row in [-1, 0, 1]:
		if strip.symbol_at(target - row) == aim:
			return true
	return false


## 1 スピン。aim を指定すると、その絵柄が止まる瞬間を探して止める。
func _spin(main: Node, aim: StringName = &"") -> void:
	var game: SlotGame = main.game
	await _key(KEY_SPACE)
	await get_tree().create_timer(0.9).timeout
	for reel in 3:
		var cab: Cabinet3D = main.stage.cabinet
		var t := cab.now_usec()
		if aim != &"":
			for k in 4000:
				if _lined(game, reel, t + k * 1000, aim):
					t += k * 1000
					break
		while cab.now_usec() < t:
			await get_tree().process_frame
		game.machine.stop_reel(reel, t)
		await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout


func _run(main: Node) -> void:
	var game: SlotGame = main.game
	var b := game.battle
	b.enemy_hp = 100000
	b.player_hp = 100000
	var enemy_acts := [0]
	game.enemy_turn_resolved.connect(func(_e: Array) -> void: enemy_acts[0] += 1)
	await get_tree().create_timer(0.4).timeout
	_check(not main.rush_fx._panel.visible, "RUSH でないときは RUSH の HUD が出ない")
	game.force_jackpot = true
	await _spin(main, &"seven")
	_check(game.rush.is_active(), "赤 7 をそろえると RUSH に入る")
	await get_tree().create_timer(1.6).timeout
	await _shot("01_rush_enter")
	await _wait_ready(game)
	_check(main.rush_fx._panel.visible, "RUSH 中は RUSH の HUD が出る")
	_check(game.can_play() and game.phase == SlotGame.Phase.RUSH or game.can_play(), "RUSH 中はレバーを引ける")
	await _shot("02_rush_hud")
	# 文字の演出（突入・継続・復活・終了）を 1 つずつ出して撮る
	var samples := [
		{"type": &"rush_enter", "rank": 0, "reason": &"check"},
		{"type": &"continue_roll", "rank": 0, "bp": 7000, "success": true, "guaranteed": false},
		{"type": &"stock_consume", "stock": 1, "rank": 0},
		{"type": &"second_wind_start", "spins": 3, "from_rank": 0},
		{"type": &"rush_end", "reason": &"check", "chain": 7, "total_damage": 312, "max_rank": 0},
	]
	for i in samples.size():
		main.rush_fx.enter_delay = 0.0
		main.rush_fx.hold_scale = 30.0
		main.rush_fx.on_event(samples[i])
		main.rush_fx.flush()
		await get_tree().create_timer(1.2).timeout
		await _shot("banner_%d_%s" % [i, samples[i].type])
		main.rush_fx.on_lever()
	main.rush_fx.enter_delay = 0.9
	main.rush_fx.hold_scale = 1.0
	var left := game.spins_left
	var spins := 0
	var shot_cont := false
	while game.rush.is_active() and spins < 40 and b.outcome == Battle.Outcome.ONGOING:
		var was_rush := game.rush_spin_available()
		var acts: int = enemy_acts[0]
		await _spin(main)
		spins += 1
		if was_rush:
			_check(game.spins_left == left, "RUSH 中のスピンは残りスピンを減らさない（%d 回目）" % spins)
		if game.rush.is_active():
			_check(enemy_acts[0] == acts, "RUSH 中は敵が動かない（%d 回目）" % spins)
			if not shot_cont:
				shot_cont = true
				await get_tree().create_timer(0.2).timeout
				await _shot("03_rush_continue")
			var snap: Dictionary = game.rush.hud_snapshot()
			if int(snap.second_wind_left) > 0:
				await _shot("04_second_wind")
		await _wait_ready(game)
	print("     RUSH は %d スピンで終了。残りスピン %d" % [spins, game.spins_left])
	_check(not game.rush.is_active(), "RUSH が終わる")
	await _shot("05_rush_end")
	await _wait_ready(game)
	await get_tree().create_timer(2.2).timeout
	_check(not main.rush_fx._panel.visible, "RUSH が終わると RUSH の HUD が消える")
	_check(main.stage.backdrop.tint == Color.WHITE, "背景の色が元へ戻る")
	await _shot("06_after")
	# 終わったあとは通常の進行（残りスピンを使い切ると敵のターン）
	var acts2: int = enemy_acts[0]
	for i in 4:
		if enemy_acts[0] > acts2:
			break
		await _wait_ready(game)
		await _spin(main)
	await _wait_ready(game)
	_check(enemy_acts[0] == acts2 + 1, "RUSH のあと、残りスピンを使い切ると敵が行動する")
	get_tree().quit(_fail)

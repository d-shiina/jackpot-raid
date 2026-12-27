extends Node
## オンライン協力の通しの確認。本番の画面を 1 人ぶん起動し、部屋に入って自動で遊ぶ。人数ぶんのプロセスを同時に動かす（tests/online_play.sh）。
## 使い方: godot --headless --path . res://tests/online_play.tscn -- <host|アドレスか合言葉のファイル> <人数> <戦う回数> [quit=戦闘:ターン] [idle] [shots=出力先]
## 毎ターンの状態の合計を「SUM 戦闘 ターン 合計」で出す。全員の出力が同じなら、同じ戦闘を見ている。

var main: Node
var game: SlotGame
var args: PackedStringArray
var opts := {}
var size := 2
var goal := 2
var hosting := false
var seat := -1
var battles := 0
var spins := 0
var rushes := 0
var ults := 0
var _next := 0
var _was := false
var _printed := ""
var _ended := ""
var _rng := RandomNumberGenerator.new()
var _shot_done := {}
var _resyncs := 0


func _ready() -> void:
	args = OS.get_cmdline_user_args()
	hosting = args[0] == "host"
	size = int(args[1])
	goal = int(args[2])
	for a in args.slice(3):
		opts[a.get_slice("=", 0)] = a.get_slice("=", 1)
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.save_path = ""
	main.play_intro = false
	FxSettings.battle_tempo = FxSettings.BattleTempo.MINIMAL
	FxSettings.skip_long_fx = true
	add_child(main)
	await get_tree().process_frame
	game = main.game
	main.run_overlay.map_instant = not opts.has("shots")
	main.online.session.ended.connect(func(why: String) -> void: _ended = why)
	main.run_overlay.online_requested.emit()
	await get_tree().process_frame
	await _shot("entrance")
	var lobby: LobbyScreen = main.online.lobby
	var s: NetSession = main.online.session
	lobby._player_name = "主" if hosting else "仲間"
	if hosting:
		if opts.has("port"):
			s.host("主", "explorer", false, int(opts.port), false)
		else:
			lobby._host(true)
		while s.room_code == "":
			await get_tree().process_frame
		var f := FileAccess.open(str(opts.code), FileAccess.WRITE)
		f.store_string(s.room_code if not opts.has("port") else "127.0.0.1:%s" % opts.port)
		f.close()
	else:
		while not FileAccess.file_exists(args[0]):
			await get_tree().create_timer(0.2).timeout
		await get_tree().create_timer(0.3).timeout
		var code := FileAccess.get_file_as_string(args[0])
		s.join("仲間", "mage", code)
		while s.state != NetSession.State.LOBBY or not s.roster.has(s.my_seat):
			await get_tree().process_frame
		await _shot("lobby_guest")
		s.set_ready(true)
	while s.roster.size() < size or (hosting and not s.can_start()):
		await get_tree().process_frame
	lobby._refresh()
	await _shot("lobby_all")
	seat = s.my_seat
	_rng.seed = 100 + seat
	if hosting:
		s.start_run()
	while not main.run.shared:
		await get_tree().process_frame
	print("START %d" % main.run.seed_value)
	_was = true
	await _loop()


func _shot(name: String) -> void:
	if not opts.has("shots") or _shot_done.has(name):
		return
	_shot_done[name] = true
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if RenderInfo.linear_canvas(get_viewport()):
		img.linear_to_srgb()
	img.save_jpg("%s/%s.jpg" % [opts.shots, name], 0.9)


func _done(word: String) -> void:
	print("END %s seat=%d battles=%d spins=%d rush=%d ult=%d resyncs=%d act=%d node=%d" % [word, seat, battles, spins, rushes, ults, _resyncs, main.run.act, main.run.current_id])
	print("WAIT seat=%d route=%.1f prepare=%.1f turn=%.1f" % [seat, main.online.waits.route, main.online.waits.prepare, main.online.waits.turn])
	if hosting and word == "ok":
		await get_tree().create_timer(3.0).timeout   # 仲間が終わるまで部屋を残す
	get_tree().quit()


func _loop() -> void:
	while true:
		await get_tree().process_frame
		var run: RunState = main.run
		if not run.shared:
			await get_tree().process_frame
			print("BACK title=%s lobby=%s why=%s" % [main.run_overlay._title_shown, main.online.lobby.visible, _ended])
			await _shot("back")
			await _done("left")
			return
		if main.is_in_battle():
			await _battle()
			continue
		match run.screen:
			RunState.Screen.MAP:
				if battles >= goal:
					await _done("ok")
					return
				if not run.pending_reel_edit().is_empty():
					run.cancel_reel_edit()
				elif not main.online.session.duel.is_empty():
					var d: Dictionary = main.online.session.duel
					if d.phase == "pick" and _next < Time.get_ticks_msec():
						_next = Time.get_ticks_msec() + 700
						print("DUEL round %d" % d.round)
						main.online.duel.throw_hand(_rng.randi() % 3)
					await _shot("duel_%s" % d.phase)
				elif not main.online.session.votes.has(seat) and _next < Time.get_ticks_msec():
					_next = Time.get_ticks_msec() + 700
					var order: Array = main.run_overlay._map.order_ids
					main.run_overlay._map.travel_to(order[_rng.randi() % order.size()])
				if not main.online.session.votes.is_empty():
					await _shot("map_vote")
			RunState.Screen.REWARD:
				await _shot("reward")
				if not run.pending_reel_edit().is_empty():
					run.cancel_reel_edit()
				elif not run.rewards().is_empty() and not run.rewards()[0].get("taken", false) and not (run.rewards()[0].get("choices", []) as Array).is_empty():
					run.take_reward(0, _rng.randi() % (run.rewards()[0].choices as Array).size())
				if run.screen == RunState.Screen.REWARD and run.pending_reel_edit().is_empty():
					run.skip_rewards()
			RunState.Screen.SHOP, RunState.Screen.REST, RunState.Screen.TRIAL, RunState.Screen.WORKSHOP:
				run.leave()
			RunState.Screen.EVENT:
				if run.event_view().get("result_text", "") == "":
					run.choose_event(0)
				if not run.pending_reel_edit().is_empty():
					run.cancel_reel_edit()
				if run.screen == RunState.Screen.EVENT:
					run.leave()
			RunState.Screen.RUN_WON, RunState.Screen.RUN_LOST:
				await _shot("lost")
				await _done("ok" if run.screen == RunState.Screen.RUN_WON else "lost")
				return


func _battle() -> void:
	battles += 1
	var no: int = main.online.party.battle_no if main.online.party != null else 0
	print("BATTLE %d %s" % [battles, ",".join(game.battle.units.map(func(u: EnemyUnit) -> String: return "%s:%d" % [u.data.id, u.hp]))])
	var last := 0
	while main.is_in_battle():
		await get_tree().process_frame
		if main.online.party != null:
			_resyncs = maxi(_resyncs, main.online.party.resyncs)
		if game.battle.turn != last and game.phase != SlotGame.Phase.TURN_START:
			last = game.battle.turn
			print("SUM %d %d %d" % [battles, last, BattleSync.sum(game.battle)])
			if opts.get("quit", "") == "%d:%d" % [battles, last]:
				print("QUIT")
				get_tree().quit()
				return
		if last > 60:
			print("STUCK turns")
			get_tree().quit(1)
			return
		if main.presenter.active:
			if opts.has("shots") and main.presenter.director.in_field():
				await _shot("field")
			main.presenter.skip()
			continue
		if game.phase == SlotGame.Phase.PARTY_WAIT and opts.has("shots"):
			await _shot("wait")
		if opts.has("idle"):
			if game.phase == SlotGame.Phase.PLAYER_READY and main.online.waited > 1.0 and main.online.waited < 57.0:
				main.online.waited = 57.0   # 残り 3 秒まで進めて、自動で終わるのを見る
				await _shot("hurry")
			continue
		if game.phase == SlotGame.Phase.PLAYER_READY and _next < Time.get_ticks_msec():
			if seat == 1 and spins % 7 == 2:
				game.debug_enter_rush(1)   # RUSH の回転もまとめて送られるか
			main._need_release = false
			if spins % 4 == 1:
				game.debug_fill_mana()   # 必殺技もまとめて送られ、全員で同じ結果になるか
				ults += 1 if main.toggle_ultimate() else 0
			if main.stage.cabinet.pull_lever():
				spins += 1
				rushes += 1 if game.rush.is_active() else 0
				_next = Time.get_ticks_msec() + 350
				if last == 2 and spins % 2 == 0:
					main.online.session.emote(seat)
		elif game.phase in [SlotGame.Phase.SPINNING, SlotGame.Phase.REEL_STOPPING] and _next < Time.get_ticks_msec():
			await _shot("spin")
			for r in 3:
				if main.stage.cabinet.press_stop(r):
					_next = Time.get_ticks_msec() + 60 + _rng.randi() % 120
					break
	return

class_name OnlineRun
extends Node
## オンライン協力のランの進行役（docs/MULTIPLAYER.md 0.5 章）。部屋（NetSession）と、ゲーム本体（main_3d）をつなぐ。
## 行き先は全員の投票、戦闘は全員の戦い方がそろってから、ターンは全員の行動がそろってから進む。
## ここでは結果を計算しない。部屋から出たら、必ずタイトルへ戻す（1 人用のセーブには触れない）。

## ほかの全員がスピンを終えてから、残りを自動で終えるまでの秒。
const TURN_LIMIT := 60.0
## 残りの秒を大きく出し始めるところ。
const TURN_WARN := 45.0
const EMOTES: Array[String] = ["ナイス！", "たすけて！", "ちょっと待って", "いける！"]
const WHERE := {RunState.Screen.MAP: "道を選んでいる", RunState.Screen.BATTLE: "戦闘中", RunState.Screen.REWARD: "報酬を選んでいる",
	RunState.Screen.SHOP: "買い物をしている", RunState.Screen.REST: "休憩している", RunState.Screen.EVENT: "出来事に向き合っている",
	RunState.Screen.TRIAL: "目押しの試練に挑んでいる", RunState.Screen.WORKSHOP: "工房にいる",
	RunState.Screen.RUN_WON: "冒険の記録を見ている", RunState.Screen.RUN_LOST: "冒険の記録を見ている"}

var session: NetSession
var lobby: LobbyScreen
var hud: OnlineHud
## 行き先の票が並んだときの、じゃんけんの画面。
var duel: RouteDuel
## いまの戦闘のつなぎ。1 人だけになったら null。
var party: NetParty
## ゲーム本体（main_3d.gd）。
var main: Node
## ほかの全員が自分を待ち始めてからの秒。
var waited := 0.0

## このランで自分がほかの人を待った時間の合計（実時間の秒）。どこで待たせているかを測るだけで、進行には使わない。
var waits := {&"route": 0.0, &"prepare": 0.0, &"turn": 0.0}

var _leaving := false


func setup(p_main: Node, layer: CanvasLayer) -> void:
	main = p_main
	session = NetSession.new()
	add_child(session)
	session.snapshot_source = func() -> Dictionary: return BattleSync.snapshot(main.game.battle)
	session.started.connect(_on_started)
	session.decided.connect(_on_decided)
	session.votes_changed.connect(_show_votes)
	session.sketch_received.connect(func(seat: int, op: Dictionary) -> void: main.run.sketch.apply(seat, op))
	session.battle_ready.connect(_on_battle_ready)
	session.play_received.connect(func(seat: int, m: Dictionary) -> void:
		if party != null:
			party.on_play(seat, m))
	session.commit_received.connect(func(c: Dictionary) -> void:
		if party != null:
			party.on_commit(c))
	session.emoted.connect(func(seat: int, id: int) -> void:
		if id >= 0 and id < EMOTES.size():
			hud.say("%s：%s" % [_name(seat), EMOTES[id]], NetParty.seat_tint(seat)))
	session.left.connect(func(_seat: int, who: String) -> void: hud.say("%s が部屋を出た" % who, GameTheme.BAD))
	session.ended.connect(_back)
	hud = OnlineHud.new()
	hud.online = self
	layer.add_child(hud)
	duel = RouteDuel.new()
	duel.online = self
	layer.add_child(duel)
	session.duel_changed.connect(duel.sync)
	lobby = LobbyScreen.new()
	lobby.session = session
	layer.add_child(lobby)
	lobby.gear_changed.connect(func() -> void: main.run_overlay.collection_changed.emit())
	lobby.closed.connect(func() -> void: main.run_overlay.input_blocked = false)


## オンラインのランの途中か。
func active() -> bool:
	return session.state == NetSession.State.RUN and not _leaving


func _name(seat: int) -> String:
	return str(session.roster.get(seat, {}).get("name", "仲間"))


## タイトルから部屋の画面を開く。
func open_lobby(message: String = "") -> void:
	main.run_overlay.input_blocked = true
	lobby.top_depth = main.run.collection.open_depth(main.run.rules.depth_max) if main.run.collection != null else 0
	lobby.collection = main.run.collection
	lobby.catalog = main.run_overlay._catalog_or_load()
	lobby.rules = main.run.equipment_rules
	lobby.open(message)


# ---------------------------------------------------------------- ランの始まりと終わり

func _on_started(seed_value: int, depth: int) -> void:
	lobby.close()
	party = null
	for k: StringName in waits:
		waits[k] = 0.0
	# 部屋で選んだ主人公を、自分の見た目にする
	PlayerCharacter3D.selected = maxi(LobbyScreen.CHARACTERS.find(str(session.roster.get(session.my_seat, {}).get("character", ""))), 0)
	get_tree().set_group(PlayerCharacter3D.GROUP, &"data", load(PlayerCharacter3D.ROSTER[PlayerCharacter3D.selected]))
	main.start_online_run(seed_value, session.my_seat, depth)


## 自分から部屋を出る。
func quit() -> void:
	session.leave()
	_back("")


## 部屋が終わった。回っているリールを止めてから、タイトルへ戻す。
func _back(reason: String) -> void:
	if _leaving:
		return
	if not main.run.shared:
		if reason != "":
			open_lobby(reason)   # まだ出発していない（断られた・つながらなかった）
		return
	_leaving = true
	duel.sync()
	_show_votes()
	_close_party()
	var cab: Cabinet3D = main.stage.cabinet
	while cab.machine.state != SlotMachine.State.IDLE:
		_stop_reels()
		await get_tree().process_frame
	main.leave_online_run()
	_leaving = false
	if reason != "":
		open_lobby(reason)


func _close_party() -> void:
	if party != null:
		party.close()
		party = null
	main.game.party = null


# ---------------------------------------------------------------- 行き先と戦闘

func vote(node: int) -> void:
	session.vote(node)


func _show_votes() -> void:
	var all := {}
	for s: int in session.votes:
		all[s] = {"node": session.votes[s], "name": _name(s)}
	main.run_overlay.show_votes(all)


func _on_decided(node: int) -> void:
	main.run_overlay.go(node)


## 画面が変わった（待っている人に見せる）。
func on_screen(screen: int) -> void:
	session.set_where(WHERE.get(screen, ""))


## 戦闘のマスに着いた。自分の戦い方を配って、全員ぶんがそろうのを待つ。
func before_battle() -> void:
	hud.waiting = "仲間の準備を待っている"
	session.send_profile(NetProfile.of(main.game, main.run.hp))


func _on_battle_ready(battle_no: int, members: Dictionary) -> void:
	hud.waiting = ""
	_close_party()
	waited = 0.0
	if members.size() > 1:
		party = NetParty.open(main.game, battle_no, session.my_seat, members)
		party.outgoing.connect(session.send_play)
		main.game.party = party
	main.begin_online_battle()


# ---------------------------------------------------------------- 待たせすぎない

## いま、ほかの人を待っているところ。待っていなければ空。
func waiting_on() -> StringName:
	if not active():
		return &""
	if hud.waiting != "":
		return &"prepare"
	if main.run.screen == RunState.Screen.MAP and session.votes.has(session.my_seat):
		return &"route"
	if party != null and main.game.phase == SlotGame.Phase.PARTY_WAIT and not main.presenter.active:
		return &"turn"
	return &""


func _process(delta: float) -> void:
	var on := waiting_on()
	if on != &"":
		waits[on] += delta / maxf(Engine.time_scale, 0.01)
	var game: SlotGame = main.game
	var mine: bool = active() and party != null and main.is_in_battle() and party.waiting_for_me() \
			and game.phase in [SlotGame.Phase.PLAYER_READY, SlotGame.Phase.SPINNING, SlotGame.Phase.REEL_STOPPING, SlotGame.Phase.SPIN_RESULT]
	if not mine:
		waited = 0.0
		return
	waited += minf(delta / maxf(Engine.time_scale, 0.01), 0.5)
	if waited < TURN_LIMIT:
		return
	if game.phase == SlotGame.Phase.PLAYER_READY:
		game.force_end_turn()
	else:
		_stop_reels()


## 回っているリールを、目押しなしで止める。
func _stop_reels() -> void:
	var cab: Cabinet3D = main.stage.cabinet
	for r in SlotMachine.REEL_COUNT:
		cab.machine.stop_reel(r, cab.now_usec(), false)

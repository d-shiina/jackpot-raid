extends Node
## 協力（仲間はコンピューター）の表示の自動確認。headless で動く。
## 見せている HP が計算と合うか、仲間を待つ・待たずに進む・倒れる・起き上がる・負けるまで進行が止まらないか。
## 使い方: godot --headless --path . res://tests/party_check.tscn -- [flow|down|lose|wait …]（省くと全部。title はタイトルで人数を選ぶところだけ。単独で指定する）

const Pack := preload("res://tests/enemy_pack.gd")

var main: Node
var game: SlotGame
var failed := 0


func _ready() -> void:
	if OS.get_cmdline_user_args().has("title"):
		await _check_title()
		get_tree().quit(1 if failed > 0 else 0)
		return
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.seed_value = 11
	add_child(main)
	await frames(3)
	game = main.game
	var only := OS.get_cmdline_user_args()
	for name: String in ["wait", "flow", "down", "lose"]:
		if only.is_empty() or only.has(name):
			await call("_check_" + name)
	print("party_check: %d failed" % failed)
	get_tree().quit(1 if failed > 0 else 0)


func start(ids: Array, size: int = 4) -> void:
	game.party = Party.create(game, size)
	var pack := Pack.make(ids)
	game.start_battle(pack.list[0], pack)
	main.presenter.reset()
	main._update_turn_ui()
	await frames(2)


## 1 ターンを終わりまで進める（自分は回さず、貯めた役だけ）。
func turn(roles: Array) -> bool:
	for r: String in roles:
		var s := SpinAction.new()
		s.grade_percent = 100
		s.line_bonus = 1
		s.grades = [0, 0, 0]
		s.line_multipliers = PackedInt32Array([1])
		s.bolt_count = 1
		s.wins.assign([{"symbol": StringName(r), "line": 1, "multiplier": 1}])
		game.stock.add(s)
	var before := game.battle.turn
	if game.phase == SlotGame.Phase.PLAYER_READY:
		game.pass_turn()
	main.presenter.party.panel.finish_now()
	var n := 0
	while n < 4000:
		n += 1
		await get_tree().process_frame
		main.presenter.skip()
		if not main.presenter.active and (game.battle.outcome != Battle.Outcome.ONGOING or game.battle.turn > before and game.phase in [SlotGame.Phase.PLAYER_READY, SlotGame.Phase.PARTY_WAIT]):
			return true
		if game.phase == SlotGame.Phase.PARTY_WAIT:
			main.presenter.party.panel.finish_now()
	return false


func same(what: String) -> void:
	var p: BattlePresenter = main.presenter
	var good := p._player_hp == game.battle.player_hp
	for a in game.party.allies:
		good = good and p.party.panel.hp[a.member - 1] == a.game.battle.player_hp
	for u in game.battle.units:
		good = good and p._hp[u.index] == u.hp
	ok(good, what)


## 見せている途中の HP（計算の写し直しをする前）が、結果と同じところへ着くか。
func watch() -> void:
	var p: BattlePresenter = main.presenter
	var shown := func(when: String) -> void:
		var want: Array[int] = []
		for a in game.party.allies:
			want.append(a.game.battle.player_hp)
		var enemies: Array[int] = []
		for u in game.battle.units:
			enemies.append(u.hp)
		ok(p._hp == enemies, "%s: 演出が着いた敵の HP が計算と同じ %s / %s" % [when, p._hp, enemies])
		ok(p.party.panel.hp == want and p._player_hp == game.battle.player_hp, "%s: 演出が着いた全員の HP が計算と同じ %s / %s、自分 %d / %d" % [when, p.party.panel.hp, want, p._player_hp, game.battle.player_hp])
	p.before_sync = shown


func _check_wait() -> void:
	await start(["mosslim"])
	var panel: PartyPanel = main.presenter.party.panel
	ok(panel.visible and panel.hp.size() == 3, "仲間 3 人の札が出る")
	ok(main.stage.field.mates.size() == 3, "戦場に仲間が 3 人並ぶ")
	var hp := game.battle.enemy_hp
	game.pass_turn()
	await frames(2)
	ok(game.phase == SlotGame.Phase.PARTY_WAIT and panel.waiting, "自分が終えても、仲間が回している間は待つ")
	ok(game.battle.enemy_hp == hp, "待っている間は何も反映しない")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_D
	key.pressed = true
	Input.parse_input_event(key)
	await frames(2)
	ok(panel.watching >= 0, "D で見る仲間が替わる")
	key = InputEventKey.new()
	key.physical_keycode = KEY_ENTER
	key.pressed = true
	Input.parse_input_event(key)
	await frames(3)
	ok(game.phase != SlotGame.Phase.PARTY_WAIT, "Enter で待たずに進む")
	game.party = null
	game.start_battle(load("res://data/enemies/mosslim.tres"))
	main.presenter.reset()
	await frames(2)
	ok(not panel.visible and main.stage.field.mates.is_empty(), "1 人に戻すと仲間の表示が消える")


## タイトルの「人数」で 4 人を選び、ランの戦闘に仲間が並ぶまで。セーブから戻しても 4 人のまま。
func _check_title() -> void:
	var path := "user://party_check_save.dat"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".collection"))
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.play_intro = false
	main.save_path = path
	add_child(main)
	await frames(3)
	var ov: RunOverlay = main.run_overlay
	var find := func(text: String) -> Button:
		for b: Button in ov.find_children("*", "Button", true, false):
			if b.text.begins_with(text) and b.is_visible_in_tree():
				return b
		return null
	for i in 3:
		(find.call("人数") as Button).pressed.emit()
	ok(ov.party_size == 4 and (find.call("人数") as Button).text.contains("4 人"), "タイトルで 4 人を選べる")
	if DisplayServer.get_name() != "headless":
		await frames(3)
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if RenderInfo.linear_canvas(get_viewport()):
			img.convert(Image.FORMAT_RGBAH)
			img.linear_to_srgb()
		img.convert(Image.FORMAT_RGB8)
		img.save_jpg("/tmp/party_title.jpg", 0.9)
	(find.call("はじめる") as Button).pressed.emit()
	await frames(3)
	game = main.game
	ok(main.run.party_size == 4 and game.party != null and game.party.allies.size() == 3, "4 人のランが始まる")
	main._save_run()
	ok(main._load_run() and main.run.party_size == 4 and game.party != null, "セーブから戻しても 4 人")
	main.run.screen = RunState.Screen.BATTLE
	main.run.enemy = load("res://data/enemies/mosslim.tres")
	main._begin_run_battle()
	await frames(3)
	ok(main.stage.field.mates.size() == 3 and main.presenter.party.panel.visible, "ランの戦闘に仲間が並ぶ")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".collection"))


func _check_flow() -> void:
	await start(["gear_rat", "lamp_wisp"])
	watch()
	for i in 6:
		if game.battle.outcome != Battle.Outcome.ONGOING:
			break
		ok(await turn([["sword", "bolt", "shield"], ["seven", "gem", "heart"], ["skull", "wild", "bolt"]][i % 3]), "%d ターン目が終わる" % (i + 1))
		same("%d ターン目のあと、表示と計算が同じ" % (i + 1))
	main.presenter.before_sync = Callable()


func _check_down() -> void:
	await start(["fate_warden"])
	game.party.allies[0].game.battle.player_hp = 1
	game.battle.player_hp = 1
	game.battle.player_block = 0
	for i in 6:
		for u in game.battle.units:
			u.hp = u.max_hp   # 仲間が先に倒してしまうと、自分が倒れるところを確かめられない
		await turn([])
		if game.battle.fallen:
			break
		game.battle.player_hp = mini(game.battle.player_hp, 1)
		game.battle.player_block = 0
	ok(game.battle.fallen, "自分が倒れる")
	ok(game.battle.outcome == Battle.Outcome.ONGOING, "仲間が立っていれば続く")
	ok(await turn([]), "倒れたまま、仲間だけで 1 ターン進む")
	same("倒れている間も表示と計算が同じ")
	for u in game.battle.units:
		u.hp = 1
	ok(await turn([]), "仲間がとどめを刺す")
	ok(game.battle.outcome == Battle.Outcome.WIN and game.battle.player_hp > 0, "勝つと起き上がる（HP %d）" % game.battle.player_hp)
	ok(absf(main.stage.field.ally.rotation.x) < 0.01, "起き上がった姿に戻る")


func _check_lose() -> void:
	await start(["fate_warden"])
	game.battle.player_hp = 1
	for a in game.party.allies:
		a.game.battle.player_hp = 1
	for i in 12:
		for u in game.battle.units:
			u.hp = u.max_hp   # 仲間の出目しだいで先に倒してしまうと、負けを確かめられない
		for b in game.battle.everyone():
			b.player_hp = mini(b.player_hp, 1)
			b.player_block = 0
		ok(await turn([]), "%d ターン目が終わる" % (i + 1))
		if game.battle.outcome != Battle.Outcome.ONGOING:
			break
	ok(game.battle.outcome == Battle.Outcome.LOSE and game.phase == SlotGame.Phase.DEFEAT, "全員が倒れたら敗北（結果 %d、進行 %d、敵 %s）" % [game.battle.outcome, game.phase, str(game.battle.units.map(func(u: EnemyUnit) -> int: return u.hp))])


func ok(cond: bool, what: String) -> void:
	print("%s %s" % ["ok  " if cond else "FAIL", what])
	failed += 0 if cond else 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

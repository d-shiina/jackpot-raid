extends Node
## 複数の敵の表示の自動確認（画面なしで動く）。いろいろな編成で数ターン戦い、見せている HP・倒れた敵・狙いが計算と合うかを見る。
## 使い方: godot --headless --path . res://tests/enemies_check.tscn

const PACKS := [["gear_rat", "gear_rat", "lamp_wisp"], ["moss_crab", "lamp_wisp"], ["scrap_golem", "float_eye"], ["clock_bird", "moss_crab"],
	["mimic"], ["fate_warden"], ["odds_eater"], ["time_executor"], ["mol"], ["ordia"]]
const ROLES: Array[StringName] = [&"sword", &"bolt", &"skull", &"wild", &"shield", &"heart", &"gem", &"bar", &"seven", &"rainbow_seven"]

var main: Node
var _fails := 0
var _count := 0


func _ready() -> void:
	main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	main.seed_value = 5
	add_child(main)
	await frames(3)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261223
	for ids: Array in PACKS:
		await _fight(ids, rng)
	print("enemies_check: %d checks, %d failed" % [_count, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _fight(ids: Array, rng: RandomNumberGenerator) -> void:
	var game: SlotGame = main.game
	var p: BattlePresenter = main.presenter
	var pack: RefCounted = preload("res://tests/enemies_look.gd").Pack.new()
	for id: String in ids:
		pack.list.append(load("res://data/enemies/%s.tres" % id))
	game.start_battle(pack.list[0], pack)
	p.reset()
	main.hud.sync(game.battle)
	var name := "・".join(PackedStringArray(ids))
	_check(main.stage.field.count == ids.size(), "%s: 敵が %d 体並ぶ" % [name, ids.size()])
	var hp_ok := true
	var down_ok := true
	var focus_ok := true
	for turn in 5:
		if game.battle.outcome != Battle.Outcome.ONGOING:
			break
		game.battle.player_hp = game.battle.player_max_hp   # 表示の確認なので倒れないようにする
		main._cycle_target(1)
		focus_ok = focus_ok and main.stage.field.focus == game.battle.target and game.battle.target_unit().alive()
		for i in 3:
			var a := SpinAction.new()
			a.grades = [rng.randi_range(0, 3), rng.randi_range(0, 3), rng.randi_range(0, 3)]
			a.line_multipliers = PackedInt32Array([1])
			a.bolt_count = 1
			if rng.randf() < 0.8:
				a.wins.assign([{"symbol": ROLES[rng.randi_range(0, ROLES.size() - 1)], "line": 1, "multiplier": 1}])
			game.stock.add(a)
		game.pass_turn()
		var left := 60.0
		while left > 0.0 and (p.active or not game.phase in [SlotGame.Phase.PLAYER_READY, SlotGame.Phase.VICTORY, SlotGame.Phase.DEFEAT]):
			p.skip()
			await get_tree().process_frame
			left -= get_process_delta_time()
		_check(left > 0.0, "%s: ターン %d が終わる" % [name, turn + 1])
		await frames(2)
		for u in game.battle.units:
			hp_ok = hp_ok and p._hp[u.index] == u.hp
			down_ok = down_ok and p._downed[u.index] == (not u.alive())
	_check(hp_ok, "%s: 見せている HP が計算と一致" % name)
	_check(down_ok, "%s: 倒れた敵だけが崩れる" % name)
	_check(focus_ok, "%s: 狙いは生きている敵だけ、構図の中心と一致" % name)


func _check(ok: bool, what: String) -> void:
	_count += 1
	if not ok:
		_fails += 1
		print("FAIL ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

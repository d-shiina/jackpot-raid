extends SceneTree
## 役の一覧（RoleTable）の数字が、本番の回転の結果と同じになることの自動テスト（描画なし）。
## 使い方: godot --headless --path . -s tests/test_role_table.gd   （約 1 分。-- explorer のように渡すと、その主人公だけ）

var _fail := 0
var _count := 0


func _initialize() -> void:
	_test_basics()
	var args := OS.get_cmdline_user_args()
	for who in (args if args.size() > 0 else PackedStringArray(["", "explorer", "mage", "sakai"])):
		_test_same_as_spins(who)
	_test_speed()
	print("%d checks, %d failed" % [_count, _fail])
	quit(1 if _fail > 0 else 0)


func _check(cond: bool, what: String) -> void:
	_count += 1
	if not cond:
		_fail += 1
		printerr("FAIL: ", what)


func _game(seed_value: int) -> SlotGame:
	return SlotGame.new(SlotMachine.new(load("res://data/slot_config.tres")), load("res://data/game_rules.tres"), RngService.new(seed_value),
			load("res://data/rush_rules.tres"), load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))


func _row(g: SlotGame, s: StringName) -> Dictionary:
	return RoleTable.line(g, s)


## 何も持っていないときの値と、強化・封印・上限の反映。読むだけで、戦闘の状態は変わらない。
func _test_basics() -> void:
	var g := _game(1)
	var before := var_to_str([g.battle.player_hp, g.battle.enemy_hp, g.battle.gem_stacks, g.hero.chain_stage, g.stock.actions.size(), g.rng.game.state])
	var want := {&"sword": 6, &"shield": 6, &"heart": 5, &"bolt": 9, &"skull": 14, &"gem": 25, &"wild": 12, &"bar": 20, &"seven": 40, &"rainbow_seven": 60}
	for r in RoleTable.lines(g):
		_check(r.value == want[r.symbol] and r.base == want[r.symbol], "%s の基本値 %d" % [r.symbol, r.value])
		for t: String in [RoleTable.text(r), RoleTable.resonance_text(g, r.symbol), RoleTable.full_text(g, r.symbol)]:
			_check(t != "", "%s の文: %s" % [r.symbol, t])
	_check(var_to_str([g.battle.player_hp, g.battle.enemy_hp, g.battle.gem_stacks, g.hero.chain_stage, g.stock.actions.size(), g.rng.game.state]) == before, "一覧を作っても状態は変わらない")
	g.battle.gem_stacks = 2
	_check(_row(g, &"sword").value == 9, "宝石 2 段で剣 6 → 9")
	g.battle.gem_stacks = 8
	_check(_row(g, &"gem").value == 0, "宝石は上限で増えない")
	g.battle.gem_stacks = 0
	g.battle.sealed = {"role": &"sword", "turns": 1, "unit": 0}
	_check(RoleTable.text(_row(g, &"sword")) == "封印中", "奪われた役は封印中")


## 実際に回して、1 ラインだけそろった回転の効果を、直前の一覧と比べる。
func _test_same_as_spins(who: String) -> void:
	var g := _game(20261224)
	if who != "":
		g.set_character(CharacterKit.load_id(who))
		g.start_battle()
	var got := [{}]
	g.turn_resolved.connect(func(r: Dictionary) -> void: got[0] = r)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var t := 0
	var seen := {}
	var compared := 0
	var rushed := 0
	g.debug_enabled = true
	for n in 500:
		if g.battle.outcome != Battle.Outcome.ONGOING:
			g.start_battle()
		g.battle.player_hp = g.battle.player_max_hp / 2
		for u in g.battle.units:
			u.max_hp = 1 << 30
			u.hp = u.max_hp
		g.gauge.mana = 10 if n % 9 == 0 else g.gauge.mana
		if n % 9 == 0:
			g.release_fate()
		if g.battle.gem_stacks > 3:
			g.battle.gem_stacks = 0
		if n % 60 == 30 and g.debug_enter_rush(0):
			rushed += 1
		g.aim_target = &""
		var ready := {}
		for s in RoleTable.roles(g):
			for grade in [100, 108, 116, 125, 133, 141, 150]:
				ready[[s, grade]] = RoleTable.line(g, s, grade).value
		t += 1000000
		if not g.machine.lever_on(t):
			_check(false, "レバーを引けない（%s %d）" % [who, n])
			return
		t += 800000
		for r in 3:
			t += rng.randi_range(150000, 900000)
			g.machine.stop_reel(r, t)
		t += 3000000
		g.machine.advance(t)
		var res: Dictionary = got[0]
		var a: SpinAction = res.action
		if a.wins.size() != 1 or not a.resonances.is_empty() or not a.full_board.is_empty() or not a.snipe.is_empty() or not a.triggers.is_empty():
			continue
		var s: StringName = a.wins[0].symbol
		if s == &"bolt" and a.bolt_count != RoleTable.BOLTS:
			continue
		var value := 0
		for e: Dictionary in res.player_events:
			if int(e.get("line", -1)) != a.wins[0].line:
				continue
			match e.type:
				&"damage_enemy": value += int(e.amount) + int(e.blocked)
				&"block": value += int(e.amount)
				&"heal": value += int(e.amount) + int(e.get("over", 0))
				&"gem": value += int(e.amount) * 25
		compared += 1
		seen[s] = int(seen.get(s, 0)) + 1
		var grade := 100 if g.rules.is_bonus(s) else a.grade_percent
		_check(ready[[s, grade]] == value, "%s %d 回転目 %s（目押し %d%%%s）: 一覧 %s / 本番 %d" % [who, n, s, grade, "、RUSH" if a.rush else "", ready.get([s, grade]), value])
	print("%s: %d 回転を比較 %s" % [who if who != "" else "なし", compared, seen])
	_check(compared > 50 and seen.size() >= 6 and rushed > 2, "比べた回転が足りる")


func _test_speed() -> void:
	var g := _game(3)
	var from := Time.get_ticks_usec()
	for i in 50:
		RoleTable.lines(g)
	print("一覧 1 回 %.2f ms" % ((Time.get_ticks_usec() - from) / 50000.0))

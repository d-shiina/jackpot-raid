extends SceneTree
## 戦闘報酬の「強化」・自動配置・整備所の並べ替え・店の品ぞろえのテスト。
## godot --headless --path . -s tests/test_rewards.gd

var _failed := 0
var _count := 0


func _initialize() -> void:
	_test_boost()
	_test_places()
	_test_arrange()
	_test_shop_and_elite()
	print("rewards: %d checks, %d failed" % [_count, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, text: String) -> void:
	_count += 1
	if not ok:
		_failed += 1
		print("NG  ", text)


func _game(s: int) -> SlotGame:
	var m := SlotMachine.new(load("res://data/slot_config.tres"))
	var g := SlotGame.new(m, load("res://data/game_rules.tres"), RngService.new(s), load("res://data/rush_rules.tres"),
		load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	return g


func _run(s: int, hero: StringName = &"") -> RunState:
	var run := RunState.new()
	run.collection = Collection.new()
	run.character_id = hero
	run.start(s, _game(s))
	return run


func _symbols(b: ReelBuild) -> Array:
	return range(b.reel_count()).map(func(r: int) -> Array: return b.display_symbols(r))


func _levels(b: ReelBuild) -> int:
	var n := 0
	for reel: Array in b.reels:
		for c: ReelCell in reel:
			n += c.upgrade_level
	return n


## 強化は選んだその場で効き、改造待ちを残さない。
func _test_boost() -> void:
	var seen := {}
	for s in 60:
		var run := _run(100 + s, &"mage" if s % 2 == 1 else &"explorer")
		run.screen = RunState.Screen.REWARD
		run._rewards = [run._boost_reward()] as Array[Dictionary]
		var ch: Array = run.rewards()[0].choices
		_check(ch.size() == 3, "3 択")
		var labels := ch.map(func(c: Dictionary) -> String: return c.label)
		_check(labels[0] != labels[1] and labels[1] != labels[2] and labels[0] != labels[2], "同じ品が並ばない（%s）" % str(labels))
		var i := s % 3
		var c: Dictionary = ch[i]
		seen[c.kind] = int(seen.get(c.kind, 0)) + 1
		var before := run.game.build.copy()
		var gold := run.gold
		var gear := 0
		for k in run.loadout.upgrades:
			gear += int(run.loadout.upgrades[k])
		var state := run.rng.state
		var r := run.take_reward(0, i)
		_check(r.ok and run.screen == RunState.Screen.MAP and run.pending_reel_edit().is_empty(), "%s: 1 回で終わる" % c.label)
		_check(run.rng.state == state, "%s: 施す場所は乱数で決めない" % c.label)
		var b := run.game.build
		match c.kind:
			&"upgrade":
				var room := AutoPlacer.upgrade_cells(run.game, before, c.role, 99).size()   # 少ない絵柄は、あるコマの数だけ
				_check(_levels(b) == mini(run.rules.boost_upgrade_cells, room) and _symbols(b) == _symbols(before), "%s: 段階の合計 %d" % [c.label, _levels(b)])
				var per := b.reels.map(func(x: Array) -> int: return x.filter(func(q: ReelCell) -> bool: return q.upgrade_level > 0).size())
				_check(per.max() - per.min() <= 1, "%s: リールに均等に配る（%s）" % [c.label, str(per)])
			&"enchant":
				var n := 0
				for reel: Array in b.reels:
					n += reel.filter(func(q: ReelCell) -> bool: return q.enchantment_id == c.arg).size()
				_check(n == 1, "%s: 1 コマに刻む" % c.label)
			&"evolve":
				_check(range(3).map(func(x: int) -> Array: return b.role_strips()[x].symbols) == range(3).map(func(x: int) -> Array: return before.role_strips()[x].symbols) and _symbols(b) != _symbols(before), "%s: 役は変わらず、絵柄が進化する" % c.label)
			&"gold":
				_check(run.gold > gold, "ゴールド")
			&"forge":
				var after := 0
				for k in run.loadout.upgrades:
					after += int(run.loadout.upgrades[k])
				_check(after == gear + 1, "部位強化 +1")
			&"material":
				_check(int(run.collection.materials.get(c.arg, 0)) == 1, "素材")
	_check(seen.has(&"upgrade") and seen.has(&"evolve") and seen.has(&"enchant") and not seen.has(&"forge") and not seen.has(&"material"), "リールと戦い方の種類が出て、装備と素材は出ない（%s）" % str(seen))
	# 保存して読み直しても受け取れる
	var run := _run(7)
	run.screen = RunState.Screen.REWARD
	run._rewards = [run._boost_reward()] as Array[Dictionary]
	var g2 := _game(7)
	var back := RunState.from_dict(JSON.parse_string(JSON.stringify(run.to_dict())), g2)
	_check(back.take_reward(0, 1).ok and back.screen == RunState.Screen.MAP, "読み直したあとも受け取れる")


## 自動配置: 均等は少ないリールへ離して、連続は 3 つ続きを作る。どちらも既存のコマを消さない。
func _test_places() -> void:
	var g := _game(1)
	g.start_run()
	for sym: StringName in [&"sword", &"bolt", &"heart", &"shield", &"gem", &"vampire_sword"]:
		var role := g.catalog.role_of(sym)
		var counts := range(3).map(func(r: int) -> int: return int(g.build.role_counts(r).get(role, 0)))
		for mode: StringName in [AutoPlacer.EVEN, AutoPlacer.CLUSTER]:
			var list := AutoPlacer.places(g, g.build, sym, mode)
			if list.is_empty():
				_check(counts.min() >= g.build_rules.max_same_symbol, "%s: 置けないのは上限のときだけ" % sym)
				continue
			_check(str(list) == str(AutoPlacer.places(g, g.build, sym, mode)), "同じ結果になる")
			var c := list[0]
			var ed := ReelBuildEditor.new(g.build_rules, g.rules, g.base_config)
			ed.begin(g.build, &"debug", false)
			_check(ed.add(c.reel, c.at, sym).ok, "%s %s: 置ける" % [sym, mode])
			var m := ReelCompare.reel_metrics(ed.draft.role_strips()[c.reel].symbols, role, 18.0)
			if mode == AutoPlacer.EVEN:
				_check(counts[c.reel] == counts.min(), "%s 均等: 少ないリールへ（%s → %d）" % [sym, str(counts), c.reel])
				_check(c.loss == 0, "%s 均等: 既存の並びを崩さない" % sym)
			else:
				_check(c.run >= 2 and m.max_run >= c.run, "%s 連続: 続きができる（%d）" % [sym, c.run])
	# 末尾と先頭はつながっている
	var b := g.build.copy()
	var cells: Array = b.reels[0]
	for i in cells.size():
		(cells[i] as ReelCell).symbol_id = &"blank" if i % 2 == 0 else &"shield"
	(cells[0] as ReelCell).symbol_id = &"sword"
	(cells[cells.size() - 1] as ReelCell).symbol_id = &"sword"
	for r in [1, 2]:
		for c: ReelCell in b.reels[r]:
			if c.symbol_id == &"sword":
				c.symbol_id = &"heart"
	var top := AutoPlacer.places(g, b, &"sword", AutoPlacer.CLUSTER)[0]
	_check(top.reel == 0 and top.at == 0 and top.run == 3, "末尾と先頭をまたいで 3 つ続ける（%s）" % str(top))


## 整備所: 入れ替えだけを、決まった回数まで。1 手ずつ戻せる。
func _test_arrange() -> void:
	for mode: StringName in [AutoPlacer.CLUSTER, AutoPlacer.EVEN]:
		var run := _run(40)
		var g := run.game
		g.build_rules = g.build_rules.duplicate()
		run.screen = RunState.Screen.REST
		run._rest_done = false
		run.gold = 650
		var before := _symbols(g.build)
		var spots0 := _spots(g, g.build)
		var bonds0 := AutoPlacer.bonds_of(g, g.build)
		var r := run.rest(&"arrange")
		_check(r.ok and r.has("reel_edit"), "整備所を選ぶと並べ替え待ち")
		var s := ReelEditSession.open(g, r.reel_edit, run)
		var t := Time.get_ticks_msec()
		var n := s.auto_arrange(mode)
		print("arrange %s: %d moves, %d ms, spots %d -> %d, bonds %d -> %d" % [mode, n, Time.get_ticks_msec() - t, spots0, _spots(g, s.draft()), bonds0, AutoPlacer.bonds_of(g, s.draft())])
		_check(n > 0 and n < 64, "%s: %d 手" % [mode, n])
		var price := g.build_rules.workshop_bond_price
		_check(s.arrange_cost() <= run.gold and s.arrange_cost() == maxi(AutoPlacer.bonds_of(g, s.draft()) - bonds0, 0) * price, "%s: 払える範囲で並べる（%d ゴールド）" % [mode, s.arrange_cost()])
		if mode == AutoPlacer.CLUSTER:
			_check(AutoPlacer.bonds_of(g, s.draft()) > bonds0 and _spots(g, s.draft()) > spots0, "連続: つながりと縦役が増える")
		for x in 3:
			_check(_sorted(s.draft().display_symbols(x)) == _sorted(before[x]), "コマの中身は変わらない")
			for i in g.build.length(x):
				if g.rules.is_bonus(g.build.cell_at(x, i).symbol_id):
					_check(s.draft().cell_at(x, i).symbol_id == g.build.cell_at(x, i).symbol_id, "ボーナス絵柄は動かない")
		_check(_symbols(g.build) == before, "確定するまで本物は変わらない")
		s.undo()
		_check(s.editor.history.size() == n - 1, "1 手戻せる")
		s.redo()
		while s.check_state() == &"checking":
			OS.delay_msec(10)
		var cost := s.arrange_cost()
		_check(s.commit().ok and run.gold == 650 - cost and _symbols(g.build) != before and run.screen == RunState.Screen.MAP and run.pending_reel_edit().is_empty(), "確定できる")
	# 足りなければ確定できず、何も変わらない
	var poor := _run(42)
	poor.screen = RunState.Screen.REST
	poor._rest_done = false
	poor.rest(&"arrange")
	poor.gold = 9999
	var ps := ReelEditSession.open(poor.game, poor.pending_reel_edit(), poor)
	ps.auto_arrange(AutoPlacer.CLUSTER)
	poor.gold = ps.arrange_cost() - 1
	var kept := _symbols(poor.game.build)
	ps.editor.kick_checked = true
	_check(not poor.commit_reel_editor(poor.game, ps.editor).ok and _symbols(poor.game.build) == kept and poor.gold == ps.arrange_cost() - 1, "ゴールドが足りなければ確定できない")
	ps.close()
	# ほかの操作は受け付けない
	var run := _run(41)
	run.screen = RunState.Screen.REST
	run._rest_done = false
	run.rest(&"arrange")
	var ed := run.game.begin_reel_edit(&"workshop")
	ed.add(0, 1, &"heart")
	_check(not run.commit_reel_editor(run.game, ed).ok, "整備所で絵柄は足せない")


func _sorted(a: Array) -> Array:
	var b := a.map(func(x: StringName) -> String: return String(x))
	b.sort()
	return b


func _spots(g: SlotGame, b: ReelBuild) -> int:
	var n := 0
	for d in ResonanceReport.spots(b.role_strips(), g.rules, g.resonance_rules):
		for k in d:
			n += (d[k] as PackedInt32Array).size()
	return n


func _test_shop_and_elite() -> void:
	for s in 12:
		var run := _run(200 + s)
		run.screen = RunState.Screen.SHOP
		run._make_shop()
		var kinds := run.shop_items().filter(func(x: Dictionary) -> bool: return x.kind == &"reel").map(func(x: Dictionary) -> StringName: return x.kind_offer)
		for k: StringName in [&"add_symbol", &"add_special", &"remove", &"exchange"]:
			_check(kinds.has(k), "店に %s が並ぶ（%s）" % [k, str(kinds)])
		_check(kinds.has(&"upgrade") or kinds.has(&"evolve"), "店に強化か進化が並ぶ")
		run.gold = 9999
		for i in run.shop_items().size():
			var it := run.shop_items()[i]
			if it.get("kind_offer", &"") == &"exchange":
				var r := run.buy(i)
				var len0 := run.game.build.length(0)
				var at := range(len0).filter(func(x: int) -> bool: return run.game.build.cell_at(0, x).symbol_id == &"blank" or not run.game.rules.is_bonus(run.game.build.cell_at(0, x).symbol_id))
				var done := false
				for x: int in at:
					if run.apply_reel_edit(run.game, {"reel": 0, "index": x}).ok:
						done = true
						break
				_check(r.ok and (done or int(run.game.build.role_counts(0).get(it.arg, 0)) >= 4) and run.game.build.length(0) == len0, "交換はコマ数を変えない（%s）" % it.label)
				break
		var e := run._reel_reward(0, run.rules.elite_reel_weights)
		_check((e.choices as Array).all(func(c: Dictionary) -> bool: return c.kind in [&"add_special", &"enchant"]), "強敵の改造は特殊絵柄か刻印")

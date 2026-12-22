extends SceneTree
## 絵柄マーキングの自動テスト（描画なし。docs/SYMBOL_MARKING.md）。
## 使い方: godot --headless --path . -s tests/test_marking.gd [-- 回転数]

const SEED := 20261222

var _fail := 0
var _count := 0
var _set: SymbolSet = load("res://data/symbol_set.tres")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_test_state()
	_test_lock()
	_test_strips()
	_test_future_scopes()
	_test_info()
	_test_no_leak()
	_test_players()
	_test_same_result(int(args[0]) if args.size() > 0 else 4000)
	print("%d checks, %d failed" % [_count, _fail])
	quit(1 if _fail > 0 else 0)


func _check(cond: bool, what: String) -> void:
	_count += 1
	if not cond:
		_fail += 1
		printerr("FAIL: ", what)


func _game(seed_value: int = SEED) -> SlotGame:
	return SlotGame.new(SlotMachine.new(load("res://data/slot_config.tres")), load("res://data/game_rules.tres"), RngService.new(seed_value),
			load("res://data/rush_rules.tres"), load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))


func _test_state() -> void:
	var m := SymbolMarking.new()
	var n := [0]
	m.changed.connect(func() -> void: n[0] += 1)
	_check(m.is_empty() and m.symbols_for(0).is_empty(), "初期状態は未指定")
	_check(m.toggle(&"sword") and m.has_mark(&"sword"), "指定できる")
	for r in 3:
		_check(m.symbols_for(r) == ([&"sword"] as Array[StringName]), "全リール共通（リール %d）" % r)
	_check(m.toggle(&"seven") and m.symbols_for(1) == ([&"seven"] as Array[StringName]), "別の絵柄で切り替わる（1 種類だけ）")
	_check(m.toggle(&"seven") and m.is_empty(), "同じ絵柄の再選択で解除")
	m.toggle(&"bar")
	_check(m.clear() and m.is_empty() and not m.clear(), "解除（二度目は何も起きない）")
	_check(n[0] == 5, "変わったときだけ通知する")
	for s in _set.symbols:
		m.clear()
		_check(m.toggle(s.id) and m.has_mark(s.id), "%s を指定できる" % s.id)
	var copy := SymbolMarking.new()
	copy.load_dict(JSON.parse_string(JSON.stringify(m.to_dict())))
	_check(copy.symbols_for(0) == m.symbols_for(0), "保存して戻せる")
	copy.load_dict({})
	_check(copy.is_empty(), "古いセーブ（記録なし）は未指定")


func _test_lock() -> void:
	var g := _game()
	var m := SymbolMarking.new()
	m.follow_machine(g.machine)
	m.toggle(&"sword")
	g.machine.lever_on(0)
	_check(m.locked and not m.toggle(&"bar") and not m.clear() and m.has_mark(&"sword"), "レバーオンのあとは変更できず、指定は残る")
	var t := 2000000
	g.machine.advance(t)
	g.machine.stop_reel(0, t)
	g.machine.stop_reel(1, t)
	g.machine.advance(t + 1000000)
	_check(m.locked, "2 本止めても変更できない")
	g.machine.stop_reel(2, t + 1000000)
	g.machine.advance(t + 2000000)
	_check(not m.locked and m.toggle(&"bar"), "全停止のあとは変更できる")
	g.start_battle()
	_check(m.has_mark(&"bar"), "次の戦闘へ持ち越す")


func _strips(rows: Array) -> Array[ReelStrip]:
	var out: Array[ReelStrip] = []
	for row: Array in rows:
		var s := ReelStrip.new()
		s.symbols.assign(row)
		out.append(s)
	return out


func _test_strips() -> void:
	var m := SymbolMarking.new()
	m.toggle(&"gem")
	m.retain_existing(_strips([[&"sword"], [&"sword"], [&"gem", &"sword"]]))
	_check(m.has_mark(&"gem"), "1 本にでも残っていれば指定を保つ")
	m.retain_existing(_strips([[&"sword"], [&"sword"], [&"sword"]]))
	_check(m.is_empty(), "どのリールからも消えたら自動で解除")
	var strips := _strips([[&"blank", &"sword"], [&"bar", &"sword"], [&"bar", &"bar"]])
	_check(SymbolMarkInfo.available(strips, _set, &"blank") == ([&"sword", &"bar", &"blank"] as Array[StringName]), "一覧はリールにある絵柄だけ（ブランクは最後）")
	_check(SymbolMarkInfo.counts(strips, &"bar") == PackedInt32Array([0, 1, 2]), "リールごとの枚数")


## 将来の能力（魔眼・千里眼）の土台。標準では使わない。
func _test_future_scopes() -> void:
	var m := SymbolMarking.new()
	m.toggle(&"sword", 1)
	_check(m.symbols_for(0) == ([&"sword"] as Array[StringName]), "標準ではリールの指定を無視して全リール共通")
	m.clear()
	m.capacity = 2
	for s: StringName in [&"sword", &"bar", &"gem"]:
		m.toggle(s)
	_check(m.symbols_for(2) == ([&"bar", &"gem"] as Array[StringName]), "2 種類まで。超えたら古いものと入れ替え")
	m = SymbolMarking.new()
	m.per_reel = true
	m.toggle(&"sword", 0)
	m.toggle(&"bar", 2)
	_check(m.symbols_for(0) == ([&"sword"] as Array[StringName]) and m.symbols_for(1).is_empty() and m.symbols_for(2) == ([&"bar"] as Array[StringName]), "リールごとの指定")


func _test_info() -> void:
	var g := _game()
	for s in _set.symbols:
		var d := SymbolMarkInfo.describe(g, _set, s.id)
		_check(d.name != "" and d.effect != "" and (d.counts as PackedInt32Array).size() == 3, "%s の説明がそろう" % s.id)
	_check(SymbolMarkInfo.effect_percent(g, &"sword") == 100 and SymbolMarkInfo.effect_percent(g, &"blank") == -1, "倍率の初期値")
	var rod: BattleRelicData = load("res://data/relics/battle/storm_rod.tres")
	g.add_battle_relic(rod)
	g.battle.gem_stacks = 2
	_check(SymbolMarkInfo.effect_percent(g, &"bolt") == 140 * 150 / 100, "雷の倍率にレリックと宝石が入る")
	_check(SymbolMarkInfo.effect_percent(g, &"shield") == 100, "盾の倍率に攻撃の強化は入らない")
	var src: Array[Dictionary] = [{"label": rod.display_name, "description": rod.description, "effects": [rod]}]
	_check((SymbolMarkInfo.describe(g, _set, &"bolt", src).related as PackedStringArray).size() == 1, "関連するレリックが出る")
	_check((SymbolMarkInfo.describe(g, _set, &"heart", src).related as PackedStringArray).is_empty(), "関係ないレリックは出ない")
	# 表示の倍率と、実際に出るダメージが合う（剣 1 ライン）
	for sym: StringName in [&"sword", &"bolt", &"seven"]:
		var want := int(g.rules.role_power[sym]) * (3 if sym == &"bolt" else 1) * SymbolMarkInfo.effect_percent(g, sym) / 100
		var ev := g.battle.resolve_player([{"symbol": sym, "line": 0}] as Array[Dictionary], 100, 1, PackedInt32Array([1]), 3, 100)
		_check(absi(int(ev[0].amount) - want) <= 1, "%s の表示の倍率と実際のダメージが合う" % sym)


## 内部成立しているかどうかで、説明が変わらない。
func _test_no_leak() -> void:
	var g := _game()
	for s in _set.symbols:
		g.bonus_flag = &""
		var without := str(SymbolMarkInfo.describe(g, _set, s.id))
		for flag: StringName in [&"bar", &"seven", &"rainbow_seven"]:
			g.bonus_flag = flag
			_check(str(SymbolMarkInfo.describe(g, _set, s.id)) == without, "%s の説明に内部成立（%s）が出ない" % [s.id, flag])


func _test_players() -> void:
	var a := SymbolMarking.new()
	var b := SymbolMarking.new()
	var ga := _game()
	var gb := _game()
	a.follow_machine(ga.machine)
	b.follow_machine(gb.machine)
	a.toggle(&"sword")
	b.toggle(&"seven")
	ga.machine.lever_on(0)
	_check(a.locked and not b.locked and a.has_mark(&"sword") and b.has_mark(&"seven") and b.toggle(&"bar"), "プレイヤーごとに独立")


## 同じシード・同じ操作なら、マーキングの有無や内容で結果が 1 つも変わらない。
func _test_same_result(spins: int) -> void:
	var off := _play(spins, false)
	var on := _play(spins, true)
	var diff := 0
	for i in spins:
		if off.log[i] != on.log[i]:
			diff += 1
	_check(diff == 0, "%d 回転の結果が一致（違い %d）" % [spins, diff])
	_check(off.rng == on.rng, "乱数の進み方が一致")
	_check(off.input == on.input, "停止位置・滑りの記録が一致")
	_check(on.toggles > spins / 2, "マーキング側は実際に指定を変えている（%d 回）" % on.toggles)
	_check(on.bonuses > 20 and on.rush > 50, "ボーナスと RUSH を含む（ボーナス %d、RUSH 中の回転 %d）" % [on.bonuses, on.rush])
	print("     %d 回転 × 2、指定の変更 %d 回、ボーナス %d 回、RUSH 中 %d 回転" % [spins, on.toggles, on.bonuses, on.rush])


func _play(spins: int, with_marking: bool) -> Dictionary:
	var g := _game()
	var out := {"log": [], "toggles": 0, "bonuses": 0, "rush": 0, "input": []}
	g.turn_resolved.connect(func(r: Dictionary) -> void:
		out.log.append(hash(str(r)))
		out.bonuses += 1 if r.bonus != &"" else 0
		out.rush += 1 if r.rush_spin else 0)
	g.machine.reel_stop_accepted.connect(func(reel: int, info: Dictionary) -> void: out.input.append(hash([reel, info])))
	var marking := SymbolMarking.new()
	var pick := RandomNumberGenerator.new()   # マーキングの選び方だけに使う
	pick.seed = 7
	if with_marking:
		marking.follow_machine(g.machine)
		marking.changed.connect(func() -> void: out.toggles += 1)
	var hand := RandomNumberGenerator.new()   # 押すタイミング（両方で同じ）
	hand.seed = 99
	var t := 0
	for i in spins:
		if g.battle.outcome != Battle.Outcome.ONGOING:
			g.start_battle()
		if with_marking:
			marking.toggle(_set.symbols[pick.randi_range(0, _set.symbols.size() - 1)].id)
			for s in _set.symbols:
				SymbolMarkInfo.describe(g, _set, s.id)
		g.machine.lever_on(t)
		t += 700000
		for r in 3:
			t += hand.randi_range(20000, 400000)
			if g.bonus_flag != &"" and i % 2 == 0:
				# 2 回に 1 回は、成立中のボーナスを狙って押す（ボーナスと RUSH の経路も通すため）
				for step in 100:
					var at := int(ceil(g.machine.reels[r].pos_mk_at(t) / 1000.0))
					if g.machine.config.strips[r].symbol_at(at) == g.bonus_flag:
						break
					t += 10000
			g.machine.advance(t)
			g.machine.stop_reel(r, t)
			if with_marking:
				marking.toggle(&"seven")   # 回転中の操作は断られる
		t += 400000
		g.machine.advance(t)
	out["rng"] = [g.rng.game.state, g.rng.effect.state, g.rng.fx.state, g.rng.announce.state]
	return out

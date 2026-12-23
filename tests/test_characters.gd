extends SceneTree
## キャラクターの性能（連撃・魔力共鳴・必殺技・初期リール・HP・セーブ・通信）のテスト（描画なし、約 15 秒）。
## 使い方: godot --headless --path . -s tests/test_characters.gd
## 仕様: docs/CHARACTERS.md

var _fail := 0
var _count := 0


func _initialize() -> void:
	_test_data()
	_test_start()
	_test_neutral()
	_test_chain()
	_test_resonance()
	_test_reserve()
	_test_resolve()
	_test_scaling()
	_test_rush_and_release()
	_test_equipment_value()
	_test_save()
	_test_codec()
	_test_allies()
	print("%d checks, %d failed" % [_count, _fail])
	quit(1 if _fail > 0 else 0)


func _check(cond: bool, what: String) -> void:
	_count += 1
	if not cond:
		_fail += 1
		printerr("FAIL: ", what)


func _game(id: StringName, seed_value: int = 1) -> SlotGame:
	var m := SlotMachine.new(load("res://data/slot_config.tres"))
	var g := SlotGame.new(m, load("res://data/game_rules.tres"), RngService.new(seed_value), load("res://data/rush_rules.tres"),
		load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	g.set_character(CharacterKit.load_id(id))
	g.start_run()
	return g


func _run(id: StringName, party: int = 1) -> RunState:
	var r := RunState.new()
	r.character_id = id
	r.party_size = party
	r.start(77, _game(&""))
	return r


func _clock(g: SlotGame, t: int) -> int:
	while not g.machine.lever_on(t):
		t += 100_000
	t += 900_000
	for i in 3:
		t += 200_000 + g.battle.spin_count * 7919 % 90_000
		g.machine.stop_reel(i, t)
	t += 2_000_000
	g.machine.advance(t)
	return t + 200_000


func _test_data() -> void:
	var ids: Array[StringName] = []
	for f in DirAccess.get_files_at(CharacterKit.DIR):
		ids.append(StringName(f.trim_suffix(".remap").get_basename()))
	_check(ids.size() >= 2, "キャラクターが 2 人以上いる")
	var rules: GameRules = load("res://data/game_rules.tres")
	var build_rules: ReelBuildRules = load("res://data/reel_build_rules.tres")
	for id in ids:
		var k := CharacterKit.load_id(id)
		_check(k != null and k.id == id, "%s の id がファイル名と同じ" % id)
		_check(k.job != "" and k.ability.display_name != "" and k.ultimate.display_name != "" and k.build_name != "" and not k.favored.is_empty(), "%s の選択画面の文章がある" % id)
		var c := k.config_from(load("res://data/slot_config.tres"))
		_check(ReelValidator.problems(c, rules).is_empty(), "%s の初期リールに、揃えられない・蹴飛ばせないボーナスが無い" % id)
		for s in c.strips:
			_check(s.length() >= build_rules.min_cells and s.length() <= build_rules.max_cells, "%s のコマ数が制限の中" % id)
			for sym in s.symbols:
				_check(s.symbols.count(sym) <= build_rules.max_same_symbol, "%s の %s が 1 リール 4 枚まで" % [id, sym])
		_check(k.ultimate.cost <= (load("res://data/fate_release.tres") as FateReleaseRules).gauge_max, "%s の必殺技が魔力の最大値で撃てる" % id)
	_check(CharacterKit.load_id(&"../explorer") == null and CharacterKit.load_id(&"nobody") == null, "知らない id は null")
	var e := CharacterKit.load_id(&"explorer")
	var m := CharacterKit.load_id(&"mage")
	var count := func(k: CharacterKit, sym: StringName) -> int: return k.strips.reduce(func(a: int, s: ReelStrip) -> int: return a + s.symbols.count(sym), 0)
	_check(count.call(e, &"sword") > count.call(m, &"sword"), "剣士は剣が多い")
	_check(count.call(m, &"bolt") > count.call(e, &"bolt") and count.call(m, &"gem") > count.call(e, &"gem"), "魔法使いは雷と宝石が多い")


func _test_start() -> void:
	for x: Array in [[&"explorer", 60], [&"mage", 45]]:
		var r := _run(x[0])
		_check(r.game.battle.player_max_hp == x[1] and r.max_hp == x[1] and r.hp == x[1], "%s の初期 HP が %d" % x)
		_check(r.game.machine.config.strips[0].symbols == CharacterKit.load_id(x[0]).strips[0].symbols, "%s の初期リールで始まる" % x[0])
	var g := _run(&"mage").game
	var again := RunState.new()
	again.character_id = &"explorer"
	again.start(5, g)
	_check(g.battle.player_max_hp == 60 and g.machine.config.strips[0].symbols.count(&"sword") == 4, "同じ筐体でキャラクターを替えて始め直せる")


func _test_neutral() -> void:
	var g := _game(&"")
	_check(g.player_max_hp() == g.rules.player_max_hp and not g.can_use_ultimate() and g.role_power_total().is_empty(), "キャラクターなしは以前と同じ性能")
	g.gauge.mana = 10
	_check(not g.use_ultimate() and g.gauge.mana == 10, "キャラクターなしに必殺技は無い")


func _test_chain() -> void:
	var h := CharacterState.new(CharacterKit.load_id(&"explorer"))
	var t := h.kit.ability.chain_percent
	var sword: Array = [&"sword"]
	_check(h.advance_chain(sword, false) == t[0] and h.advance_chain(sword, false) == t[1] and h.advance_chain(sword, false) == t[2], "攻撃役を重ねるたびに段階が上がる")
	_check(h.advance_chain([&"shield", &"gem"], true) == 0 and h.chain_stage == 3, "攻撃役でなければ進まず、乗らない")
	for i in 9:
		h.advance_chain(sword, true)
	_check(h.chain_bonus() == t[-1], "段階には上限がある")
	h.begin_turn()
	_check(h.chain_stage == 0 and h.advance_chain([&"bar"], true) == t[1], "ターンごとに戻る。ALL PERFECT は 2 段進み、ボーナス役も攻撃役に数える")
	h.begin_turn()
	var got := []
	for i in 4:
		h.advance_chain(sword, false)
		got.append(h.mana_for(sword, false))
	var want := Array(h.kit.ability.chain_mana)
	_check(got.slice(0, want.size()) == want and got[want.size()] == 0, "連撃の魔力は段階ごとに 1 度だけ %s" % [got])
	var mage := CharacterState.new(CharacterKit.load_id(&"mage"))
	_check(mage.advance_chain(sword, true) == 0 and mage.chain_stage == 0, "魔法使いに連撃は無い")


func _test_resonance() -> void:
	var h := CharacterState.new(CharacterKit.load_id(&"mage"))
	var a := h.kit.ability
	_check(h.mana_for([&"sword"], true) == 0, "剣では共鳴しない")
	_check(h.mana_for([&"bolt", &"gem"], false) == a.mana_per_spin, "雷と宝石が同時でも 1 回分")
	_check(h.mana_for([&"gem"], true) <= a.mana_per_spin + a.mana_perfect_add and h.resonance <= a.mana_turn_cap, "ALL PERFECT で増え、上限を超えない")
	for i in 5:
		h.mana_for([&"bolt"], true)
	_check(h.resonance == a.mana_turn_cap, "1 ターンの上限で止まる")
	h.begin_turn()
	_check(h.mana_for([&"bolt"], true) == a.mana_per_spin + a.mana_perfect_add, "次のターンでまた働く")


func _test_reserve() -> void:
	var g := _game(&"mage")
	var cost := g.hero.kit.ultimate.cost
	g.gauge.mana = cost - 1
	_check(not g.use_ultimate(), "魔力が足りなければ使えない")
	g.gauge.mana = 10
	_check(g.use_ultimate() and g.gauge.mana == 10 - cost and g.stock.pending != null, "予約すると魔力を払う")
	_check(not g.use_ultimate(), "1 ターンに 1 回だけ")
	_check(int(g.stock_preview().damage) > 0, "見込みの与ダメージに必殺技が入る")
	_check(g.cancel_ultimate() and g.gauge.mana == 10 and g.stock.pending == null, "レバーオン前なら取り消せて、魔力が戻る")
	g.use_ultimate()
	g.auto_advance = false
	g.machine.lever_on(1_000_000)
	_check(not g.cancel_ultimate(), "回っている間は取り消せない")
	g.machine.advance(3_000_000)


func _test_resolve() -> void:
	for id: StringName in [&"explorer", &"mage"]:
		var g := _game(id, 3)
		g.battle.units[0].max_hp = 100000
		g.battle.units[0].hp = 100000
		g.battle.player_max_hp = 100000
		g.battle.player_hp = 100000
		var plans := []
		g.player_battle_resolved.connect(func(p: Dictionary) -> void: plans.append(p))
		var t := 1_000_000
		var costs := []
		for turn in 3:
			g.gauge.mana = 10
			costs.append(g.hero.cost(10))
			g.use_ultimate()
			while plans.size() == turn:
				t = _clock(g, t)
		var u := g.hero.kit.ultimate
		_check(costs == [u.cost, mini(u.cost + u.cost_step, 10), mini(u.cost + u.cost_step * 2, 10)], "使うたびに要る魔力が増える %s" % [costs])
		for p: Dictionary in plans:
			var hits := (p.events as Array).filter(func(e: Dictionary) -> bool: return e.get("source", &"") == &"ultimate")
			var last: SpinAction = p.actions[-1]
			_check(not last.ultimate.is_empty() and not p.basic, "必殺技はターンの最後の行動になり、基本攻撃は出ない")
			_check(hits.size() == u.hits + u.hits_per_chain * int(last.ultimate.chain), "%s の回数が連撃の段階で決まる" % u.display_name)
			var tail: Array = (p.events as Array).filter(func(e: Dictionary) -> bool: return e.type == &"damage_enemy")
			_check(tail[-1].get("source", &"") == &"ultimate", "最後に当たるのは必殺技")
		_check(int(g.battle_log.ultimates) == 3, "使った回数を記録する")


func _test_scaling() -> void:
	var b := Battle.new(load("res://data/game_rules.tres"), 100, null, 0, [], 1)
	b.units[0].hp = 1 << 30
	var u := CharacterKit.load_id(&"mage").ultimate.pack(0)
	var sum := func(x: Dictionary) -> int: return b.clone().cast_ultimate(x, 100).reduce(func(a: int, e: Dictionary) -> int: return a + int(e.get("amount", 0)) if e.type == &"damage_enemy" else a, 0)
	var plain: int = sum.call(u)
	b.gem_stacks = 2
	var gems: int = sum.call(u)
	b.role_power_bonus = {&"bolt": 50}
	_check(plain > 0 and gems > plain and sum.call(u) > gems, "メテオは宝石と雷の強化で強くなる")
	b.role_power_bonus = {&"sword": 50}
	_check(sum.call(u) == gems, "剣の強化はメテオに乗らない")
	b.outcome = Battle.Outcome.WIN
	_check(b.cast_ultimate(u, 100).is_empty(), "決着のあとは何も起きない")


func _test_rush_and_release() -> void:
	var g := _game(&"explorer", 9)
	g.debug_enabled = true
	g.battle.units[0].max_hp = 1 << 30
	g.battle.units[0].hp = 1 << 30
	g.debug_enter_rush(0)
	var t := 1_000_000
	var got := []
	g.turn_resolved.connect(func(r: Dictionary) -> void:
		if r.rush_spin:
			got.append(r.ability))
	for i in 5:
		if g.can_play():
			t = _clock(g, t)
	_check(not got.is_empty() and got.all(func(a: Dictionary) -> bool: return a.is_empty()), "RUSH の回転では固有能力が働かない")
	g = _game(&"mage", 2)
	g.battle.units[0].max_hp = 1 << 30
	g.battle.units[0].hp = 1 << 30
	g.gauge.mana = 10
	g.release_fate()
	var most := [0]
	g.turn_resolved.connect(func(r: Dictionary) -> void:
		if r.released:
			most[0] = maxi(most[0], int((r.ability as Dictionary).get("mana", 0))))
	t = 1_000_000
	for i in 3:
		t = _clock(g, t)
	_check(most[0] == 0, "運命解放中は共鳴の魔力を得ない")


## 同じ強化でも、キャラクターによって伸びが違う（狙いどおりにビルドの方向が分かれるか）。
func _test_equipment_value() -> void:
	var gain := func(id: StringName, role: StringName) -> float:
		var k := CharacterKit.load_id(id)
		var plain := 0
		var strong := 0
		var c := k.config_from(load("res://data/slot_config.tres"))
		var g := _game(id)
		for s in 400:
			var idx := PackedInt32Array([s * 7 % 21, s * 11 % 21, s * 13 % 21])
			for w in LineJudge.evaluate(c, g.rules, idx):
				var n: int = int(g.rules.role_power.get(w.symbol, 0)) * (3 if w.symbol == &"bolt" else 1)
				plain += n
				strong += n * 150 / 100 if w.symbol == role else n
		return float(strong) / maxf(plain, 1.0)
	_check(gain.call(&"explorer", &"sword") > gain.call(&"mage", &"sword"), "剣の強化は剣士のほうが伸びる")
	_check(gain.call(&"mage", &"bolt") > gain.call(&"explorer", &"bolt"), "雷の強化は魔法使いのほうが伸びる")


func _test_save() -> void:
	var r := _run(&"mage")
	var d: Dictionary = r.to_dict()
	_check(d.character == "mage" and int(d.version) == 1, "セーブにキャラクターが入り、版は変わらない")
	var g := _game(&"")
	var back := RunState.from_dict(str_to_var(var_to_str(d)), g)
	_check(back.character_id == &"mage" and g.hero.kit.id == &"mage" and g.player_max_hp() == 45, "読み込むと性能も戻る")
	_check(g.machine.config.strips[0].symbols == r.game.machine.config.strips[0].symbols, "リールも戻る")
	# 以前のセーブ（キャラクターの記録がなく、共通のリール）
	var old := _run(&"").to_dict()
	old.erase("character")
	old.hp = 33
	var g2 := _game(&"")
	var o := RunState.from_dict(old, g2)
	_check(o.character_id == &"explorer" and o.hp == 33 and o.max_hp == 60 and g2.player_max_hp() == 60, "以前のセーブは少年として、HP はそのまま続く")
	_check(g2.machine.config.strips[0].symbols == (load("res://data/slot_config.tres") as SlotConfig).strips[0].symbols, "以前のセーブのリールはそのまま")


func _test_codec() -> void:
	var g := _game(&"mage")
	g.gauge.mana = 10
	g.use_ultimate()
	var a := g.stock.pending
	a.chain_stage = 2
	var b := ActionCodec.decode(bytes_to_var(var_to_bytes(ActionCodec.encode(a))))
	_check(b.ultimate == a.ultimate and b.chain_stage == 2, "必殺技がほかの端末へそのまま届く")
	var x := Battle.new(g.rules, 100, null, 0, [], 1)
	_check(str(x.clone().cast_ultimate(a.ultimate, 120)) == str(x.clone().cast_ultimate(b.ultimate, 120)), "届いた側でも同じ計算になる")
	_check(int(NetProfile.of(g, 45).max_hp) == 45, "キャラクターの HP がほかの端末にも届く")


func _test_allies() -> void:
	var r := _run(&"mage", 4)
	for a in r.game.party.allies:
		_check(a.game.hero.kit != null and a.game.hero.kit.id == a.data.character, "仲間 %s も自分のキャラクターの性能で戦う" % a.data.display_name)
		_check(a.game.machine.config.strips[0].symbols == a.game.hero.kit.strips[0].symbols, "仲間 %s の初期リール" % a.data.display_name)

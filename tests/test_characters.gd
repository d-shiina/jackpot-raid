extends SceneTree
## キャラクターの性能（連撃・魔力共鳴・必殺技・初期リール・HP・セーブ・通信）のテスト（描画なし、約 15 秒）。
## 使い方: godot --headless --path . -s tests/test_characters.gd
## 仕様: docs/CHARACTERS.md

## はじめから持っている鉄のレバーの最大 HP（5 部位が必ず埋まって始まる、D-132）。
const LEVER_HP := 8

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
	_test_gear()
	_test_creeds()
	_test_gear_run()
	_test_arts()
	_test_hero_awakening()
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
		_check_aim(id, c, rules)
		for s in c.strips:
			_check(s.length() >= build_rules.min_cells and s.length() <= build_rules.max_cells, "%s のコマ数が制限の中" % id)
			for sym in s.symbols:
				_check(s.symbols.count(sym) <= build_rules.max_same_symbol, "%s の %s が 1 リール 4 枚まで" % [id, sym])
		_check(k.ultimate.cost <= (load("res://data/fate_release.tres") as FateReleaseRules).gauge_max, "%s の必殺技が魔力の最大値で撃てる" % id)
	_check(CharacterKit.load_id(&"../explorer") == null and CharacterKit.load_id(&"nobody") == null, "知らない id は null")
	var e := CharacterKit.load_id(&"explorer")
	var m := CharacterKit.load_id(&"mage")
	# ワイルドだけのラインでも、魔法使いは魔力を得る。盾だけでは得ない（D-128）
	for x: Array in [[&"wild", 2], [&"bolt", 2], [&"shield", 0]]:
		var h := CharacterState.new()
		h.kit = m
		_check(h.mana_for([x[0]], false) == x[1], "魔法使い: %s の魔力は %d" % x)
	var count := func(k: CharacterKit, sym: StringName) -> int: return k.strips.reduce(func(a: int, s: ReelStrip) -> int: return a + s.symbols.count(sym), 0)
	_check(count.call(e, &"sword") > count.call(m, &"sword"), "剣士は剣が多い")
	_check(count.call(m, &"bolt") > count.call(e, &"bolt") and count.call(m, &"gem") > count.call(e, &"gem"), "魔法使いは雷と宝石が多い")


## 狙った役が最優先（D-111）: 初期リールでは、刻印した絵柄の中心から前後 1 コマ以内に 3 本とも押せば、どの押し順でも必ずその役が揃う。
## 3 本目だけ大きく外したときは、ほかの役（フォロー役）を拾える。
func _check_aim(id: StringName, c: SlotConfig, rules: GameRules) -> void:
	for sym: StringName in [&"sword", &"shield", &"heart", &"bolt", &"gem", &"skull", &"wild"]:
		var at := c.strips.map(func(s: ReelStrip) -> Array: return range(s.length()).filter(func(i: int) -> bool: return s.symbols[i] == sym))
		if at.any(func(a: Array) -> bool: return a.is_empty()):
			continue
		# 中央は、代わりになるワイルドを狙っても同じように揃う（D-128）
		at[1].append_array(range(c.strips[1].length()).filter(func(i: int) -> bool: return c.strips[1].symbols[i] == &"wild"))
		var missed := 0
		for order: Array in [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]]:
			var total: int = at[0].size() * at[1].size() * at[2].size() * 8
			for i in total:
				var n: int = i / 8
				var want := [at[0][n % at[0].size()], at[1][n / at[0].size() % at[1].size()], at[2][n / (at[0].size() * at[1].size())]]
				var stopped := {}
				for r: int in order:
					var base: int = want[r] + ((i >> r) & 1)   # 中心の手前で押すと 0、過ぎて押すと 1
					stopped[r] = base + ReelControl.choose_slip(c, rules, stopped, r, base, &"", sym)
				var wins := LineJudge.evaluate(c, rules, PackedInt32Array([stopped[0], stopped[1], stopped[2]]))
				missed += int(not wins.any(func(w: Dictionary) -> bool: return w.symbol == sym))
		_check(missed == 0, "%s: %s を前後 1 コマ以内で狙えば必ず揃う（外れ %d）" % [id, sym, missed])
	# ワイルドは中央だけに 2 枚並ぶ（D-128）
	for r in 3:
		_check(c.strips[r].symbols.count(&"wild") == (2 if r == 1 else 0), "%s: 初期のワイルドは中央だけに 2 枚" % id)
	var w: int = c.strips[1].symbols.find(&"wild")
	_check(c.strips[1].symbol_at(w + 1) == &"wild", "%s: 中央の 2 枚は隣り合う" % id)
	_check_rings(id, c, rules)
	# フォロー役: 狙った役が消えたあとの最後のリールは、遠くまで拾うぶん、拾わない設定より多く揃う
	var none: GameRules = rules.duplicate()
	none.follow_slip = 0
	var got := [0, 0]
	for a in c.strips[0].length():
		for b in c.strips[1].length():
			for d in c.strips[2].length():
				for k in 2:
					var st := {0: a, 1: b}
					st[2] = d + ReelControl.choose_slip(c, [rules, none][k], st, 2, d, &"", &"seven")
					got[k] += int(LineJudge.evaluate(c, rules, PackedInt32Array([a, b, st[2]])).any(func(w: Dictionary) -> bool: return not rules.is_bonus(w.symbol)))
	_check(got[0] > got[1], "%s: フォロー役で拾える回が増える %s" % [id, got])


## 環を狙ったとき、ほかの役に吸われて窓の外へ流れない（D-127）。刻印ありは前後 1 コマ、なしは前後 0.5 コマまで。
func _check_rings(id: StringName, c: SlotConfig, rules: GameRules) -> void:
	for sym: StringName in [&"seven", &"rainbow_seven"]:
		var at := c.strips.map(func(s: ReelStrip) -> int: return s.symbols.find(sym))
		for marked: bool in [true, false]:
			var lost := 0       # 2 本目までに窓から消えた数
			var told := 0       # 刻印ありで、成立中と止まり方が違った数（違うと成立がばれる）
			var aligned := 0    # 成立していないのに揃った数
			var kept := 0
			var n := 0
			for order: Array in [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]]:
				for bits in 8:
					var st := [{}, {}]
					for k in 2:
						for r: int in order:
							var late := (bits >> r) & 1
							var base: int = at[r] + late
							var press: int = at[r] * 1000 + (400 if late == 1 else -400)
							var near := &"" if marked else ReelControl.near_bonus(c.strips[r], rules, press)
							st[k][r] = base + ReelControl.choose_slip(c, rules, st[k], r, base, &"" if k == 0 else sym, sym if marked else &"", near)
					for x in 3:
						var r: int = order[x]
						var seen := ReelControl.in_window(c.strips[r], st[0][r], sym)
						kept += int(seen)
						lost += int(x < 2 and not seen)
						told += int(x < 2 and marked and st[0][r] != st[1][r])
					n += 3
					aligned += int(LineJudge.evaluate(c, rules, PackedInt32Array([st[0][0], st[0][1], st[0][2]])).any(func(w: Dictionary) -> bool: return rules.is_bonus(w.symbol)))
			_check(lost == 0 and told == 0 and aligned == 0, "%s: %s を狙うと 2 本目まで必ず窓に残り、成立はばれず、未成立では揃わない（刻印 %s、残った割合 %d%%）%s" % [id, sym, marked, kept * 100 / n, [lost, told, aligned]])


func _test_start() -> void:
	for x: Array in [[&"explorer", 60 + LEVER_HP], [&"mage", 50 + LEVER_HP], [&"sakai", 60 + LEVER_HP]]:
		var r := _run(x[0])
		_check(r.game.battle.player_max_hp == x[1] and r.max_hp == x[1] and r.hp == x[1], "%s の初期 HP が %d" % x)
		_check(r.game.machine.config.strips[0].symbols == CharacterKit.load_id(x[0]).strips[0].symbols, "%s の初期リールで始まる" % x[0])
	var g := _run(&"mage").game
	var again := RunState.new()
	again.character_id = &"explorer"
	again.start(5, g)
	_check(g.battle.player_max_hp == 60 + LEVER_HP and g.machine.config.strips[0].symbols.count(&"sword") == 3, "同じ筐体でキャラクターを替えて始め直せる")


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
	for id: StringName in [&"explorer", &"mage", &"sakai"]:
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
			_check(hits.size() == int(last.ultimate.hits) and hits.size() >= u.hits + u.hits_per_chain * int(last.ultimate.chain) and hits.size() <= u.hits + u.hits_per_chain * int(last.ultimate.chain) + 6, "%s の回数が連撃の段階と残りの弾で決まる" % u.display_name)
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
	var warded := b.clone()
	var ev := warded.cast_ultimate(u, 100)
	_check(warded.player_block == b.player_block + int(u.ward) and ev[-1].get("source", &"") == &"ward", "メテオのあと、星の障壁が自分を守る")
	_check(int(CharacterKit.load_id(&"explorer").ultimate.pack(0).ward) == 0, "剣士に障壁は無い")
	var last := b.clone()
	last.units[0].hp = 1
	last.units[0].block = 0
	_check(last.cast_ultimate(u, 100).all(func(e: Dictionary) -> bool: return e.get("source", &"") != &"ward"), "倒しきったら障壁は張らない")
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
		for s in 16 * 16 * 16:
			var idx := PackedInt32Array([s % 16, s / 16 % 16, s / 256])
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
	_check(back.character_id == &"mage" and g.hero.kit.id == &"mage" and g.player_max_hp() == 50 + LEVER_HP, "読み込むと性能も戻る")
	_check(g.machine.config.strips[0].symbols == r.game.machine.config.strips[0].symbols, "リールも戻る")
	# 以前のセーブ（キャラクターの記録がなく、共通のリール）
	var old := _run(&"").to_dict()
	old.erase("character")
	old.hp = 33
	var g2 := _game(&"")
	var o := RunState.from_dict(old, g2)
	_check(o.character_id == &"explorer" and o.hp == 33 and o.max_hp == 60 + LEVER_HP and g2.player_max_hp() == 60 + LEVER_HP, "以前のセーブは少年として、HP はそのまま続く")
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
	_check(int(NetProfile.of(g, 50).max_hp) == 50, "キャラクターの HP がほかの端末にも届く")


func _test_allies() -> void:
	var r := _run(&"mage", 4)
	for a in r.game.party.allies:
		_check(a.game.hero.kit != null and a.game.hero.kit.id == a.data.character, "仲間 %s も自分のキャラクターの性能で戦う" % a.data.display_name)
		_check(a.game.machine.config.strips[0].symbols == a.game.hero.kit.strips[0].symbols, "仲間 %s の初期リール" % a.data.display_name)


# ---------------------------------------------------------------- 武器と心得

func _test_gear() -> void:
	var t := CharacterGearTable.table()
	for id: StringName in [&"explorer", &"mage", &"sakai"]:
		var kit := CharacterKit.load_id(id)
		for slot: StringName in [CharacterGear.WEAPON, CharacterGear.CREED]:
			var list := t.list(id, slot)
			_check(list.size() >= (1 if id == &"sakai" else 3) and list[0].unlock.is_empty(), "%s の %s がそろっていて（隠しキャラは 1 つでよい）、先頭は最初から持っている" % [id, slot])
			for g in list:
				_check(g.display_name != "" and g.gain_text != "" and g.cost_text != "" and (g.unlock.is_empty() == (g.unlock_text == "")), "%s の説明と条件がある" % g.id)
				for key: String in g.ability:
					_check(key in kit.ability, "%s が替える値 %s がある" % [g.id, key])
				for key: String in g.ultimate:
					_check(key in kit.ultimate, "%s が替える値 %s がある" % [g.id, key])
				var made := kit.with_gear(g, null)
				_check(made.max_hp == kit.max_hp and made.role_power == kit.role_power, "%s は HP や役の効果を増やさない" % g.id)
		var plain := kit.with_gear(t.list(id, CharacterGear.WEAPON)[0], null)
		_check(plain.ultimate.pack(2) == kit.ultimate.pack(2) and plain.ability.chain_percent == kit.ability.chain_percent, "%s の初期の武器は今の性能のまま" % id)
	# 双牙の剣: 段階が 1 つ残る。もとの性能は変わらない
	var twin := CharacterState.new(CharacterKit.load_id(&"explorer").with_gear(t.get_item(&"twin_fang"), null))
	twin.begin_battle()
	for i in 3:
		twin.advance_chain([&"sword"], false)
	twin.begin_turn()
	_check(twin.chain_stage == 1, "双牙の剣: 次のターンに 1 段残る")
	twin.begin_battle()
	_check(twin.chain_stage == 0, "戦闘をまたいでは残らない")
	_check(CharacterKit.load_id(&"explorer").ability.chain_carry == 0, "もとの性能は変わらない")
	# 断崖の大剣: 連撃で回数が増えない
	var cliff := CharacterKit.load_id(&"explorer").with_gear(t.get_item(&"cliff_blade"), null)
	_check(cliff.ultimate.pack(4).hits == 1 and cliff.ultimate.pack(0).hits == 1, "断崖の大剣は 1 発")
	# 避雷の杖: 雷の回転で広がる
	var storm := CharacterState.new(CharacterKit.load_id(&"mage").with_gear(t.get_item(&"storm_rod"), null))
	storm.begin_battle()
	var before: int = storm.kit.ultimate.pack(0, storm.spread()).others
	for i in 6:
		storm.creed_percent([&"bolt"], false, 45, 45)
	_check(storm.kit.ultimate.pack(0, storm.spread()).others == 100 and before == 60, "避雷の杖: 雷でメテオが広がり、100%% で止まる")
	_check(storm.mana_for([&"gem"], false) == 0 and storm.mana_for([&"bolt"], false) > 0, "避雷の杖: 宝石では魔力を得ない")
	# 祈りの杖: 仲間も回復する
	var g := _game(&"mage")
	g.party = Party.create(g, 3)
	g.start_battle(load("res://data/enemies/scrap_golem.tres"))
	for b in g.battle.everyone():
		b.player_hp = 10
	var u := CharacterKit.load_id(&"mage").with_gear(t.get_item(&"prayer_staff"), null).ultimate.pack(0)
	var ev := g.battle.cast_ultimate(u, 100)
	_check(g.battle.everyone().all(func(b: Battle) -> bool: return b.player_hp == 13 and b.player_block == (3 if b != g.battle else 3 + int(u.ward))), "祈りの杖: 味方全員が回復してブロックを得て、障壁は使った人だけ")
	_check(ev.filter(func(e: Dictionary) -> bool: return e.type == &"heal" and e.from == 0).size() == 3, "回復は使った人の貢献になる")


func _test_creeds() -> void:
	var cases := [
		["calm", [[], [&"sword"]], [0, 25]], ["calm", [[&"sword"], [&"sword"]], [0, 0]],
		["closing", [[&"sword"], [&"sword"], [&"sword"], [&"sword"]], [0, 0, 15, 0]],
		["focus", [[&"sword"], [&"sword"], [&"bolt"]], [0, 15, 0]],
		["variety", [[&"sword"], [&"bolt"], [&"sword"]], [0, 15, 0]], ["variety", [[&"shield"], [&"heart"]], [0, 0]],
	]
	for c: Array in cases:
		var s := CharacterState.new(CharacterKit.load_id(&"explorer").with_gear(null, CharacterGearTable.table().get_item(StringName(c[0]))))
		s.begin_battle()
		var got := []
		for r: Array in c[1]:
			got.append(s.creed_percent(r, false, 60, 60))
		_check(got == c[2], "心得 %s: %s → %s（実際 %s）" % [c[0], c[1], c[2], got])
	var b := CharacterState.new(CharacterKit.load_id(&"mage").with_gear(null, CharacterGearTable.table().get_item(&"backs")))
	b.begin_battle()
	_check(b.creed_percent([&"bolt"], false, 18, 45) == 10 and b.creed_percent([&"bolt"], false, 19, 45) == 0, "背水は HP 40%% 以下だけ")
	var h := CharacterState.new(CharacterKit.load_id(&"mage").with_gear(null, CharacterGearTable.table().get_item(&"breath")))
	h.begin_battle()
	h.creed_percent([&"shield"], true, 45, 45)
	_check(h.creed_percent([&"bolt"], false, 45, 45) == 25, "守りの呼吸は防御回転の次だけ")


## 所持品への保存、ランへの反映、解放前のものは付けられないこと、解放の条件。
func _test_gear_run() -> void:
	var c := Collection.new()
	c.choose_gear(&"explorer", CharacterGear.WEAPON, &"cliff_blade")
	_check(c.chosen_gear(&"explorer", CharacterGear.WEAPON).id == &"ruin_sword", "解放前の武器は初期の武器になる")
	c.gear.append(&"cliff_blade")
	c = Collection.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	_check(c.chosen_gear(&"explorer", CharacterGear.WEAPON).id == &"cliff_blade", "解放と選択は保存して戻る")
	_check(Collection.from_dict({"runs": 3}).chosen_gear(&"mage", CharacterGear.WEAPON).id == &"star_staff", "以前のセーブは初期の装備")
	var r := RunState.new()
	r.character_id = &"explorer"
	r.collection = c
	r.start(77, _game(&""))
	_check(r.game.hero.kit.ultimate.hits == 1 and r.gear.weapon == "cliff_blade", "ランに反映される")
	c.choose_gear(&"explorer", CharacterGear.WEAPON, &"ruin_sword")
	var back := RunState.from_dict(r.to_dict(), _game(&""))
	_check(back != null and back.game.hero.kit.ultimate.hits == 1, "ランの途中では替わらず、続きからでも同じ武器")
	var t := CharacterGearTable.table()
	var names := func(hero: StringName, facts: Dictionary, own: Array) -> Array: return t.earned(hero, facts, own).map(func(g: CharacterGear) -> StringName: return g.id)
	_check(names.call(&"explorer", {"win": 1, "tier_boss": 1}, []) == [&"twin_fang"], "剣士でボスを倒すと双牙の剣")
	_check(names.call(&"mage", {"win": 1, "tier_boss": 1}, []) == [&"storm_rod"], "魔法使いでボスを倒すと避雷の杖")
	_check(names.call(&"mage", {"win": 1, "tier_boss": 1}, [&"storm_rod"]) == [], "持っているものは二重に解放しない")
	_check(Collection.from_dict({"runs": 3}).secret == false and Collection.from_dict({"secret": true}).to_dict().secret == true, "隠しキャラを見つけたことが残る")
	_check(names.call(&"mage", {"unhurt": 1}, []) == [], "条件が 2 つなら、両方満たしたときだけ")


func _art(id: StringName, set_id: String = "") -> CharacterArt:
	var a := CharacterState.new(CharacterKit.load_id(id)).art
	if set_id != "":
		a.tune(AwakenStyleData.pack((load("res://data/equipment/sets/%s.tres" % set_id) as EquipmentSetData).style, null, id).art)
	a.begin_battle()
	return a


## 回し方（剣気・詠唱・弾倉）の決まり。
func _test_arts() -> void:
	var a := _art(&"explorer")
	_check(a.on_spin([&"sword"], 2, false, false).is_empty() and a.value == 3, "剣気: 攻撃役 1 + PERFECT 2")
	a.on_spin([], 0, false, false)
	_check(a.value == 3, "ハズレでは増えないが減らない")
	var out := a.on_spin([&"sword"], 0, true, false)
	_check(out.size() == 1 and out[0].big and out[0].count == 4 and a.value == 0, "最後の回転の攻撃役で一閃")
	a.on_spin([&"sword"], 3, false, false)
	_check(a.on_spin([&"shield"], 0, true, false).is_empty() and a.value == 2, "攻撃で締めないと、半分だけ残る（%d）" % a.value)
	a.begin_battle()
	for k in 4:
		out = a.on_spin([&"sword"], 0, false, true)
	_check(int(out[0].hits) == 4 and not out[0].big, "RUSH では続くほど手数が増える")

	a = _art(&"mage")
	a.on_spin([&"shield", &"heart"], 0, true, false)
	a.begin_turn()
	_check(a.pot.size() == 2, "材料は次のターンへ残る")
	out = a.on_spin([&"bolt"], 3, false, false)
	_check(out.size() == 1 and out[0].block > 0 and out[0].heal > 0 and a.pot.is_empty(), "ALL PERFECT で材料 2 つ。4 つで大魔法、盾とハートの働きも付く")
	_check(a.on_spin([], 0, false, false).is_empty(), "ハズレは材料にならない")

	a = _art(&"sakai")
	_check(a.value == 30, "満タンで始まる")
	out = a.on_spin([&"sword"], 3, false, false)
	_check(a.value == 21 and out[0].count == 9, "3 発 + PERFECT 1 本ごとに 2 発")
	for k in 40:   # 何回続けて撃っても、何もできない回転は無い
		if k % 3 == 0:
			a.begin_turn()
		_check(a.on_spin([&"sword"], k % 4, k % 3 == 2, false).size() == 1, "攻撃役がそろえば必ず撃つ")
		_check(a.value >= 0 and a.value <= 30, "弾は 0〜30")
	a.on_spin([], 0, false, false)
	_check(a.value >= 15, "攻撃役でない回転は装填になる")
	a.value = 7
	_check(a.ultimate_hits() == 1 and _art(&"sakai").ultimate_hits() == 6, "フルオートは残りの弾で増える")
	a.on_ultimate()
	_check(a.value == 0, "撃つと空")


## キャラクターごとの真覚醒 12 種: 本物の戦闘で動き、どの端末でも同じ結果になる。技の中身が、もとの回し方と違う。
func _test_hero_awakening() -> void:
	var names := {}
	for set_id: String in ["thunder_legacy", "blood_pact", "maw_feast", "orrery_core"]:
		var style := (load("res://data/equipment/sets/%s.tres" % set_id) as EquipmentSetData).style
		for id: StringName in [&"explorer", &"mage", &"sakai"]:
			var pack := AwakenStyleData.pack(style, null, id)
			names[pack.name] = true
			_check(int(pack.cap) == AwakenStyleData.NO_GAUGE and not (pack.art as Dictionary).is_empty(), "%s × %s は回し方が変わる" % [set_id, id])
			var ends := []
			for n in 2:
				var g := _game(id, 11)
				g.awaken_styles = {"main": style, "sub": null, "hero": id}
				g.battle.awaken = AwakenStyleData.pack(style, null, id)
				g._push_battle_mods()
				g.battle.units[0].max_hp = 100000
				g.battle.units[0].hp = 100000
				g.battle.player_max_hp = 5000
				g.battle.player_hp = 5000
				var skills := [0]
				g.turn_resolved.connect(func(r: Dictionary) -> void: skills[0] += (r.action as SpinAction).skills.size() if r.has("action") else 0)
				var t := 1_000_000
				while g.battle.turn < 14 and g.battle.outcome == Battle.Outcome.ONGOING:
					t = _clock(g, t)
				ends.append([g.battle.units[0].hp, g.battle.player_hp, skills[0]])
			_check(ends[0] == ends[1], "%s は同じ種なら同じ結果" % pack.name)
			_check(int(ends[0][2]) > 0, "%s は 13 ターンのあいだに技が出る（%s）" % [pack.name, ends[0]])
	_check(names.size() == 12, "12 種の名前が違う")
	var fused := AwakenStyleData.pack((load("res://data/equipment/sets/blood_pact.tres") as EquipmentSetData).style, (load("res://data/equipment/sets/orrery_core.tres") as EquipmentSetData).style, &"mage")
	_check(int(fused.cap) < AwakenStyleData.NO_GAUGE, "3 + 2 の融合覚醒は、全員共通のゲージのまま")

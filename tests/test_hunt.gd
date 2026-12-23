extends SceneTree
## 敵の変異・レア敵の乱入・オーバーキル・素材・図鑑のテスト（docs/ENEMIES.md 9〜13 章）。
## 使い方: godot --headless --path . -s tests/test_hunt.gd

var _n := 0
var _failed := 0


func _check(ok: bool, what: String) -> void:
	_n += 1
	if not ok:
		_failed += 1
		print("FAIL: ", what)


func _initialize() -> void:
	_test_tables()
	_test_mutation_effects()
	_test_golden_flee()
	_test_mutation_preview()
	_test_roll()
	_test_rare()
	_test_overkill()
	_test_drops()
	_test_bestiary()
	_test_save()
	_test_fair_rng()
	print("%d checks, %d failed" % [_n, _failed])
	quit(1 if _failed > 0 else 0)


func _def(id: StringName, mutations: Array = [], hp: int = 0) -> EnemyData:
	var e: EnemyData = (load("res://data/enemies/%s.tres" % id) as EnemyData).duplicate(true)
	if hp > 0:
		e.max_hp = hp
	var ids: Array[StringName] = []
	ids.assign(mutations)
	if not ids.is_empty():
		EnemyMutations.apply(e, ids)
	return e


func _battle(first: EnemyData, others: Array[EnemyData] = []) -> Battle:
	var b := Battle.new(load("res://data/game_rules.tres"), 100, first, 0, others, 1)
	b.player_max_hp = 100000
	b.player_hp = 100000
	return b


func _action(role: StringName) -> SpinAction:
	var a := SpinAction.new()
	a.wins.append({"symbol": role, "line": 0, "count": 3})
	a.grades.assign([3, 3, 3])
	return a


func _types(ev: Array) -> Array:
	return ev.map(func(e: Dictionary) -> StringName: return e.type)


func _game(seed_value: int) -> SlotGame:
	var m := SlotMachine.new(load("res://data/slot_config.tres"))
	var g := SlotGame.new(m, load("res://data/game_rules.tres"), RngService.new(seed_value), load("res://data/rush_rules.tres"),
		load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	return g


func _test_tables() -> void:
	var t: MutationTable = load("res://data/mutations.tres")
	_check(t.entries.size() == 8, "変異は 8 種")
	for m in t.entries:
		_check(m.prefix != "" and m.text != "" and m.counter_text != "" and m.weight > 0, "%s の説明と対策" % m.id)
	var names: Dictionary = (load("res://data/equipment_rules.tres") as EquipmentRules).material_names
	var dropped := {}
	for f in DirAccess.get_files_at("res://data/enemies"):
		var e: EnemyData = load("res://data/enemies/" + f)
		if e.material != &"":
			dropped[e.material] = true
			_check(names.has(e.material) and e.lore != "", "%s の素材の名前と読み物" % e.id)
	var cat := EquipmentCatalog.load_default()
	for id in cat.ids:
		for m in cat.get_item(id).recipe:
			_check(dropped.has(m), "%s の素材 %s を落とす敵がいる" % [id, m])
	for sid in cat.sets:
		_check(names.has((cat.sets[sid] as EquipmentSetData).material_id), "シリーズ %s の素材に名前がある" % sid)
	var r: RareTable = load("res://data/rare_encounters.tres")
	for id: StringName in r.entries:
		_check(_def(id).rare, "%s はレア敵" % id)


func _test_mutation_effects() -> void:
	# 狂暴: 半分を切ると攻撃力が上がる
	var b := _battle(_def(&"mosslim", [&"frenzy"]))
	var calm: int = b.enemy_intent().damage
	b.enemy_hp = b.enemy_max_hp / 2
	_check(b.enemy_intent().damage == calm * 140 / 100 and b.enemy_name == "狂暴なモスリム", "狂暴: %d → %d" % [calm, b.enemy_intent().damage])
	# 鉄壁: バリアが先に減り、ターンをまたいで残り、ブレイクではがれる
	b = _battle(_def(&"mosslim", [&"iron"], 200))
	_check(b.units[0].barrier == 50, "鉄壁: バリア 25%")
	b.strike(30, &"test")
	_check(b.enemy_hp == 200 and b.units[0].barrier == 20, "バリアが HP の代わりに減る")
	b.resolve_enemy()
	_check(b.units[0].barrier == 20, "バリアはターンをまたいで残る")
	b.strike(30, &"test")
	_check(b.enemy_hp == 190 and b.units[0].barrier == 0, "バリアを超えたぶんは HP へ")
	b = _battle(_def(&"mosslim", [&"iron"], 200))
	var ev: Array[Dictionary] = []
	b.add_break(9999, ev)
	_check(b.units[0].barrier == 0 and b.units[0].broken > 0, "ブレイクでバリアがはがれる")
	# 再生: 毎ターン回復し、ブレイク中は止まる
	b = _battle(_def(&"mosslim", [&"regen"], 200))
	b.strike(100, &"test")
	b.resolve_enemy()
	_check(b.enemy_hp == 112, "再生: 6%% 回復（%d）" % b.enemy_hp)
	b.add_break(9999, ev)
	b.resolve_enemy()
	_check(b.enemy_hp == 112, "ブレイク中は回復しない")
	# 共鳴: 仲間が倒れると強くなる
	b = _battle(_def(&"gear_rat"), [_def(&"mosslim", [&"resonance"])] as Array[EnemyData])
	var d0: int = b.enemy_intent(1).damage
	b.strike(9999, &"test")
	_check(b.enemy_intent(1).damage == d0 * 135 / 100 and b.target == 1, "共鳴: %d → %d" % [d0, b.enemy_intent(1).damage])
	# 暴走: 攻撃力が高く、攻撃すると自分も傷つく
	b = _battle(_def(&"mosslim", [&"rampage"], 200))
	_check(b.enemy_intent().damage == 13, "暴走: 攻撃力 +30%%（%d）" % b.enemy_intent().damage)
	b.resolve_enemy()
	_check(b.enemy_hp == 188, "暴走: 自分も 6%% 傷つく" % [])
	b.enemy_hp = 5
	b.resolve_enemy()
	_check(b.outcome == Battle.Outcome.WIN, "暴走で自分から倒れることもある")
	# 帯電: 3 ターンごとに追加攻撃。予告にも出る
	b = _battle(_def(&"mosslim", [&"charged"], 9999))
	for i in 6:
		var it := b.enemy_intent()
		var hits := b.resolve_enemy().filter(func(e: Dictionary) -> bool: return e.type == &"damage_player").size()
		_check((int(it.extra) > 0) == ((i + 1) % 3 == 0) and hits == (2 if (i + 1) % 3 == 0 else 1), "帯電: %d ターン目の追加攻撃" % (i + 1))
	# 巨大化
	var big := _def(&"mosslim", [&"giant"], 100)
	_check(big.max_hp == 140 and big.scale > _def(&"mosslim").scale, "巨大化: HP と大きさ")


func _test_golden_flee() -> void:
	var e := _def(&"mosslim", [&"golden"])
	_check(e.gold_min == _def(&"mosslim").gold_min * 3, "黄金: ゴールド 3 倍")
	var b := _battle(e)
	var ev: Array[Dictionary] = []
	for i in 3:
		b.resolve_enemy()
	_check(b.outcome == Battle.Outcome.ONGOING and b.units[0].flee_left == 1, "3 ターンではまだいる")
	b.add_break(9999, ev)
	b.resolve_enemy()
	_check(b.units[0].flee_left == 1, "ブレイクしたターンは逃げる準備も止まる")
	for i in 3:
		if b.outcome == Battle.Outcome.ONGOING:
			ev = b.resolve_enemy()
	_check(b.outcome == Battle.Outcome.WIN and b.units[0].fled and _types(ev).has(&"enemy_flee") and not _types(ev).has(&"enemy_down"), "逃げると戦闘が終わる（倒した扱いにはならない）")
	# 逃げた敵は狙えず、残りの敵と戦い続ける
	b = _battle(_def(&"gear_rat", [&"golden"]), [_def(&"mosslim")] as Array[EnemyData])
	for i in 5:
		b.resolve_enemy()
	_check(b.outcome == Battle.Outcome.ONGOING and b.target == 1 and not b.set_target(0), "1 体が逃げても戦闘は続く")


## 予告の見込みが、変異があっても実際と一致する。
func _test_mutation_preview() -> void:
	var t: MutationTable = load("res://data/mutations.tres")
	for m in t.entries:
		for id: StringName in [&"mosslim", &"gear_rat", &"scrap_golem"]:
			var b := _battle(_def(id, [m.id]), [_def(&"lamp_wisp")] as Array[EnemyData])
			var ok := true
			for i in 7:
				if b.outcome != Battle.Outcome.ONGOING:
					break
				b.strike(9, &"test")
				b.player_block = 8
				var pv := b.preview_incoming()
				var hp := b.player_hp
				b.resolve_enemy()
				ok = ok and hp - b.player_hp == int(pv.damage)
			_check(ok, "%s の %s: 受ける見込みと実際が一致" % [m.id, id])


func _test_roll() -> void:
	var t: MutationTable = load("res://data/mutations.tres")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for act in [1, 2, 3]:
		var hit := 0
		var bad := 0
		for i in 4000:
			var ids := t.roll(rng, act, &"normal", 1)
			hit += 1 if not ids.is_empty() else 0
			bad += 1 if ids.size() > t.max_per_enemy[act - 1] or ids.has(&"resonance") else 0
			for id in ids:
				bad += 1 if t.get_entry(id).min_act > act or ids.any(func(x: StringName) -> bool: return t.get_entry(id).excludes.has(x)) else 0
		_check(absi(hit * 100 / 4000 - t.normal_percent[act - 1]) <= 3 and bad == 0, "第 %d 幕の変異: %.1f%%、決まり違反 %d" % [act, hit / 40.0, bad])
	_check(t.roll(rng, 3, &"boss", 1).is_empty(), "ボスには付かない")


func _run(seed_value: int) -> RunState:
	var run := RunState.new()
	run.collection = Collection.new()
	run.start(seed_value, _game(seed_value))
	return run


func _fight(run: RunState, damage: int = -1) -> void:
	run.begin_battle()
	while run.game.battle.outcome == Battle.Outcome.ONGOING:
		var u := run.game.battle.target_unit()
		run.game.battle.strike(u.hp + u.block + u.barrier if damage < 0 else damage, &"test")
	run.finish_battle()


func _test_rare() -> void:
	var t: RareTable = load("res://data/rare_encounters.tres")
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var n := 0
	for i in 20000:
		n += 1 if t.roll(rng, 2) != &"" else 0
	_check(absi(n - 20000 * t.chance_bp / 10000) < 150, "乱入の確率（%d / 20000）" % n)
	for id: StringName in t.entries:
		var run := _run(31)
		run.force_rare = id
		run.choose_node(run.next_nodes()[0].id)
		_check(run.rare_encounter and run.enemy.id == id and run.enemies.size() == 1, "%s が乱入する" % id)
		run.hp = 20
		_fight(run)
		var kinds := run.rewards().map(func(r: Dictionary) -> StringName: return r.kind)
		var want: StringName = {&"vault_keeper": &"relic_choice", &"luck_wisp": &"relic", &"rogue_engine": &"equipment"}.get(id, &"gold")
		_check((want == &"gold" or kinds.has(want)) and kinds.has(&"boost"), "%s の報酬（%s）" % [id, str(kinds)])
		_check(int(run.collection.materials.get(run.enemy.material, 0)) >= 1, "%s の素材" % id)
		if id == &"luck_wisp":
			_check(run.hp == 20 + run.max_hp * 40 / 100, "精霊を倒すと回復（%d / %d）" % [run.hp, run.max_hp])
	# 逃げられたら、戦利品もゴールドも無い
	var run2 := _run(32)
	run2.force_rare = &"golden_rat"
	run2.choose_node(run2.next_nodes()[0].id)
	run2.begin_battle()
	for i in 3:
		run2.game.battle.player_hp = 9999
		run2.game.battle.resolve_enemy()
	run2.finish_battle()
	_check(run2.screen == RunState.Screen.REWARD and run2.rewards().all(func(r: Dictionary) -> bool: return r.kind == &"boost") and int(run2.last_battle.gold) == 0 and run2.collection.materials.is_empty(), "逃げられると報酬は強化だけ")
	_check(int(run2.last_battle.fled) == 1 and int(run2.collection.enemy_record(&"golden_rat").kills) == 0 and int(run2.collection.enemy_record(&"golden_rat").seen) == 1, "逃げた敵は撃破に数えない")


func _test_overkill() -> void:
	var o: OverkillRules = load("res://data/overkill_rules.tres")
	_check(o.rank(74, 100) == 0 and o.rank(75, 100) == 1 and o.rank(200, 100) == 2 and o.rank(900, 100) == 3, "格付けの境目")
	var b := _battle(_def(&"mosslim", [], 100))
	b.strike(180, &"test")
	_check(b.units[0].overkill == 80 and b.overkill_rank(b.units[0]) == 1, "とどめの一撃の余り 80")
	# そのターンに残っていた攻撃も余りに数える。ほかの状態は変わらない
	var rules: TurnRules = load("res://data/turn_rules.tres")
	b = _battle(_def(&"mosslim", [], 10))
	var buf := TurnActionBuffer.new(rules)
	for i in 3:
		buf.add(_action(&"sword"))
	var one := _battle(_def(&"mosslim", [], 99999))
	var buf2 := TurnActionBuffer.new(rules)
	for i in 3:
		buf2.add(_action(&"sword"))
	var full: int = buf2.resolve(one).damage
	_check(full > 10, "3 スピンぶんのダメージ（%d）" % full)
	var plan: Dictionary = buf.resolve(b)
	_check(b.units[0].overkill == full - 10, "残りの攻撃も余りに数える（%d = %d − 10）" % [b.units[0].overkill, full])
	_check(_types(plan.events).count(&"overkill") == 1 and _types(plan.events).count(&"enemy_down") == 1, "格付けは敵ごとに 1 回だけ")
	_check(b.outcome == Battle.Outcome.WIN and b.enemy_hp == 0, "余りの計算で敵の状態は変わらない")
	# 先に倒した敵は一撃の余りだけ。残りの攻撃は次の敵へ向かう
	b = _battle(_def(&"mosslim", [], 10), [_def(&"mosslim", [], 99999)] as Array[EnemyData])
	buf = TurnActionBuffer.new(rules)
	for i in 3:
		buf.add(_action(&"sword"))
	buf.resolve(b)
	_check(b.units[0].overkill < full - 10 and b.units[1].hp < 99999, "敵が残っていれば、残りの攻撃は次の敵へ")


func _test_drops() -> void:
	# 変異した敵は必ず素材を落とす。余りが大きいと増えるが、上限がある
	var run := _run(41)
	run.choose_node(run.next_nodes()[0].id)
	EnemyMutations.apply(run.enemy, [&"giant"] as Array[StringName])
	var mat := run.enemy.material
	_fight(run)
	_check(int(run.collection.materials.get(mat, 0)) == 1 and (run.last_battle.materials as Array).size() == 1, "変異した敵は素材を必ず落とす")
	run = _run(41)
	run.choose_node(run.next_nodes()[0].id)
	EnemyMutations.apply(run.enemy, [&"giant"] as Array[StringName])
	_fight(run, 999999)
	_check(int(run.collection.materials.get(mat, 0)) == 3, "JACKPOT KILL で素材 +2")
	_check((run.last_battle.overkills as Array).size() == 1 and int(run.stats.overkills) == 1, "オーバーキルの記録")
	# 二重に受け取らない
	var before := run.collection.materials.duplicate()
	run.finish_battle()
	_check(run.collection.materials == before, "決着は 1 回しか取り込まない")
	# 素材の割合（変異なし、ちょうど倒す）
	var got := 0
	for i in 200:
		var r2 := _run(500 + i)
		r2.choose_node(r2.next_nodes()[0].id)
		_fight(r2)
		got += 1 if not r2.collection.materials.is_empty() else 0
	_check(got > 45 and got < 85, "ふつうの敵が素材を落とす割合（%d / 200）" % got)


func _test_bestiary() -> void:
	var run := _run(51)
	run.choose_node(run.next_nodes()[0].id)
	EnemyMutations.apply(run.enemy, [&"iron"] as Array[StringName])
	var id := run.enemy.id
	_fight(run)
	var rec := run.collection.enemy_record(id)
	_check(int(rec.seen) == 1 and int(rec.kills) == 1 and int(rec.max_hit) > 0 and rec.mutations.has(&"iron"), "図鑑: 遭遇・撃破・最大ダメージ・変異")
	# 3 回倒すごとに設計図
	var c := run.collection
	for i in 2:
		var r2 := RunState.new()
		r2.collection = c
		r2.start(51, _game(51))
		r2.choose_node(r2.next_nodes()[0].id)
		_fight(r2)
	_check(int(c.enemy_record(id).kills) == 3 and c.blueprints.size() == 1, "3 回倒すと素材の設計図（%s）" % str(c.blueprints))
	# 保存して戻しても同じ。以前のセーブには図鑑が無い
	var c2 := Collection.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	_check(c2.bestiary == c.bestiary, "図鑑の保存")
	var old := c.to_dict()
	old.erase("bestiary")
	_check(Collection.from_dict(old).bestiary.is_empty() and Collection.from_dict(old).materials == c.materials, "以前のセーブも読める")
	# 部位の記録
	var b := _battle(_def(&"fate_warden"))
	while b.units[0].parts_left() > 0:
		b.strike(20, &"test")
	_check(b.units[0].parts_broken.has(&"shield"), "壊した部位を記録する")


func _test_save() -> void:
	var run := _run(61)
	run.force_rare = &"rogue_engine"
	run.choose_node(run.next_nodes()[0].id)
	EnemyMutations.apply(run.enemy, [&"giant"] as Array[StringName])
	var r2 := RunState.from_dict(JSON.parse_string(JSON.stringify(run.to_dict())), _game(62))
	_check(r2.rare_encounter and r2.rares_met == 1 and r2.enemy.mutations == run.enemy.mutations and r2.enemy.max_hp == run.enemy.max_hp and r2.enemy.display_name == run.enemy.display_name, "変異と乱入の保存")
	var d := run.to_dict()
	for k in ["rare_encounter", "rares_met"]:
		d.erase(k)
	for x: Dictionary in d.enemies:
		x.erase("mutations")
	_check(RunState.from_dict(JSON.parse_string(JSON.stringify(d)), _game(63)).screen == RunState.Screen.BATTLE, "以前のセーブも読める")


## 変異・乱入・素材の抽選は、マップや報酬の乱数を進めない。
func _test_fair_rng() -> void:
	var a := _run(71)
	var b := _run(71)
	b.mutations = b.mutations.duplicate()
	b.mutations.normal_percent = PackedInt32Array([100, 100, 100])
	b.mutations.min_battles = 0
	a.choose_node(a.next_nodes()[0].id)
	b.choose_node(b.next_nodes()[0].id)
	_check(a.rng.state == b.rng.state and a.enemy.id == b.enemy.id and not b.enemy.mutations.is_empty(), "変異の有無でランの乱数は変わらない")

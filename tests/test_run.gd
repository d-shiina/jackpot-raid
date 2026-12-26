extends SceneTree
## 敵の行動・防御回転・戦闘レリック・ラン構造（マップ・報酬・ショップ・休憩・イベント・セーブ）の自動テスト（描画なし）。
## 使い方: godot --headless --path . -s tests/test_run.gd

var _fail := 0
var _count := 0
var _clock := 0


func _initialize() -> void:
	_test_enemy_actions()
	_test_enemy_data()
	_test_line_judge_relics()
	_test_guard_and_relics_in_game()
	_test_map()
	_test_run_flow()
	_test_shop_rest_event()
	_test_offers_fit()
	_test_save_load()
	_test_determinism()
	_test_equipment()
	_test_awakening()
	_test_lottery_boards()
	print("%d checks, %d failed" % [_count, _fail])
	quit(1 if _fail > 0 else 0)


func _check(cond: bool, what: String) -> void:
	_count += 1
	if not cond:
		_fail += 1
		printerr("FAIL: ", what)


func _rules() -> GameRules:
	return load("res://data/game_rules.tres")


func _game(seed_value: int = 1) -> SlotGame:
	var m := SlotMachine.new(load("res://data/slot_config.tres"))
	var g := SlotGame.new(m, _rules(), RngService.new(seed_value), load("res://data/rush_rules.tres"),
		load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	return g


func _enemy(actions: Array, hp: int = 100) -> EnemyData:
	var e := EnemyData.new()
	e.id = &"test"
	e.display_name = "試験体"
	e.max_hp = hp
	for a: Array in actions:
		e.actions.append(EnemyActionData.make(a[0], a[1], a[2] if a.size() > 2 else 1))
	return e


func _types(ev: Array) -> Array:
	return ev.map(func(e: Dictionary) -> StringName: return e.type)


func _test_enemy_actions() -> void:
	var r := _rules()
	# 連撃はブロックを 1 発ずつ削る
	var b := Battle.new(r, 100, _enemy([[&"multi_attack", 4, 3]]))
	b.player_block = 6
	var pv := b.preview_incoming()
	_check(pv.damage == 6 and pv.blocked == 6, "予想被ダメージ: 4×3 をブロック 6 で受けると 6（%s）" % str(pv))
	var hp := b.player_hp
	var ev := b.resolve_enemy()
	_check(hp - b.player_hp == 6 and _types(ev).count(&"damage_player") == 3 and ev.back().type == &"enemy_action", "連撃は 3 回、最後に enemy_action")
	_check(b.player_hp == pv.hp_after, "予想と実際が一致")
	# 大技の準備 → 大技、強化で攻撃力が上がる
	var b2 := Battle.new(r, 100, _enemy([[&"charge", 0], [&"attack", 20], [&"buff", 50], [&"attack", 10]]))
	var it := b2.enemy_intent()
	_check(it.kind == &"charge" and it.next_label == "攻撃", "準備の予告に次の大技の名前")
	hp = b2.player_hp
	b2.resolve_enemy()
	_check(b2.player_hp == hp, "準備のターンは何もしない")
	b2.resolve_enemy()
	_check(hp - b2.player_hp == 20, "大技 20")
	b2.resolve_enemy()
	_check(b2.enemy_strength_percent == 50 and b2.enemy_intent().damage == 15, "強化 +50% で次の攻撃 10 → 15")
	# 毒: ブロック無視、毎ターン 1 減る
	var b3 := Battle.new(r, 100, _enemy([[&"poison", 3], [&"guard", 5]]))
	b3.player_block = 99
	hp = b3.player_hp
	b3.resolve_enemy()
	_check(hp - b3.player_hp == 3 and b3.player_poison == 2, "毒 3 はブロックを無視して 3、残り 2")
	_check(b3.preview_incoming().damage == 2, "予想に毒を含む")
	b3.resolve_enemy()
	_check(hp - b3.player_hp == 5 and b3.player_poison == 1 and b3.enemy_block == 5, "毒は 1 ずつ減る")
	# 回転妨害
	var g := _game()
	g.start_battle(_enemy([[&"jam", 1], [&"attack", 1]], 9999))
	_check(g.spins_left == 3, "通常は 3 回")
	g.battle.resolve_enemy()
	g._begin_turn()
	_check(g.spins_left == 2 and g.battle.spin_penalty == 0, "回転妨害で次のターンは 2 回")
	# 最初の行動の位置
	var b4 := Battle.new(r, 100, _enemy([[&"attack", 1], [&"attack", 2], [&"attack", 3]]), 2)
	_check(b4.enemy_intent().value == 3, "最初の行動を途中から始められる")
	# 旧形式の敵
	var b5 := Battle.new(r)
	_check(b5.enemy_name == r.enemy_name and b5.enemy_max_hp == r.enemy_max_hp and b5.enemy_intent().value == r.enemy_intent_values[0], "EnemyData なしは GameRules の敵")


func _test_enemy_data() -> void:
	var run := RunState.new()
	var tiers := {}
	var ok := true
	for e: EnemyData in run._enemies:
		tiers[e.tier] = int(tiers.get(e.tier, 0)) + 1
		ok = ok and e.max_hp > 0 and not e.actions.is_empty() and e.display_name != ""
		for a in e.actions:
			ok = ok and a.kind in [&"attack", &"multi_attack", &"charge", &"guard", &"buff", &"poison", &"jam",
				&"gaze", &"shell", &"heal_ally", &"steal", &"mimic", &"counter", &"count", &"devour", &"rest"]
	_check(ok, "敵データがすべて読めて、行動の種類が正しい")
	for a in range(1, 4):
		var has := {}
		for e in run.encounters.entries:
			if e.acts.has(a):
				has[e.tier] = true
		_check(has.has(&"normal") and has.has(&"elite") and has.has(&"boss"), "第 %d 幕に通常・強敵・ボスがいる" % a)
	_check(run._events.size() >= 6, "イベントが 6 つ以上")
	_check(run.relic_catalog.ids.size() >= 30 and not run.relic_catalog.has(&"chrono_set_2"), "レリックの一覧（セット効果は除く）: %d" % run.relic_catalog.ids.size())


func _test_line_judge_relics() -> void:
	var r := _rules()
	var cfg: SlotConfig = load("res://data/slot_config.tres")
	# 盤面を自由に作るため、3 本のリールを絵柄の並びで作る
	var c := cfg.duplicate(true)
	var mk := func(syms: Array) -> ReelStrip:
		var s := ReelStrip.new()
		var arr: Array[StringName] = []
		for x in syms:
			arr.append(x)
		s.symbols = arr
		return s
	# 中段: 剣 / ドクロ / 盾。上段: 剣 / 剣 / ブランク。下段: 盾 / 盾 / 剣
	c.strips.assign([mk.call([&"shield", &"sword", &"sword", &"blank", &"blank"]), mk.call([&"shield", &"skull", &"sword", &"blank", &"blank"]),
		mk.call([&"sword", &"shield", &"blank", &"blank", &"blank"])])
	var idx := PackedInt32Array([1, 1, 1])
	_check(LineJudge.evaluate(c, r, idx).is_empty(), "レリックなしでは何も成立しない")
	var two: Array = LineJudge.evaluate_with(c, r, idx, {"min_match": 2})
	_check(two.size() >= 1 and two.all(func(w: Dictionary) -> bool: return w.get("relic", false)), "妥協の悪魔: 2 つで成立（%s）" % str(two))
	var cw: Array = LineJudge.evaluate_with(c, r, idx, {"center_wild": true})
	var has_center := cw.any(func(w: Dictionary) -> bool: return c.paylines[w.line].rows[1] == 0)
	_check(cw.is_empty() or has_center, "禁断の契約: 中段の万能（成立するなら中段を通る）")
	var c2 := cfg.duplicate(true)
	c2.strips.assign([mk.call([&"blank", &"sword", &"blank"]), mk.call([&"blank", &"sword", &"blank"]), mk.call([&"blank", &"heart", &"blank"])])
	var dup: Array = LineJudge.evaluate_with(c2, r, PackedInt32Array([1, 1, 1]), {"copy_left_to_right": true})
	_check(dup.any(func(w: Dictionary) -> bool: return w.symbol == &"sword" and w.get("relic", false)), "悪魔の複製機: 右を左と同じに扱う")
	var c3 := cfg.duplicate(true)
	c3.strips.assign([mk.call([&"blank", &"sword", &"blank"]), mk.call([&"blank", &"skull", &"blank"]), mk.call([&"blank", &"sword", &"blank"])])
	var tw: Array = LineJudge.evaluate_with(c3, r, PackedInt32Array([1, 1, 1]), {"extra_wild": [&"skull"]})
	_check(tw.any(func(w: Dictionary) -> bool: return w.symbol == &"sword"), "裏切りの仮面: ドクロをワイルドに")
	var c4 := cfg.duplicate(true)
	c4.strips.assign([mk.call([&"blank", &"seven", &"blank"]), mk.call([&"blank", &"seven", &"blank"]), mk.call([&"blank", &"heart", &"blank"])])
	_check(LineJudge.evaluate_with(c4, r, PackedInt32Array([1, 1, 1]), {"min_match": 2}).is_empty(), "ボーナス絵柄は 2 つでは成立しない")


func _test_guard_and_relics_in_game() -> void:
	var g := _game(5)
	g.start_battle(_enemy([[&"attack", 1]], 99999))
	g.set_guard_spin(true)
	var res := _spin(g)
	_check(res.get("guard_spin", false) and res.attack_percent == g.rules.guard_spin_attack_percent, "防御回転: 攻撃 %d%%" % int(res.get("attack_percent", 0)))
	var gb: Array = (res.player_events as Array).filter(func(e: Dictionary) -> bool: return e.get("source", &"") == &"guard_spin")
	_check(gb.size() == 1 and gb[0].amount == g.rules.guard_spin_block, "防御回転の基礎ブロック")
	res = _spin(g)
	_check(not res.get("guard_spin", true), "防御回転は 1 回ごと")
	_check(g.battle_log.spins == 2 and g.battle_log.guard_spins == 1, "戦闘の記録")
	# パス（U-207）
	var gp := _game(7)
	gp.auto_advance = false
	gp.start_battle(_enemy([[&"attack", 4]], 9999))
	var hp_p := gp.battle.player_hp
	_check(gp.phase == SlotGame.Phase.PLAYER_READY and gp.pass_turn() and gp.spins_left == 0, "回転権を残してパス")
	_check(gp.phase != SlotGame.Phase.PLAYER_READY and not gp.pass_turn(), "敵の手番中はパスできない")
	gp.finish_player_battle()
	gp.finish_enemy_turn()
	_check(gp.battle.player_hp == hp_p - 4 and gp.phase == SlotGame.Phase.PLAYER_READY and gp.spins_left == gp.rules.spins_per_turn, "パスすると敵が動き、次のターンは回転権が満タン")
	# 戦闘レリック
	var g2 := _game(6)
	var hp0 := g2.player_max_hp()
	g2.add_battle_relic(load("res://data/relics/battle/iron_heart.tres"))
	_check(g2.player_max_hp() == hp0 + 12 and g2.battle.player_max_hp == hp0 + 12, "鉄の心臓で最大 HP +12")
	g2.add_battle_relic(load("res://data/relics/battle/fourth_coin.tres"))
	g2.add_battle_relic(load("res://data/relics/battle/morning_shield.tres"))
	g2.start_battle(_enemy([[&"attack", 1]], 9999))
	_check(g2.spins_left == 4 and g2.battle.player_block == 10, "四枚目の硬貨で 4 回、朝露の盾でブロック 10")
	g2.add_battle_relic(load("res://data/relics/battle/whetstone.tres"))
	var b := g2.battle
	var before := b.enemy_hp
	b.resolve_player([{"line": 1, "symbol": &"sword"}], 100, 1, PackedInt32Array([1, 1, 1, 1, 1]), 0)
	_check(before - b.enemy_hp == 6 * 130 / 100, "砥石で剣 +30%")
	g2.add_battle_relic(load("res://data/relics/battle/compromise_demon.tres"))
	_check(g2.battle_mods.judge_mods().get("min_match", 3) == 2, "妥協の悪魔が判定に届く")


## 1 回転ぶん操作して結果を返す。
func _spin(g: SlotGame) -> Dictionary:
	var out: Array = [{}]
	var cb := func(res: Dictionary) -> void: out[0] = res
	g.turn_resolved.connect(cb)
	_clock += 10000000 + g.machine.reels[0].pos_mk_at(0)   # 時刻は戻さない（戻ると、レバーが通らない）
	var t := _clock
	g.machine.lever_on(t)
	for i in 3:
		t += 900000
		g.machine.stop_reel(i, t)
	g.machine.advance(t + 3000000)
	g.turn_resolved.disconnect(cb)
	return out[0]


func _test_map() -> void:
	var rules: RunRules = load("res://data/run_rules.tres")
	var ok_reach := true
	var ok_types := true
	var ok_rows := true
	var kinds := {}
	var longest := 0
	for s in 30:
		var rng := RandomNumberGenerator.new()
		rng.seed = 1000 + s
		var m := RunMap.generate(rules, rng)
		# どの開始ノードからもボスへ行ける
		for start in m.start_ids():
			ok_reach = ok_reach and _reaches(m, start, m.boss_id)
		var types_by_row := {}
		for n in m.nodes:
			if n.type == &"boss":
				continue
			ok_types = ok_types and not (n.type == &"elite" and n.row < rules.elite_min_row)
			ok_types = ok_types and not (n.row == 0 and n.type != &"battle")
			ok_types = ok_types and not (n.row == rules.map_rows - 1 and n.type != &"rest")
			ok_types = ok_types and not n.links.is_empty()
			kinds[n.type] = int(kinds.get(n.type, 0)) + 1
			for l: int in n.links:
				ok_rows = ok_rows and m.node(l).row == n.row + 1
		ok_rows = ok_rows and m.start_ids().size() >= 2
		for start in m.start_ids():
			longest = maxi(longest, _fight_streak(m, start, 0))
	_check(ok_reach, "どの開始ノードからもボスへ行ける（30 通り）")
	_check(ok_types, "最初は戦闘・最後は休憩・序盤に強敵なし・行き止まりなし")
	_check(ok_rows, "道は 1 段ずつ上へ、開始は 2 か所以上")
	_check(longest <= int(rules.max_streak[&"battle"]), "どの道でも、戦闘と強敵が続くのは %d 回まで（最長 %d）" % [rules.max_streak[&"battle"], longest])
	_check(int(kinds[&"battle"]) > int(kinds[&"event"]) and int(kinds[&"event"]) > int(kinds[&"trial"]) and int(kinds[&"trial"]) > 30 and int(kinds[&"workshop"]) > 30,
		"戦闘 > 出来事 > 試練・工房の順に多く、試練と工房はどの地図にも平均 1 つ以上（%s）" % [kinds])


## この先の道で、戦闘と強敵がいちばん長く続く数。
func _fight_streak(m: RunMap, id: int, run: int) -> int:
	var n := m.node(id)
	if n.type == &"boss":
		return run
	run = run + 1 if n.type in [&"battle", &"elite"] else 0
	var best := run
	for l: int in n.links:
		best = maxi(best, _fight_streak(m, l, run))
	return best


func _reaches(m: RunMap, from: int, to: int) -> bool:
	if from == to:
		return true
	for l: int in m.node(from).links:
		if _reaches(m, l, to):
			return true
	return false


func _win_battle(run: RunState, g: SlotGame) -> void:
	run.begin_battle(g)
	while g.battle.outcome == Battle.Outcome.ONGOING:   # 敵は 1〜3 体。盾や殻で 1 回では倒れないこともある
		g.battle.strike(999999, &"test")
	run.finish_battle(g)


func _test_run_flow() -> void:
	var g := _game(11)
	var run := RunState.new()
	var changes := [0]
	run.changed.connect(func() -> void: changes[0] += 1)
	run.start(42, g)
	_check(run.screen == RunState.Screen.MAP and run.act == 1 and run.hp == g.player_max_hp() and run.gold == run.rules.start_gold, "ラン開始")
	var nxt := run.next_nodes()
	_check(nxt.size() >= 2 and nxt.all(func(n: Dictionary) -> bool: return n.type == &"battle"), "最初は戦闘を選ぶ")
	_check(not run.choose_node(9999).ok, "行けないノードは選べない")
	var r := run.choose_node(nxt[0].id)
	_check(r.ok and run.screen == RunState.Screen.BATTLE and run.current_enemy() != null and run.current_enemy().tier == &"normal", "戦闘へ")
	run.begin_battle(g)
	_check(g.battle.enemy_name == run.enemy.display_name and g.battle.enemy_max_hp == run.enemy.max_hp, "SlotGame に敵が渡る")
	g.battle.player_hp -= 13
	g.battle.strike(999999, &"test")
	var fin := run.finish_battle(g)
	_check(fin.ok and run.screen == RunState.Screen.REWARD and run.hp == g.player_max_hp() - 13, "勝つと報酬、HP は持ち越し（%d）" % run.hp)
	var rw := run.rewards()
	_check(rw.size() == 1 and rw[0].kind == &"boost" and (rw[0].choices as Array).size() == 3, "ふつうの戦闘の報酬は、強化の 3 択だけ")
	_check(run.gold == run.rules.start_gold + int(fin.gold) and int(fin.gold) > 0, "ゴールドは自動で受け取る")
	_check(not run.take_reward(0).ok, "選択肢が要る")
	var lens := [g.build.length(0), g.build.length(1), g.build.length(2)]
	var tr := run.take_reward(0, 0)
	_check(tr.ok and not tr.has("reel_edit") and run.pending_reel_edit().is_empty() and run.screen == RunState.Screen.MAP, "1 回選ぶだけでマップへ（配置画面は開かない）")
	_check(lens == [g.build.length(0), g.build.length(1), g.build.length(2)], "コマ数は変わらない")
	# 負けるとラン終了
	var run2 := RunState.new()
	var g2 := _game(12)
	run2.start(7, g2)
	run2.choose_node(run2.next_nodes()[0].id)
	run2.begin_battle(g2)
	g2.battle.player_hp = 1
	g2.battle.player_block = 0
	while g2.battle.outcome == Battle.Outcome.ONGOING:
		g2.battle.resolve_enemy()
	run2.finish_battle(g2)
	_check(run2.screen == RunState.Screen.RUN_LOST, "負けるとラン終了")
	# ボスまで進めて次の幕へ
	var run3 := RunState.new()
	var g3 := _game(13)
	run3.start(99, g3)
	var guard := 0
	while run3.act == 1 and guard < 40:
		guard += 1
		_advance_any(run3, g3)
	_check(run3.act == 2 and run3.screen == RunState.Screen.MAP and run3.stats.bosses == 1, "ボスを倒すと第 2 幕")
	while run3.screen != RunState.Screen.RUN_WON and run3.screen != RunState.Screen.RUN_LOST and guard < 200:
		guard += 1
		_advance_any(run3, g3)
	_check(run3.screen == RunState.Screen.RUN_WON and run3.stats.bosses == 3, "3 幕のボスを倒すとクリア")
	# 最後のボスのあとは、使う場面のない報酬を出さない。素材と踏破の記録は残る（D-129）
	var run4 := RunState.new()
	var g4 := _game(14)
	run4.collection = Collection.new()
	run4.start(100, g4)
	guard = 0
	while run4.screen != RunState.Screen.RUN_WON and guard < 200:
		guard += 1
		if run4.final_boss() and run4.screen == RunState.Screen.BATTLE:
			run4.begin_battle(g4)
			for u in g4.battle.units:
				u.hp = 0
			g4.battle.outcome = Battle.Outcome.WIN
			run4.finish_battle(g4)
			break
		_advance_any(run4, g4)
	_check(run4.screen == RunState.Screen.RUN_WON and run4.rewards().is_empty() and run4.pending_reel_edit().is_empty(), "最後のボスに勝つと、選ぶ報酬なしで踏破の記録へ進む")
	_check(run4.collection.clears == 1 and int(run4.last_battle.get("material_count", 0)) > 0 and str(run4.last_battle.get("blueprint", "")) != "", "素材・設計図・踏破の記録は残る")


## 通常の絵柄のコマ（ボーナス絵柄でない）を探す。
func _plain_index(g: SlotGame, reel: int) -> int:
	for i in g.build.length(reel):
		var s := g.build.cell_at(reel, i).symbol_id
		if not g.rules.is_bonus(s) and s != &"wild":
			return i
	return 0


## どの画面でも先へ進める（戦闘は勝ち、報酬は全部飛ばす）。
func _advance_any(run: RunState, g: SlotGame) -> void:
	match run.screen:
		RunState.Screen.MAP:
			run.choose_node(run.next_nodes()[0].id)
		RunState.Screen.BATTLE:
			_win_battle(run, g)
		RunState.Screen.REWARD:
			run.skip_rewards()
		RunState.Screen.SHOP, RunState.Screen.EVENT, RunState.Screen.TRIAL, RunState.Screen.WORKSHOP:
			run.leave()
		RunState.Screen.REST:
			run.rest(&"heal")


func _test_shop_rest_event() -> void:
	var g := _game(21)
	var run := RunState.new()
	run.start(5, g)
	# ショップを直接開く
	run.screen = RunState.Screen.SHOP
	run._make_shop()
	var items := run.shop_items()
	_check(items.size() == run.rules.shop_relics + run.rules.shop_reel_kinds.size() + run.equipment_rules.shop_count + 2, "ショップの品数 %d" % items.size())
	run.gold = 0
	_check(not run.buy(0).ok, "お金が足りなければ買えない")
	run.gold = 9999
	var relic_i := items.find(items.filter(func(x: Dictionary) -> bool: return x.kind == &"relic")[0])
	var n_relics := run.relic_ids.size()
	_check(run.buy(relic_i).ok and run.relic_ids.size() == n_relics + 1 and run.gold == 9999 - int(items[relic_i].price), "レリックを買う")
	_check(not run.buy(relic_i).ok, "売り切れ")
	run.hp = 1
	var heal_i := items.size() - 1
	run.buy(heal_i)
	_check(run.hp == 1 + run.max_hp * run.rules.shop_heal_percent / 100, "回復の霊薬")
	run.leave()
	_check(run.screen == RunState.Screen.MAP, "ショップを出る")
	# 休憩
	run.screen = RunState.Screen.REST
	run._rest_done = false
	run.hp = 10
	run.rest(&"heal")
	_check(run.hp == 10 + run.max_hp * run.rules.rest_heal_percent / 100 and run.screen == RunState.Screen.MAP, "休憩で回復")
	# イベント（全部の選択肢が例外なく動く）
	var ok := true
	for e: EventData in run._events:
		for oi in e.options.size():
			var rr := RunState.new()
			var gg := _game(30 + oi)
			rr.start(3, gg)
			rr.gold = 500
			rr.screen = RunState.Screen.EVENT
			rr._event = e
			rr._event_result = ""
			var res := rr.choose_event(oi)
			ok = ok and res.ok and (String(res.result_text) != "" or (res.has("next") and rr.event_view().id == res.next and rr.event_view().options.size() > 0))
			if res.has("reel_edit"):
				var at := _plain_index(gg, 1)
				if res.reel_edit.op == &"evolve":
					at = range(gg.build.length(1)).filter(func(i: int) -> bool: return gg.build.cell_at(1, i).symbol_id == gg.catalog.get_symbol(res.reel_edit.arg).evolves_from)[0]
				var ap := rr.apply_reel_edit(gg, {"reel": 1, "index": at, "at": 2})
				ok = ok and ap.ok
				if not ap.ok:
					printerr("  ", e.id, " ", oi, " ", ap)
	_check(ok, "イベントの全選択肢（リール改造を含む）")
	_test_event_pages()
	_test_workshop()
	_test_trial()


## 続きの場面: マスの抽選には出ず、選び終わるまで結果が出ない。手に入れた品の名前が結果に出る。
## 次のマスの種類を差し替えて入る。
func _enter(run: RunState, type: StringName) -> void:
	run.screen = RunState.Screen.MAP
	var n: Dictionary = run.next_nodes()[0]
	run.map.node(n.id).type = type
	run.choose_node(n.id)


func _test_workshop() -> void:
	for kind: StringName in [&"upgrade", &"remove", &"duplicate"]:
		var g := _game(61)
		var run := RunState.new()
		run.start(9, g)
		_enter(run, &"workshop")
		var gold := run.gold
		_check(run.screen == RunState.Screen.WORKSHOP and run.workshop(kind).ok and not run.workshop(kind).ok, "工房: %s を選べるのは 1 回だけ" % kind)
		var times := 0
		var sizes := 0
		while not run.pending_reel_edit().is_empty() and times < 5:
			times += 1
			var before := g.build.length(1)
			var ed := g.begin_reel_edit(run.pending_reel_edit().source)
			var at := _plain_index(g, 1)
			var ok: bool = {&"upgrade": func() -> bool: return ed.upgrade(1, at).ok, &"remove": func() -> bool: return ed.remove(1, at).ok,
				&"duplicate": func() -> bool: return ed.duplicate_cell(1, at, 1, at + 1).ok}[kind].call()
			var res := run.commit_reel_editor(g, ed)
			_check(ok and res.ok, "工房: %s を確定できる %s" % [kind, res])
			sizes += g.build.length(1) - before
			if times == 1 and kind == &"upgrade":
				var g2 := _game(61)
				var r2 := RunState.from_dict(run.to_dict(), g2)
				_check(int(r2.pending_reel_edit().get("repeat", 0)) == 1, "工房: 強化の途中でセーブしても、残り 1 つが続く")
		_check(times == (run.rules.workshop_upgrades if kind == &"upgrade" else 1) and sizes == {&"upgrade": 0, &"remove": -1, &"duplicate": 1}[kind] and run.gold == gold, "工房: %s は %d 回、コマ数 %+d、代金なし" % [kind, times, sizes])
		_check(run.screen == RunState.Screen.MAP, "工房のあとはマップ")
	var g3 := _game(62)
	var r3 := RunState.new()
	r3.start(9, g3)
	_enter(r3, &"workshop")
	r3.workshop(&"upgrade")
	r3.cancel_reel_edit()
	_check(r3.pending_reel_edit().is_empty() and r3.screen == RunState.Screen.MAP, "工房: 途中でやめられる")


func _test_trial() -> void:
	var rules: RunRules = load("res://data/run_rules.tres")
	var needs := rules.trial_tiers.map(func(t: Dictionary) -> int: return t.need)
	var sorted := needs.duplicate()
	sorted.sort()
	_check(needs == sorted and needs[0] == 0 and needs[-1] <= rules.trial_spins * (3 * rules.trial_points[0] + rules.trial_line_points), "試練の段階は 0 から始まり、小さい順で、届く範囲")
	var relic_need: int = rules.trial_tiers.filter(func(t: Dictionary) -> bool: return t.has("relic"))[0].need
	_check(rules.trial_spins * rules.trial_line_points >= relic_need, "試練: 3 回転ともそろえば、止めた評価によらずレリックに届く")
	# 停止 9 回ぶんの評価（0 = PERFECT … 3 = MISS）。[評価の並び, 期待する点, 狙った絵柄がそろった回転の数（先頭から）]
	for d: Array in [[[], 0, 0], [[], 3, 1], [[], 9, 3], [[2, 1, 2, 2, 3, 3, 2, 1, 3], 15, 3], [[2, 1, 2], 3], [[0, 0], 4], [[1, 1, 2, 2, 1, 1, 2, 2], 8], [[0, 0, 0, 0], 8], [[0, 1, 0, 2, 1, 1, 2, 2, 1], 11], [[0, 0, 0, 0, 0, 0], 12],
			[[0, 0, 0, 0, 0, 0, 0, 1], 15], [[0, 0, 0, 0, 0, 0, 0, 1, 2], 16], [[0, 0, 0, 0, 0, 0, 0, 0, 0], 18], [[0, 0, 0, 0, 0, 0, 0, 0, 0], 21, 1], [[0, 0, 0, 0, 0, 0, 0, 0, 0], 27, 3]]:
		var stops: Array = d[0]
		var lined: int = d[2] if d.size() > 2 else 0
		var g := _game(63)
		var run := RunState.new()
		run.start(9, g)
		_enter(run, &"trial")
		var v := run.trial_view()
		var gold := run.gold
		var relics := run.relic_ids.size()
		for spin in rules.trial_spins:
			var roles := range(3).all(func(r: int) -> bool: return int(g.build.role_counts(r).get(run.trial_view().symbol, 0)) > 0)
			if stops.is_empty() and lined == 0:
				_check(roles, "試練: 狙う絵柄が 3 本すべてにある（%s）" % run.trial_view().symbol)
			var grades := []
			for r in 3:
				grades.append(stops[spin * 3 + r] if spin * 3 + r < stops.size() else 3)
			if spin == 1:   # 途中でセーブして読み直しても続きから
				var g2 := _game(63)
				run = RunState.from_dict(run.to_dict(), g2)
				_check(run.trial_view().spin == 1 and run.trial_view().symbol != &"" and run.trial_view().perfects == stops.slice(0, 3).count(0) and run.trial_view().lined == [lined > 0], "試練: セーブの続き")
			run.record_trial_spin(grades, spin < lined)
		var tier: Dictionary = rules.trial_tiers.filter(func(t: Dictionary) -> bool: return int(d[1]) >= int(t.need))[-1]
		_check(run.trial_view().done and run.trial_view().points == d[1] and run.gold == gold + int(tier.gold) and run.relic_ids.size() == relics + int(tier.has("relic")) and str(run.trial_view().result_text) != "",
			"試練: %d 点で %s" % [d[1], RunState.trial_tier_text(tier)])
		_check(not run.record_trial_spin([0, 0, 0]).ok, "試練: 終わったあとは数えない")
		run.leave()
		_check(run.screen == RunState.Screen.MAP and v.spins == rules.trial_spins, "試練のあとはマップ")
	# そろったかの記録が無い、以前のセーブの途中の試練も続けられる
	var g3 := _game(63)
	var old := RunState.new()
	old.start(9, g3)
	_enter(old, &"trial")
	old.record_trial_spin([0, 1, 3])
	var saved := old.to_dict()
	saved.trial.erase("lined")
	old = RunState.from_dict(saved, _game(63))
	_check(old.trial_view().points == 3, "試練: 以前のセーブの途中の点")
	old.record_trial_spin([3, 3, 3], true)
	_check(old.trial_view().lined == [false, true] and old.trial_view().points == 6, "試練: 以前のセーブの続きは、そろった回転を正しい順で数える")


func _test_event_pages() -> void:
	var run := RunState.new()
	run.start(5, _game(77))
	var seen := {}
	for i in 60:
		var e := run._pick_event()
		seen[e.id] = true
		if e.page:
			seen.erase(e.id)
			_check(false, "続きの場面がマスに出た: %s" % e.id)
	_check(seen.size() >= 17, "1 幕の出来事は 17 種以上（%d）" % seen.size())
	var fresh := RunState.new()
	fresh.start(6, _game(78))
	var ids := range(12).map(func(_i: int) -> StringName: return fresh._pick_event().id)
	_check(range(12).all(func(i: int) -> bool: return ids.count(ids[i]) == 1), "12 回続けて別の出来事")
	run.screen = RunState.Screen.EVENT
	run._event = run._event_by_id(&"double_up_2")
	run._event_result = ""
	run.gold = 0
	var again := RunState.from_dict(JSON.parse_string(JSON.stringify(run.to_dict())), _game(79))
	_check(again.event_view().id == &"double_up_2", "続きの場面の途中でも保存できる")
	run.choose_event(0)
	_check(run.gold == 60 and run.event_view().result_text != "", "倍がけの台: 降りると 60 ゴールド")
	run._event = run._event_by_id(&"iron_coffin")
	run._event_result = ""
	var n := run.loadout.items.size()
	var res := run.choose_event(0)
	_check(run.loadout.items.size() == n + 1 and String(res.result_text).contains("装備「"), "出来事で装備が手に入り、名前が出る")
	run._event = run._event_by_id(&"broken_cabinet")
	run._event_result = ""
	var before: int = run.loadout.upgrades.values().reduce(func(a: int, b: int) -> int: return a + b, 0)
	run.choose_event(0)
	_check(run.loadout.upgrades.values().reduce(func(a: int, b: int) -> int: return a + b, 0) == before + 1, "出来事で部位が 1 段鍛えられる")


func _test_save_load() -> void:
	var g := _game(41)
	var run := RunState.new()
	run.start(1234, g)
	run.choose_node(run.next_nodes()[0].id)
	_win_battle(run, g)
	run.take_reward(0)
	run._gain_relic(&"iron_heart")
	run._gain_relic(&"setting_key")
	var d := run.to_dict()
	var json := JSON.stringify(d)
	var g2 := _game(42)
	var run2 := RunState.from_dict(JSON.parse_string(json), g2)
	_check(run2.screen == run.screen and run2.hp == run.hp and run2.max_hp == run.max_hp and run2.gold == run.gold, "セーブとロードで画面・HP・ゴールドが戻る")
	_check(run2.relic_ids == run.relic_ids and g2.player_max_hp() == g.player_max_hp() and g2.setting.value() == g.setting.value(), "レリックと設定が戻る")
	_check(JSON.stringify(run2.map_nodes()) == JSON.stringify(run.map_nodes()), "マップが戻る")
	_check(run2.rng.randi() == run.rng.randi(), "乱数の続きが一致")


func _test_determinism() -> void:
	var a := RunState.new()
	var b := RunState.new()
	a.start(777, _game(1))
	b.start(777, _game(2))
	_check(JSON.stringify(a.map_nodes()) == JSON.stringify(b.map_nodes()), "同じシードなら同じマップ")
	a.choose_node(a.next_nodes()[0].id)
	b.choose_node(b.next_nodes()[0].id)
	_check(a.enemy.id == b.enemy.id, "同じシードなら同じ敵")


## 主人公専用のシリーズは、ほかの主人公の店・設計図・鍛冶屋に出ない。
func _test_hero_set(cat: EquipmentCatalog) -> void:
	var own := cat.ids.filter(func(id: StringName) -> bool: return cat.get_item(id).hero == &"sakai")
	_check(own.size() == 3 and own.all(func(id: StringName) -> bool: return cat.get_item(id).set_id == &"kaisen_don"), "専用の装備は 3 種")
	var weights: Dictionary = load("res://data/equipment_rules.tres").rarity_weights
	for hero: StringName in [&"", &"explorer", &"mage", &"sakai"]:
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		var seen := 0
		for i in 1500:
			if own.has(cat.pick(rng, weights, &"", &"", [], hero)):
				seen += 1
		_check((seen > 0) == (hero == &"sakai"), "専用の装備が出るのは本人だけ（%s %d / 1500）" % [hero, seen])
		var col := Collection.new()
		var got: Array[StringName] = []
		while true:
			var id := col.next_blueprint(cat, &"ancient_shell", hero)
			if id == &"":
				break
			col.blueprints.append(id)
			got.append(id)
		_check(got.has(&"kaisen_cabinet") == (hero == &"sakai") and got.has(&"stone_button"), "設計図も本人だけ（%s）" % hero)
		_check(cat.sets_for(hero).has(&"kaisen_don") == (hero == &"sakai"), "鍛冶屋のシリーズも本人だけ（%s）" % hero)


func _test_equipment() -> void:
	var cat := EquipmentCatalog.load_default()
	_check(cat.ids.size() >= 15 and cat.sets.size() == 5, "装備 %d 個・シリーズ %d 個を読める" % [cat.ids.size(), cat.sets.size()])
	var kinds := {}
	for id in cat.ids:
		var e := cat.get_item(id)
		kinds[e.slot_kind] = int(kinds.get(e.slot_kind, 0)) + 1
		_check(e.base_effects.all(func(x: Resource) -> bool: return x is BattleRelicData or x is TimeRelicData or x is RushRelicData or x is LotteryRelicData), "%s の効果の型" % id)
	_check(int(kinds.get(&"cabinet", 0)) >= 4 and kinds.has(&"lever") and kinds.has(&"button") and kinds.has(&"core_board"), "全部位に装備がある")
	_test_hero_set(cat)
	# 装備なしなら結果は同じ（空の効果を入れても変わらない）
	var ga := _game(77)
	var gb := _game(77)
	var empty: Array[Resource] = []
	gb.set_equipment_effects(empty)
	ga.start_battle(_enemy([[&"attack", 3]], 9999))
	gb.start_battle(_enemy([[&"attack", 3]], 9999))
	var same := true
	for i in 6:
		var ra := _spin(ga)
		var rb := _spin(gb)
		same = same and JSON.stringify(ra) == JSON.stringify(rb)
	_check(same and ga.battle.enemy_hp == gb.battle.enemy_hp and ga.battle.player_hp == gb.battle.player_hp, "装備なしなら結果が同じ")
	# Loadout: 部位の制限・強化はスロットが持つ・セット
	var lo := Loadout.new()
	var cab := lo.add_item(&"thunder_eye_cabinet")
	var lev := lo.add_item(&"thunder_lever")
	var b1 := lo.add_item(&"thunder_button")
	var b2 := lo.add_item(&"thunder_button")
	_check(not lo.equip(lev, &"button_left").ok, "レバーはボタンの場所に付かない")
	lo.equip(cab, &"cabinet")
	lo.equip(lev, &"lever")
	_check(lo.set_counts().get(&"thunder_legacy", 0) == 2, "シリーズ 2 部位")
	var n2 := lo.active_effects().size()
	lo.equip(b1, &"button_left")
	_check(lo.set_counts().get(&"thunder_legacy", 0) == 3 and lo.active_effects().size() == n2 + 2, "3 部位でボタンの効果とセット 3 が加わる")
	lo.equip(b2, &"button_center")
	_check(lo.active_effects().size() == n2 + 3, "4 部位は 3 部位と同じセット効果（U-104）")
	lo.upgrade(&"button_left")
	lo.upgrade(&"button_left")
	_check(lo.active_effects().size() == n2 + 5, "+2 のスロットで強化効果 2 つ")
	lo.equip(b2, &"button_left")
	_check(lo.upgrades[&"button_left"] == 2 and lo.equipped(&"button_center") == null, "付け替えても強化値はスロットに残る")
	lo.upgrade(&"button_left")
	_check(not lo.can_upgrade(&"button_left") and lo.upgrade_cost(&"button_left") == -1, "強化は +3 まで")
	_check(not lo.can_upgrade(&"core_board"), "魔導基板は強化しない（U-119）")
	# 効果が実際に効く: 目押し型の筐体は PERFECT のリールの効果を足す
	var g := _game(80)
	var eff: Array[Resource] = []
	eff.assign(cat.get_item(&"thunder_eye_cabinet").effects_at(0))
	g.set_equipment_effects(eff)
	_check(g.battle_mods.perfect_effect_add == 25, "目押し型の筐体: PERFECT +25%")
	eff.assign(cat.get_item(&"iron_lever").effects_at(1))
	var hp0 := g.player_max_hp()
	g.set_equipment_effects(eff)
	_check(g.player_max_hp() == hp0 + 12 and g.battle_mods.perfect_effect_add == 0, "付け替えると前の効果が消え、新しい効果が効く")
	g.add_battle_relic(load("res://data/relics/battle/iron_heart.tres"))
	eff.clear()
	g.set_equipment_effects(eff)
	_check(g.player_max_hp() == hp0 + 12 and g.battle_mods.relic_ids == [&"iron_heart"], "装備を外してもレリックは残る")
	var board: Array[Resource] = []
	board.assign(cat.get_item(&"afterglow_board").effects_at(0))
	g.set_equipment_effects(board)
	_check(g.rush.mods.second_wind_extra_spins == 2 and g.rush_mods == g.rush.mods, "魔導基板の RUSH 効果が RUSH に届く")
	var hg: Array[Resource] = []
	hg.assign(cat.get_item(&"hourglass_lever").effects_at(3))
	g.set_equipment_effects(hg)
	_check(g.time_mods.assist_bp == 3000 and g.time_mods.assist_extra_spins == 1, "時間干渉の装備")
	# ラン: 初期の筐体・報酬・ショップ・休憩・セーブ・永続の所持品
	var gr := _game(90)
	var run := RunState.new()
	var col := Collection.new()
	col.owned[&"thunder_lever"] = 1
	run.collection = col
	run.start(55, gr, &"thunder_lever")
	_check(run.loadout.equipped(&"cabinet").id == &"shrine_cabinet" and run.loadout.equipped(&"lever").id == &"thunder_lever", "初期の筐体と持ち込みのレバー")
	_check(gr.battle_mods.guard_block_add == 2 and gr.battle_mods.role_power_bonus.get(&"bolt", 0) == 30, "ラン開始で装備の効果が SlotGame に入る")
	_check(not run.discard_equipment(1).ok and not run.discard_equipment(0).ok, "持ち込みと初期の筐体は分解できない")
	run.screen = RunState.Screen.SHOP
	run.gold = 0
	_check(not run.buy_upgrade(&"cabinet").ok, "ゴールドが無いと強化できない")
	run.gold = 1000
	var hp_before := run.max_hp
	var up := run.buy_upgrade(&"cabinet")
	_check(up.ok and run.gold == 1000 - run.equipment_rules.upgrade_gold[0] and run.max_hp == hp_before + 6, "ショップで部位強化（石の祠 +1 で最大 HP +6）")
	run._make_shop()
	var sh := run.shop_items()
	var ei := -1
	for i in sh.size():
		if sh[i].kind == &"equipment":
			ei = i
	_check(ei >= 0 and run.buy(ei).ok and run.loadout.items.size() == 3, "ショップで装備を買う")
	run.screen = RunState.Screen.REST
	run._rest_done = false
	var ro := run.rest_options()
	_check(ro.any(func(o: Dictionary) -> bool: return o.kind == &"forge" and o.enabled), "休憩に「部位を鍛える」")
	_check(run.rest(&"forge", &"lever").ok and run.loadout.upgrades[&"lever"] == 1, "休憩で部位強化")
	run._rest_done = false
	run.screen = RunState.Screen.REST
	var weak := run._weakest_slot()   # 店で買った装備しだいで変わる
	var weak_level := int(run.loadout.upgrades[weak])
	_check(run.loadout.equipped(weak) != null and weak_level <= 1 and run.rest(&"forge").ok and int(run.loadout.upgrades[weak]) == weak_level + run.equipment_rules.rest_upgrade_levels, "スロットを指定しなければ、段階の低い装備付きのスロット")
	# 持ち込みなしの見返り
	var run_nb := RunState.new()
	run_nb.start(56, _game(91))
	run_nb.offer_starting_equipment()
	var rw := run_nb.rewards()
	_check(run_nb.screen == RunState.Screen.REWARD and rw.size() == 1 and (rw[0].choices as Array).size() == run_nb.equipment_rules.no_bring_choices, "持ち込みなしはレア装備 3 択から")
	_check((rw[0].choices as Array).all(func(c: Dictionary) -> bool: return c.rarity in [&"rare", &"epic", &"legendary"]), "3 択はレア以上")
	run_nb.take_reward(0, 0)
	_check(run_nb.screen == RunState.Screen.MAP and run_nb.loadout.items.size() == 2, "受け取るとマップへ")
	# ボスの報酬: 装備 3 択と素材
	var gb2 := _game(92)
	var rb := RunState.new()
	rb.collection = col
	rb.start(57, gb2)
	rb.screen = RunState.Screen.BATTLE
	for e: EnemyData in rb._enemies:
		if e.id == &"dusk_warden":
			rb.enemy = e.duplicate(true)
	rb.current_id = rb.map.nodes.back().id
	rb.begin_battle(gb2)
	gb2.battle.strike(gb2.battle.enemy_hp, &"test")   # ちょうど倒す（余りのダメージで素材が増えないように）
	rb.finish_battle(gb2)
	var brw := rb.rewards()
	var eq_r := brw.filter(func(x: Dictionary) -> bool: return x.kind == &"equipment")
	_check(eq_r.size() == 1 and (eq_r[0].choices as Array).size() == rb.equipment_rules.boss_choices, "ボスは装備 3 択")
	_check(col.materials.get(&"blood_crystal", 0) == 2, "宵の番人から血の結晶（永続、持ち込みなしで +1）")
	_check(col.blueprints == [&"blood_altar_cabinet"] and rb.last_battle.get("blueprint", &"") == &"blood_altar_cabinet", "ボスを倒すと設計図")
	# 制作: 設計図（消えない）＋素材（消費）
	var altar := cat.get_item(&"blood_altar_cabinet")
	var lever := cat.get_item(&"blood_lever")
	col.add_material(&"blood_crystal", 1)
	_check(not col.can_craft(lever) and col.craft(lever).error == "設計図が無い", "設計図が無ければ作れない")
	_check(col.craft(altar).ok and col.owned.get(&"blood_altar_cabinet", 0) == 1 and col.materials[&"blood_crystal"] == 1, "設計図と素材で血の祭壇を作る")
	_check(not col.can_craft(altar) and col.blueprints.has(&"blood_altar_cabinet"), "素材が足りなければ作れない。設計図は残る")
	var col2 := Collection.from_dict(JSON.parse_string(JSON.stringify(col.to_dict())))
	_check(col2.owned == col.owned and col2.materials == col.materials and col2.codex == col.codex and col2.blueprints == col.blueprints, "永続の所持品の保存と読み込み")
	# セーブ
	var d: Dictionary = JSON.parse_string(JSON.stringify(run.to_dict()))
	var gr2 := _game(93)
	var run2 := RunState.from_dict(d, gr2)
	_check(JSON.stringify(run2.loadout.to_dict()) == JSON.stringify(run.loadout.to_dict()), "装備がセーブから戻る")
	_check(gr2.player_max_hp() == gr.player_max_hp() and gr2.battle_mods.guard_block_add == gr.battle_mods.guard_block_add, "装備の効果がセーブから戻る")
	# 戦闘中は付け替えられない
	run.screen = RunState.Screen.BATTLE
	_check(not run.equip(0, &"cabinet").ok, "戦闘中は付け替えない")


func _maxed(lo: Loadout, ids: Array) -> void:
	var slots := [&"cabinet", &"lever", &"button_left", &"button_center", &"button_right"]
	for i in ids.size():
		lo.equip(lo.add_item(ids[i]), slots[i])
		for k in 3:
			lo.upgrade(slots[i])


func _test_awakening() -> void:
	var lo := Loadout.new()
	_maxed(lo, [&"thunder_eye_cabinet", &"thunder_lever", &"thunder_button", &"thunder_button", &"thunder_button"])
	_check(lo.awakening().type == &"true" and lo.awakening().main_set == &"thunder_legacy", "同じシリーズ 5 部位・全部強化済みで真覚醒")
	var with_true := lo.active_effects().size()
	lo.upgrades[&"button_right"] = lo.rules.awaken_level - 1
	_check(lo.awakening().type == &"none" and lo.active_effects().size() < with_true, "強化していない部位があれば覚醒しない")
	lo = Loadout.new()
	_maxed(lo, [&"thunder_eye_cabinet", &"thunder_lever", &"thunder_button", &"fang_button", &"fang_button"])
	var aw := lo.awakening()
	_check(aw.type == &"fusion" and aw.main_set == &"thunder_legacy" and aw.sub_set == &"blood_pact", "3 + 2 で融合覚醒（主 雷・副 血）")
	lo = Loadout.new()
	_maxed(lo, [&"thunder_eye_cabinet", &"thunder_lever", &"fang_button", &"fang_button", &"stone_button"])
	aw = lo.awakening()
	_check(aw.type == &"unique" and aw.unique_slot == &"button_right", "2 + 2 + 単品でユニーク覚醒")
	lo = Loadout.new()
	_maxed(lo, [&"shrine_cabinet", &"iron_lever", &"stone_button", &"sword_button", &"heart_button"])
	_check(lo.awakening().type == &"enchant", "すべて単品はエンチャント覚醒")
	# 鍛冶屋のシリーズ変更で型が変わる
	var r := lo.change_series(1, &"blood_pact")
	lo.change_series(2, &"blood_pact")
	_check(r.ok and lo.set_counts().get(&"blood_pact", 0) == 2 and lo.awakening().type == &"enchant", "シリーズ変更は数に入る")
	lo.change_series(3, &"thunder_legacy")
	lo.change_series(4, &"thunder_legacy")
	_check(lo.awakening().type == &"unique", "シリーズ変更で 2 + 2 + 単品（筐体）に変わる")
	var d: Dictionary = JSON.parse_string(JSON.stringify(lo.to_dict()))
	var lo2 := Loadout.new()
	lo2.load_dict(d)
	_check(lo2.set_of(1) == &"blood_pact" and lo2.awakening().type == &"unique", "シリーズ変更がセーブから戻る")
	# ラン: 強化で覚醒すると結果に載る
	var g := _game(95)
	var run := RunState.new()
	run.start(58, g)
	for id in [&"thunder_lever", &"thunder_button", &"thunder_button", &"thunder_button"]:
		run._gain_equipment(id)
	run.equip(run.loadout.add_item(&"thunder_eye_cabinet"), &"cabinet")
	run.screen = RunState.Screen.SHOP
	run.gold = 100000
	var last := {}
	for s in [&"cabinet", &"lever", &"button_left", &"button_center", &"button_right"]:
		for k in run.equipment_rules.awaken_level:
			last = run.buy_upgrade(s)
	_check(last.has("awakening") and last.awakening.type == &"true", "最後の強化で真覚醒が結果に載る")
	_check(g.battle_mods.spins_per_turn_add == 1 and run.equipment_view().awakening.type == &"true", "回転権 +1 はセット 5 部位のぶんだけ（真覚醒では増えない、D-091）")
	var ok := run.change_series(1, &"blood_pact")
	_check(ok.ok and run.gold == 100000 - 60 * 5 - run.equipment_rules.series_change_gold, "ショップでシリーズ変更")


func _test_lottery_boards() -> void:
	var cat := EquipmentCatalog.load_default()
	var g := _game(96)
	var base := g.lottery_table()
	var eff: Array[Resource] = []
	eff.assign(cat.get_item(&"reverse_board").effects_at(0))
	g.set_equipment_effects(eff)
	var rev := g.lottery_table()
	_check(rev[0] == base[0] * 3 and rev[1] == base[1] * 3, "裏基板で成立確率 3 倍")
	_check(g.lot_mods.normal_power_percent == 50, "裏基板で通常の与ダメージ半減")
	eff.clear()
	g.set_equipment_effects(eff)
	_check(g.lottery_table() == base, "外すと元に戻る")
	# 天井: フラグなしが 12 回転続くと確定
	var gc := _game(97)
	gc.auto_advance = true
	eff.assign(cat.get_item(&"ceiling_board").effects_at(0))
	gc.set_equipment_effects(eff)
	gc.start_battle(_enemy([[&"attack", 0]], 999999))
	var hit := false
	var max_run := 0
	for i in 60:
		if gc.battle.outcome != Battle.Outcome.ONGOING:
			break
		var res := _spin(gc)
		max_run = maxi(max_run, gc.pity_count)
		hit = hit or res.get("pity_hit", false)
	_check(max_run <= 12 and hit, "天井の数は 12 を超えず、天井で確定が起きる（最大 %d）" % max_run)
	# 確変: ボーナスのあとの回転は確率 2 倍
	var gk := _game(98)
	eff.assign(cat.get_item(&"kakuhen_board").effects_at(0))
	gk.set_equipment_effects(eff)
	var b0 := gk.lottery_table()
	gk.after_bonus_left = 5
	var b1 := gk.lottery_table()
	_check(b1[0] == b0[0] * 2, "確変中は 2 倍")
	# 天井を外すと数は消える（付け直しで引き継がない）
	gc.pity_count = 7
	eff.clear()
	gc.set_equipment_effects(eff)
	_check(gc.pity_count == 0, "天井基板を外すと数が消える")


func _test_offers_fit() -> void:
	var g := _game()
	var run := RunState.new()
	run.start(5, g)
	# 剣と盾を 3 本とも上限まで
	for r in g.build.reel_count():
		for sym: StringName in [&"sword", &"shield"]:
			while int(g.build.role_counts(r).get(sym, 0)) < g.build_rules.max_same_symbol:
				(g.build.reels[r] as Array).append(g.build.new_cell(sym))
	var adds := 0
	var bad := 0
	for i in 600:
		var o := run._reel_offer()
		if o.op == &"add":
			adds += 1
			if g.catalog.role_of(o.arg) in [&"sword", &"shield"]:
				bad += 1
	_check(adds > 0 and bad == 0, "どのリールにも置けない絵柄は報酬・店に出ない（追加 %d 件中 %d 件）" % [adds, bad])

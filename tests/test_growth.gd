extends SceneTree
## 永続装備・段階的な覚醒・1 回で終わる報酬・シリーズの戦い方のテスト（D-132、D-133）。
## godot --headless --path . -s tests/test_growth.gd

const THUNDER := {&"cabinet": &"thunder_eye_cabinet", &"lever": &"thunder_lever", &"button_left": &"thunder_button", &"button_center": &"thunder_button", &"button_right": &"thunder_button"}

var _failed := 0
var _count := 0


func _initialize() -> void:
	_test_collection()
	_test_stages()
	_test_run()
	_test_pick()
	_test_old_save()
	_test_gamble()
	_test_blood()
	_test_maw()
	_test_orrery()
	print("growth: %d checks, %d failed" % [_count, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, text: String) -> void:
	_count += 1
	if not ok:
		_failed += 1
		printerr("FAIL: ", text)


func _game(s: int) -> SlotGame:
	var m := SlotMachine.new(load("res://data/slot_config.tres"))
	var g := SlotGame.new(m, load("res://data/game_rules.tres"), RngService.new(s), load("res://data/rush_rules.tres"),
		load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	return g


## 全部の装備を作ってあるコレクション。
func _rich(hero: StringName, wear: Dictionary) -> Collection:
	var c := Collection.new()
	var cat := EquipmentCatalog.load_default()
	for id in cat.ids:
		c.owned[id] = 1
	for s: StringName in wear:
		c.wear(hero, s, wear[s], cat, load("res://data/equipment_rules.tres"))
	return c


func _run(s: int, wear: Dictionary = {}, hero: StringName = &"explorer") -> RunState:
	var run := RunState.new()
	run.collection = _rich(hero, wear)
	run.character_id = hero
	run.start(s, _game(s))
	return run


func _test_collection() -> void:
	var cat := EquipmentCatalog.load_default()
	var r: EquipmentRules = load("res://data/equipment_rules.tres")
	var c := Collection.new()
	var first := c.worn(&"explorer", cat, r)
	_check(first.size() == 5 and first.values().all(func(id: StringName) -> bool: return r.starter_items.has(id)), "はじめから 5 部位がそろっている（%s）" % str(first))
	_check(not c.wear(&"explorer", &"lever", &"thunder_lever", cat, r), "作っていない装備は付けられない")
	c.owned[&"thunder_button"] = 1
	_check(c.wear(&"explorer", &"button_left", &"thunder_button", cat, r) and c.wear(&"explorer", &"button_right", &"thunder_button", cat, r), "1 つ作れば、どのボタンにも付けられる")
	_check(not c.wear(&"explorer", &"lever", &"thunder_button", cat, r), "違う部位には付かない")
	c.use_preset(&"explorer", 1, r)
	_check(c.worn(&"explorer", cat, r)[&"button_left"] == first[&"button_left"], "編成 2 は、はじめの装備のまま")
	c.wear(&"explorer", &"button_center", &"thunder_button", cat, r)
	_check(c.worn(&"mage", cat, r) == first, "編成はキャラクターごと")
	var back := Collection.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	_check(back.preset_in_use(&"explorer") == 1 and back.worn(&"explorer", cat, r, 0) == c.worn(&"explorer", cat, r, 0) and back.worn(&"explorer", cat, r)[&"button_center"] == &"thunder_button", "編成が保存される")
	_check(Collection.from_dict({"owned": {"thunder_lever": 2}}).worn(&"explorer", cat, r) == first, "以前の所持品だけのセーブも読める")


func _sets(lo: Loadout) -> Array:
	return lo.growth_view().map(func(x: Dictionary) -> int: return (x.lines as Array).size() if x.lines is Array else (x.lines as PackedStringArray).size())


func _test_stages() -> void:
	var cat := EquipmentCatalog.load_default()
	var shapes := {
		"5": [THUNDER, &"true"],
		"3+2": [{&"cabinet": &"thunder_eye_cabinet", &"lever": &"thunder_lever", &"button_left": &"thunder_button", &"button_center": &"fang_button", &"button_right": &"fang_button"}, &"fusion"],
		"2+2+1": [{&"cabinet": &"thunder_eye_cabinet", &"lever": &"thunder_lever", &"button_left": &"fang_button", &"button_center": &"fang_button", &"button_right": &"sword_button"}, &"unique"],
		"単品": [{}, &"enchant"],
	}
	for name: String in shapes:
		var lo := Loadout.new(null, cat)
		var wear: Dictionary = Collection.starter_loadout(cat, lo.rules)
		wear.merge(shapes[name][0], true)
		for s: StringName in wear:
			lo.equip(lo.add_item(wear[s]), s)
		var sizes := []
		for st in 3:
			lo.advance(st, 0)
			sizes.append(lo.active_effects().size())
			_check((lo.awakening().type == &"none") == (st < 2), "%s: 覚醒は 3 段目だけ（段 %d）" % [name, st])
		_check(lo.awakening().type == shapes[name][1], "%s: 覚醒の型（%s）" % [name, lo.awakening().type])
		_check(sizes[0] <= sizes[1] and sizes[1] < sizes[2], "%s: 段ごとに効果が増える（%s）" % [name, str(sizes)])
		if name != "単品":
			_check(sizes[0] < sizes[1], "%s: 2 段目でも必ず何かが開く" % name)
	var a := Loadout.new(null, cat)
	a.advance(1, 2)
	a.advance(1, 0)
	_check(a.upgrades[&"lever"] == 2, "強化は下がらない")


func _win(run: RunState, tier: StringName) -> void:
	var g := run.game
	var e: EnemyData = run._enemies.filter(func(x: EnemyData) -> bool: return x.tier == tier)[0].duplicate(true)
	run.enemy = e
	run.enemies = [e]
	run.wager = &""
	run.screen = RunState.Screen.BATTLE
	if tier == &"boss":
		run.current_id = run.map.nodes.back().id
	run.begin_battle(g)
	g.battle.strike(g.battle.enemy_hp + 9999, &"test")
	run.finish_battle(g)


func _test_run() -> void:
	var run := _run(11, THUNDER)
	_check(run.loadout.set_counts() == {&"thunder_legacy": 5} and run.loadout.stage == 0, "作った 5 部位を付けて始まる")
	_check(run.game.battle_mods.play.has("perfect_up") and not run.game.battle_mods.play.has("perfect_volt"), "1 幕は 2 部位の効果だけ")
	_check(run.game.awaken_styles.is_empty(), "1 幕では覚醒しない")
	_check(not run.can_change_equipment() and not run.rest_options().any(func(o: Dictionary) -> bool: return o.kind == &"forge"), "ランの中に装備の操作が無い")
	run._make_shop()
	_check(not run.shop_items().any(func(x: Dictionary) -> bool: return x.kind == &"equipment"), "店に装備は並ばない")
	run.offer_starting_equipment()
	_check(run.screen == RunState.Screen.MAP, "始まりに装備の 3 択は出ない")
	var mats: Dictionary = run.collection.materials
	_win(run, &"boss")
	_check(run.screen == RunState.Screen.REWARD and run.rewards().size() == 1, "幕の主の報酬は 1 回選ぶだけ")
	_check(mats.values().reduce(func(a: int, b: int) -> int: return a + b, 0) >= 2, "素材は自動で手に入る")
	run.take_reward(0, 0)
	_check(run.act == 2 and run.loadout.stage == 1 and run.game.battle_mods.play.has("perfect_volt"), "2 幕で 3 部位の効果が開く")
	_check(int(run.fresh_awakening.stage) == 1 and not (run.fresh_awakening.lines as PackedStringArray).is_empty(), "開いた中身が画面へ渡る")
	var d: Dictionary = JSON.parse_string(JSON.stringify(run.to_dict()))
	var back := RunState.from_dict(d, _game(12))
	_check(back.loadout.stage == 1 and back.game.battle_mods.play == run.game.battle_mods.play, "段階がセーブから戻る")
	_win(run, &"boss")
	run.take_reward(0, 0)
	_check(run.act == 3 and run.loadout.awakening().type == &"true" and not run.game.awaken_styles.is_empty(), "3 幕で真覚醒")
	_check(run.fresh_awakening.awakening.type == &"true", "真覚醒の合図")
	_win(run, &"boss")
	_check(run.screen == RunState.Screen.RUN_WON and int(run.collection.owned[&"thunder_lever"]) == 1, "踏破しても装備は残る")
	run.start(13, run.game)
	_check(run.loadout.stage == 0 and run.loadout.set_counts() == {&"thunder_legacy": 5} and int(run.loadout.upgrades[&"lever"]) == 0, "次のランは同じ装備で、覚醒と強化は最初から")


func _test_pick() -> void:
	var kinds := {}
	for s in 30:
		var run := _run(100 + s)
		_win(run, &"elite")
		var rw := run.rewards()
		_check(rw.size() == 1 and rw[0].kind == &"pick" and (rw[0].choices as Array).size() == 3, "強敵は 3 つから 1 つ")
		var i := s % 3
		var c: Dictionary = rw[0].choices[i]
		kinds[c.kind] = true
		var r := run.take_reward(0, i)
		_check(r.ok, "受け取れる")
		if c.kind == &"relic":
			_check(run.relic_ids.has(c.id) and run.screen == RunState.Screen.MAP, "レリックは選んだらそのままマップへ")
		else:
			_check(r.has("reel_edit") and run.screen == RunState.Screen.REWARD, "改造は置く場所を選ぶ")
			run.cancel_reel_edit()
			_check(run.screen == RunState.Screen.MAP, "置き終わるとマップへ")
	_check(kinds.has(&"relic") and kinds.size() >= 2, "レリックと改造の両方が並ぶ（%s）" % str(kinds.keys()))
	var run := _run(31)
	_win(run, &"boss")
	var ch: Array = run.rewards()[0].choices
	_check(ch.size() == 4 and ch[3].kind == &"board", "幕の主には、魔導基板が必ず 1 枚並ぶ")
	var board: StringName = ch[3].id
	run.take_reward(0, 3)
	_check(run.loadout.equipped(&"core_board").id == board, "選ぶと付く")
	_check(run.relics().any(func(x: Dictionary) -> bool: return x.id == board), "レリックの一覧に出る")


## 永続装備になる前の、ランの途中のセーブ。
func _test_old_save() -> void:
	var run := _run(41)
	var d: Dictionary = JSON.parse_string(JSON.stringify(run.to_dict()))
	(d.loadout as Dictionary).erase("stage")
	d.loadout.items = [{"id": "shrine_cabinet", "origin": "starter"}, {"id": "thunder_lever", "origin": "run"}]
	d.loadout.slots = {"cabinet": 0, "core_board": -1, "lever": 1, "button_left": -1, "button_center": -1, "button_right": -1}
	d.loadout.upgrades = {"cabinet": 0, "lever": 3}
	d.act = 2
	var back := RunState.from_dict(d, _game(42))
	_check(back.loadout.stage == 1 and back.loadout.upgrades[&"lever"] == 3 and back.loadout.equipped(&"lever").id == &"thunder_lever", "以前のランの途中からでも続けられる")


# ---------------------------------------------------------------- シリーズの戦い方

func _act(wins: Array, grades: Array = [0, 0, 0]) -> SpinAction:
	var a := SpinAction.new()
	for s: StringName in wins:
		a.wins.append({"symbol": s, "line": 0})
		a.line_mods.append({})
	a.grades = grades
	a.line_multipliers = PackedInt32Array([1, 1, 1, 1, 1])
	a.bolt_count = 3
	return a


func _battle(play: Dictionary) -> Battle:
	var e := EnemyData.new()
	e.id = &"dummy"
	e.max_hp = 100000
	var b := Battle.new(load("res://data/game_rules.tres"), 100, e)
	b.play = play
	return b


func _turn(b: Battle, actions: Array) -> Dictionary:
	var buf := TurnActionBuffer.new(load("res://data/turn_rules.tres"))
	for a: SpinAction in actions:
		buf.add(a)
	return buf.resolve(b)


func _test_gamble() -> void:
	var r: GameRules = load("res://data/game_rules.tres")
	var m := BattleModifiers.new()
	m.play = {"perfect_up": 40, "loose_cut": 20}
	_check(m.aim_effect(r, 0) == r.aim_effect(0) + 40 and m.aim_effect(r, 1) == r.aim_effect(1) - 20 and m.aim_effect(r, 3) >= 10, "雷神: PERFECT は強く、外すと弱い")
	var b := _battle({"perfect_volt": 2, "discharge_spin": 1})
	b.volt = b.rules.volt_cap - 2
	_turn(b, [_act([], [0, 0, 3])])
	_check(b.volt == 0 and b.bonus_spins == 1, "雷神: PERFECT 2 本で電力、放電で次のターンの回転 +1")
	var c := _battle({"perfect_volt": 2})
	_turn(c, [_act([&"sword"], [0, 1, 1])])
	_check(c.volt == 0, "雷神: PERFECT 1 本ではたまらない")


func _test_blood() -> void:
	var b := _battle({"heart_strike": 200, "heart_cut": 50})
	b.player_hp = 10
	var plain := _battle({})
	plain.player_hp = 10
	_turn(b, [_act([&"heart"])])
	_turn(plain, [_act([&"heart"])])
	_check(b.player_hp > 10 and b.player_hp - 10 == (plain.player_hp - 10) / 2 and plain.enemy_max_hp - plain.enemy_hp < b.enemy_max_hp - b.enemy_hp, "血族: ハートは回復が半分で、打撃になる（%d / %d）" % [b.player_hp, plain.player_hp])
	var full := _battle({"heart_strike": 300})
	_turn(full, [_act([&"heart"])])
	_check(full.player_hp == full.player_max_hp and full.enemy_max_hp - full.enemy_hp >= 15, "血族: HP が満タンでも、牙は減らない（%d）" % (full.enemy_max_hp - full.enemy_hp))
	var s := _battle({"skull_drain": 40})
	s.player_hp = 1
	_turn(s, [_act([&"skull"])])
	_check(s.player_hp > 1, "血族: ドクロの代償だけでは倒れず、回復する")
	# 必殺技の代わりの支払いは、ほかの端末でも同じ計算になるよう、放つときに引く
	var run := _run(51)
	var g := run.game
	var u := _battle({})
	var a := SpinAction.new()
	a.ultimate = {"role": "sword", "power": 10, "hits": 1, "blood": 7, "name": "x"}
	var hp := u.player_hp
	_turn(u, [a])
	_check(u.player_hp == hp - 7, "血族: 必殺技を放つときに HP を払う")
	run.choose_node(run.next_nodes()[0].id)
	run.begin_battle(g)
	g.battle.play = {"hp_for_mana": 1}
	g.gauge.mana = 1
	_check(g.can_use_ultimate() and g.use_ultimate() and g.gauge.mana == 0 and int(g.stock.pending.ultimate.blood) > 0, "血族: 魔力が足りなくても予約できる")
	_check(g.cancel_ultimate() and g.gauge.mana == 1, "血族: 取り消すと、払った魔力だけが戻る")


func _test_maw() -> void:
	var run := _run(61)
	var g := run.game
	run.choose_node(run.next_nodes()[0].id)
	run.begin_battle(g)
	var before := JSON.stringify(g.build.to_dict())
	var total := func() -> int: return g.build.length(0) + g.build.length(1) + g.build.length(2)
	var n: int = total.call()
	g.battle_mods.play = {"eat_cells": 6}
	g.battle.play = g.battle_mods.play.duplicate()
	var bonus: Array = [&"seven", &"bar", &"rainbow_seven"].filter(func(x: StringName) -> bool: return ReelValidator.formable(g.machine.config, x))
	g._hungry = true
	g._eat_cell()
	_check(total.call() == n - 1 and g.machine.config.strips[0].length() == g.build.length(0), "暴食: 1 コマ食べて、リールも短くなる")
	g._eat_cell()
	_check(total.call() == n - 1, "暴食: ハズレていないターンのあとは食べない")
	for i in 20:
		g._hungry = true
		g._eat_cell()
	_check(total.call() == n - 6 and bonus.all(func(x: StringName) -> bool: return ReelValidator.formable(g.machine.config, x)), "暴食: 1 戦で 6 コマまで。大当たりは揃うまま（%d → %d、%s）" % [n, total.call(), str(bonus)])
	g.battle.play["feed_spin"] = 3
	g.battle_mods.play = g.battle.play
	g.free_spins = 0
	for i in 30:
		var miss := SpinAction.new()
		g._play_spin([] as Array[Dictionary], miss, {"player_events": []})
	_check(g.free_spins == 1, "暴食: 1 ターンに何回ハズレても、増える回転は 1 つだけ（%d）" % g.free_spins)
	g.battle.strike(999999, &"test")
	run.finish_battle(g)
	_check(JSON.stringify(g.build.to_dict()) == before, "暴食: 戦闘が終わるとリールが元に戻る")
	run.start(62, g)
	_check(total.call() == n, "暴食: 次のランにも残らない")


func _test_orrery() -> void:
	var b := _battle({"echo_first": 100})
	var plain := _battle({})
	for x: Battle in [b, plain]:
		_turn(x, [_act([&"sword"]), _act([&"shield"]), _act([&"bolt"])])
	_check(b.enemy_hp < plain.enemy_hp, "天球: 3 種類で 1 回転目がもう一度")
	var g := _game(71)
	var found := {}
	for i in g.machine.config.strips[0].length():
		for j in g.machine.config.strips[1].length():
			var row := g._star_row(PackedInt32Array([i, j, 3]), 40)
			if not row.is_empty():
				found = row
	_check(not found.is_empty() and found.roles.size() == 3 and found.roles[0] != found.roles[1], "天球: 違う絵柄の並びを見つける")
	var s := _battle({})
	var a := _act([])
	a.stars = {"roles": [&"sword", &"shield", &"bolt"], "percent": 40}
	var p := _turn(s, [a])
	var ev: Array = (p.events as Array).filter(func(e: Dictionary) -> bool: return e.get("source", &"") == &"star")
	_check(ev.any(func(e: Dictionary) -> bool: return e.type == &"block") and ev.any(func(e: Dictionary) -> bool: return e.type == &"damage_enemy"), "天球: ハズレでも 3 つの効果が出る")

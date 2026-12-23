extends SceneTree
## レア改造・共鳴のレリック・キャラクターとの相性のテスト（描画なし、数秒）。docs/RESONANCE.md 9 章
## godot --headless --path . -s tests/test_rare_reel.gd

const LETTERS := {"S": &"sword", "B": &"bolt", "D": &"shield", "H": &"heart", "G": &"gem", "K": &"skull", "W": &"wild", "7": &"seven", "R": &"rainbow_seven", "A": &"bar", "-": &"blank"}

var _checks := 0
var _failed := 0
var rules: GameRules = load("res://data/game_rules.tres")
var res: ResonanceRules = load("res://data/resonance.tres")
var cfg: SlotConfig = load("res://data/slot_config.tres")


func _initialize() -> void:
	_test_ops()
	_test_save()
	_test_strength()
	_test_relics()
	_test_characters()
	_test_offers()
	_test_advisor()
	_test_sim()
	print("%d checks, %d failed" % [_checks, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, text: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		print("FAIL: ", text)


func _roles(t: String) -> Array[StringName]:
	var out: Array[StringName] = []
	for c in t:
		out.append(LETTERS[c])
	return out


func _strip(t: String) -> ReelStrip:
	var s := ReelStrip.new()
	s.symbols = _roles(t)
	return s


func _game(texts: Array = [], seed_value: int = 1) -> SlotGame:
	var m := SlotMachine.new(cfg)
	var g := SlotGame.new(m, rules, RngService.new(seed_value), load("res://data/rush_rules.tres"),
		load("res://data/bonus_lottery.tres").duplicate(), load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	g.lottery.rules.total_cap_ppm = 0
	if not texts.is_empty():
		var strips: Array[ReelStrip] = []
		for t: String in texts:
			strips.append(_strip(t))
		g.build.assign(ReelBuild.from_strips(strips, g.catalog))
		var c: SlotConfig = g.base_config.duplicate()
		c.strips = g.build.role_strips()
		m.config = c
		m.rebuild_reels()
		g.reel_build_changed.emit(g.build)
	g.battle.enemy_hp = 10000000
	g.battle.enemy_max_hp = 10000000
	return g


var _t := 0
func _spin(g: SlotGame, indices: Array, off_mk: int = 400) -> Dictionary:
	var out := [{}]
	var cb := func(r: Dictionary) -> void: out[0] = r
	g.turn_resolved.connect(cb)
	var provider := g.machine.slip_provider
	g.machine.slip_provider = func(_r: int, _p: int, _b: int) -> int: return 0
	_t += 5000000
	g.machine.lever_on(_t)
	for reel in 3:
		_t += 1000000
		var model := g.machine.reels[reel]
		var span: int = g.machine.config.strips[reel].length() * ReelModel.MK
		var d := posmod(int(indices[reel]) * ReelModel.MK - off_mk - model.pos_mk_at(_t), span)
		_t += d * 1000000 / model.cruise_speed() + 1
		g.machine.stop_reel(reel, _t)
	_t += 3000000
	g.machine.advance(_t)
	g.machine.slip_provider = provider
	g.turn_resolved.disconnect(cb)
	return out[0]


func _dealt(events: Array, source: StringName = &"") -> int:
	var n := 0
	for e: Dictionary in events:
		if e.type == &"damage_enemy" and (source == &"" or e.get("source", &"") == source):
			n += int(e.amount)
	return n


func _battle() -> Battle:
	var b := Battle.new(rules)
	b.enemy_hp = 1000000
	b.enemy_max_hp = 1000000
	b.player_hp = 30
	return b


const BASE := ["SSSH-BHGD-SB-GH-DB", "SBHG-DSBHG-DSH-GBD", "HG-DBSHG-DBSHG-DBS"]


func _editor(g: SlotGame) -> ReelBuildEditor:
	var ed := ReelBuildEditor.new(g.build_rules, g.rules, g.base_config)
	ed.begin(g.build, &"debug", false)
	ed.ops_left = -1
	ed.rare = true
	return ed


func _text(b: ReelBuild, reel: int) -> String:
	var out := ""
	for i in b.length(reel):
		out += LETTERS.find_key(b.cell_at(reel, i).symbol_id)
	return out


func _add_relic(g: SlotGame, id: StringName) -> void:
	g.battle_mods.add_relic(load("res://data/relics/battle/%s.tres" % id))


func _test_ops() -> void:
	var g := _game(BASE)
	# 整列: 枚数を変えず、選んだコマが中央の 3 連続にする
	var ed := _editor(g)
	_check(ed.align(1, 0).ok, "整列できる")
	_check(_text(ed.draft, 1).length() == 18 and _text(ed.draft, 1).count("S") == 3, "整列で総数は変わらない")
	var spots: Dictionary = ResonanceReport.spots(ed.draft.role_strips(), rules, res)[1]
	_check(spots.has(&"sword"), "整列で共鳴ができる %s" % _text(ed.draft, 1))
	_check(not ed.align(0, 1).ok, "もう 3 連続なら断る")
	_check(not ed.align(1, _text(ed.draft, 1).find("-")).ok, "ブランクは断る")
	# 移植: 強化と個体が一緒に移る。取り消すと元どおり
	ed = _editor(g)
	ed.upgrade(0, 0)
	var id := ed.draft.cell_at(0, 0).instance_id
	var before := [_text(ed.draft, 0), _text(ed.draft, 2)]
	_check(ed.transplant(0, 0, 2, 5).ok, "移植できる")
	_check(ed.draft.cell_at(2, 5).instance_id == id and ed.draft.cell_at(2, 5).upgrade_level == 1, "強化ごと移る")
	_check(ed.draft.length(0) == 17 and ed.draft.length(2) == 19, "コマ数")
	ed.undo_last()
	_check([_text(ed.draft, 0), _text(ed.draft, 2)] == before and ed.draft.cell_at(0, 0).upgrade_level == 1, "移植を取り消せる")
	_check(not ed.transplant(0, 0, 0, 3).ok, "同じリールへは移せない")
	# 共鳴刻印
	ed = _editor(g)
	_check(not ed.engrave(0, 5).ok, "並んでいない場所には刻めない")
	_check(ed.engrave(0, 1).ok and ed.draft.resonance_add(0, 1, g.build_rules) == 60, "刻印の強さ")
	_check(ed.draft.resonance_add(0, 0, g.build_rules) == 0 and not ed.engrave(0, 1).ok, "その 3 マスだけ・二重に刻めない")
	ed.add(0, 1, &"heart")
	_check(range(ed.draft.length(0)).all(func(i: int) -> bool: return ed.draft.resonance_add(0, i, g.build_rules) == 0), "間に入ると効かなくなる")
	# 複製は刻印の番号を写さない（4 連続にして刻印を増やせない）
	ed = _editor(g)
	ed.engrave(0, 1)
	ed.duplicate_cell(0, 2, 0, 3)
	_check(ed.draft.cell_at(0, 3).seal == 0 and ed.draft.cell_at(0, 2).seal > 0, "複製に刻印は写らない")
	# 黄金化
	ed = _editor(g)
	_check(ed.gild(0, 0).ok and not ed.gild(0, 0).ok and ed.draft.resonance_add(0, 1, g.build_rules) == 20, "黄金化は 1 回")
	# ボーナス絵柄: レア改造でだけ動かせ、1 本に 3 枚まで
	g = _game(["7SH-BHGD-SB-GHSDBD", BASE[1], BASE[2]])
	ed = _editor(g)
	_check(not ed.transplant(0, 0, 1, 0).ok and not ed.take(0, 0).ok, "最後の赤 7 は抜けない（大当たりが揃わなくなる）")
	ed.rare = false
	_check(not ed.duplicate_cell(0, 0, 0, 1).ok, "ふつうの改造ではボーナス絵柄を複製できない")
	ed.rare = true
	_check(ed.duplicate_cell(0, 0, 0, 1).ok and ed.duplicate_cell(0, 0, 0, 1).ok, "レア改造なら 3 枚まで")
	_check(not ed.duplicate_cell(0, 0, 0, 1).ok, "4 枚目は断る")
	_check(not ed.remove(0, 0).ok, "ボーナス絵柄は取り除けない")


func _test_save() -> void:
	var g := _game(BASE)
	g.build.cell_at(0, 0).golden = true
	g.build.cell_at(0, 1).seal = 7
	var d: Dictionary = bytes_to_var(var_to_bytes(g.build.cell_at(0, 0).to_dict()))
	_check(ReelCell.from_dict(d).golden and ReelCell.from_dict(g.build.cell_at(0, 1).to_dict()).seal == 7, "保存して戻る")
	d.erase("golden")
	d.erase("seal")
	var c := ReelCell.from_dict(d)
	_check(not c.golden and c.seal == 0, "以前のセーブ（項目なし）も読める")


func _test_strength() -> void:
	var g := _game(BASE)
	var ed := _editor(g)
	ed.engrave(0, 1)
	ed.gild(0, 1)
	g.build.assign(ed.draft)
	_add_relic(g, &"resonance_stone")
	g.aim_target = &"sword"
	var r := _spin(g, [1, 4, 2], 0)
	var v: Dictionary = r.resonance.verticals[0]
	_check(v.perfect and v.strength == 100 + 50 + 50 + 60 + 20, "強さは足し算 %d" % v.strength)
	var b := _battle()
	BattleResolver.resolve_now(b, r.action)
	_check(v.gold == 3 and b.resonance_gold == 3, "黄金のゴールド %d" % b.resonance_gold)
	for i in 30:
		BattleResolver.resolve_now(b, r.action.copy_for_preview())
	_check(b.resonance_gold == res.gold_battle_cap, "黄金のゴールドにも上限 %d" % b.resonance_gold)


func _vert(symbol: StringName, extra: Dictionary = {}) -> Dictionary:
	var d := {"reel": 0, "symbol": symbol, "perfect": false, "strength": 100, "formation": 100}
	d.merge(extra, true)
	return d


func _test_relics() -> void:
	# 追撃・双子
	var b := _battle()
	var ev := b.resonate(_vert(&"bolt", {"chase": 60}), 0, 100, true, true)
	_check(ev.filter(func(e: Dictionary) -> bool: return e.type == &"damage_enemy").size() == 2 and _dealt(ev) == 4 + 2, "連鎖する雷 %d" % _dealt(ev))
	b = _battle()
	_check(_dealt(b.resonate(_vert(&"sword", {"twin": 18}), 0, 100, true, true)) == 3 + 18, "双子の歯車")
	var g := _game(["SSSH-B", "BBBH-S", "HG-DGD"])
	_add_relic(g, &"twin_gears")
	var r := _spin(g, [1, 1, 2])
	_check(r.resonance.verticals.size() == 2 and r.resonance.verticals.filter(func(x: Dictionary) -> bool: return x.has("twin")).size() == 1, "双子の歯車は 1 回転に 1 回")
	# 不死鳥の羽: あふれた分だけブロックに
	b = _battle()
	b.player_hp = b.player_max_hp - 1
	b.resonate(_vert(&"heart", {"overflow": 100}), 0, 100, true, true)
	var want := (b.player_max_hp * 8 + 99) / 100
	_check(b.player_hp == b.player_max_hp and b.player_block == want - 1, "不死鳥の羽 %d" % b.player_block)
	# 狂戦士の刻印: 上限 50%。次の戦闘へは持ち越さない
	b = _battle()
	b.player_max_hp = 1000
	b.player_hp = 1000
	for i in 9:
		b.resonate(_vert(&"skull", {"rage": 10}), 0, 100, true, true)
	_check(b.resonance_rage == res.rage_battle_cap and b.damage_percent() >= 150, "狂戦士の刻印の上限 %d" % b.resonance_rage)
	_check(BattleSync.snapshot(b).players[0].has("resonance_rage"), "オンラインで合わせ直す対象")
	# 十字の聖印と運命の歯車
	g = _game(["HSSSDB", "DSSSHB", "BSSSGD"])
	_add_relic(g, &"fate_gear")
	_add_relic(g, &"cross_sigil")
	g = _game(["HSD-GB", "SSSHDB", "BSG-DH"])
	_add_relic(g, &"fate_gear")
	_add_relic(g, &"cross_sigil")
	r = _spin(g, [1, 1, 1])
	_check(r.resonance.formations.any(func(f: Dictionary) -> bool: return f.id == &"cross"), "CROSS が成立 %s" % [r.resonance.formations])
	_check(g.free_spins == 1 and g.gauge.mana == 2, "追加の回転と魔力 %d / %d" % [g.free_spins, g.gauge.mana])
	_spin(g, [1, 1, 1])
	_check(g.free_spins == 0, "追加の回転は 1 戦闘に 1 回（無限に回らない）")
	g.start_battle()
	_check(not g._formation_spin_used, "次の戦闘で戻る")
	# 受け渡し
	var a: SpinAction = r.action
	var c := ActionCodec.decode(bytes_to_var(var_to_bytes(ActionCodec.encode(a))))
	_check(str(a.resonances) == str(c.resonances), "共鳴の追加効果も送られる")


func _test_characters() -> void:
	var g := _game(["HSD-GB", "SSSHDB", "BSG-DH"])
	g.set_character(load("res://data/characters/kits/explorer.tres"))
	g.aim_target = &"sword"
	var r := _spin(g, [1, 1, 1], 0)
	_check(r.resonance.verticals[0].get("chase", 0) == 50, "剣士: 剣の共鳴の追撃")
	_check(g.hero.chain_stage >= 2, "剣士: 複合役で連撃がもう 1 段 %d" % g.hero.chain_stage)
	g = _game(["HBD-GS", "BBBHDS", "SBG-DH"])
	g.set_character(load("res://data/characters/kits/mage.tres"))
	r = _spin(g, [1, 1, 1])
	var cap: int = g.hero.kit.ability.mana_turn_cap
	_check(g.hero.ultimate_boost == 15 and not r.resonance.verticals[0].has("chase"), "魔法使い: 複合役でメテオ +15%%")
	for i in 5:
		g.free_spins = 3
		_spin(g, [1, 1, 1])
	_check(g.hero.resonance <= cap and g.hero.ultimate_boost == 45, "上限 魔力 %d メテオ %d" % [g.hero.resonance, g.hero.ultimate_boost])
	var base: int = g.hero.kit.ultimate.pack(g.hero.chain_stage).power
	_check(int(g._ultimate_action().ultimate.power) == base * 145 / 100, "メテオの威力に乗る")
	g.start_battle()
	_check(g.hero.ultimate_boost == 0, "戦闘をまたがない")
	g = _game(["GGGH-B", "BH-SDS", "HB-DSD"])
	g.set_character(load("res://data/characters/kits/mage.tres"))
	r = _spin(g, [1, 2, 2])
	_check(r.resonance.verticals[0].get("gem", 0) == 1, "魔法使い: 宝石の共鳴")


func _run_with(seed_value: int, texts: Array = []) -> RunState:
	var g := _game(texts, seed_value)
	var run := RunState.new()
	run.start(seed_value, g)
	return run


func _test_offers() -> void:
	var seen := {}
	for s in 40:
		var run := _run_with(s)
		run.current_id = s
		var rng_before := run.rng.state
		run._rewards = []
		run._offer_rare(100)
		_check(run.rng.state == rng_before, "ほかの抽選をずらさない")
		_check(run._rewards.size() == 1 and run._rewards[0].choices.size() == run.rules.rare_reel_choices, "レア改造の候補")
		for c: Dictionary in run._rewards[0].choices:
			seen[c.kind] = true
			_check(run._rare_possible(c.op, c.arg), "施せる場所がある %s" % c.kind)
	_check(seen.size() >= 5, "いろいろな種類が出る %s" % [seen.keys()])
	# 受け取って施し、確定する
	var run := _run_with(3)
	for k: StringName in run.rules.rare_reel_weights:
		if not run._rare_possible(k, &"sword"):
			continue
		var o := run._rare_offer(k, &"sword" if k == &"convert" else &"")
		var ok := false
		for r in 3:
			for i in run.game.build.length(r):
				run._pending_edit = o.duplicate()
				var t := {"reel": r, "index": i, "at": i, "from_reel": (r + 1) % 3, "from_index": i}
				if run.apply_reel_edit(run.game, t).ok:
					ok = true
					break
			if ok:
				break
		_check(ok and run.pending_reel_edit().is_empty(), "ランで施せる %s" % k)


func _test_advisor() -> void:
	var svc := HitRateService.new()
	for k: StringName in [&"align", &"duplicate", &"engrave", &"gild", &"transplant", &"convert"]:
		var g := _game(BASE)
		g.outside_battle = true
		var s := ReelEditSession.open(g, {"op": k, "arg": &"sword" if k == &"convert" else &"", "rare": true, "source": &"debug"})
		var a := PlacementAdvisor.new(s, svc)
		if k == &"transplant":
			a.op = &"take"
			a.scan()
			_check(a.candidates.any(func(c: Dictionary) -> bool: return c.ok), "移植の 1 段目")
			# 抜けると出した場所には、必ず移す先がある（2 段目で行き止まりにならない）
			for c in a.candidates:
				if c.ok:
					var goes := [0, 1, 2].any(func(r: int) -> bool: return r != c.reel and s.preview({"from_reel": c.reel, "from_index": c.slot, "reel": r, "at": 0}, &"transplant").ok)
					_check(goes, "移す先がある %d-%d" % [c.reel, c.slot])
			var lost := a.find(0, 1)
			_check(lost.ok and lost.resonance.diff.lost.has(&"sword"), "抜くと共鳴が消えることを知らせる")
			a.op = &"transplant"
			a.origin = {"from_reel": 0, "from_index": 1}
			a.arg = &"sword"
		a.scan()
		a.simulate(true)
		var best := a.suggest()
		_check(not best.is_empty() and not (best[0].reasons as Array).is_empty(), "おすすめと理由 %s" % k)
		if k == &"align":
			_check(best.any(func(c: Dictionary) -> bool: return not c.resonance.diff.gained.is_empty()), "整列は共鳴ができる場所をすすめる")
		if k == &"transplant":
			_check(a.candidates.all(func(c: Dictionary) -> bool: return c.ok == (c.reel != 0)), "移す先は別のリールだけ")
			_check(best[0].reasons.any(func(x: Dictionary) -> bool: return x.text.contains("抜いた左リールでは、剣の共鳴が失われます")), "移す元の変化も書く")
		_check(s.place(best[0].target, a.op, a.arg).ok and s.undo() and s.redo(), "置く・戻す・やり直す %s" % k)
		if not best.is_empty():
			print("  %s: %s → %s" % [k, a.place_text(best[0]), best[0].reasons[0].text])
		s.close()
	svc.finish()


## レリック・刻印・黄金・追撃込みの試算が、実際のゲームの平均と合うか。
func _test_sim() -> void:
	var g := _game(["SSSH-BBB", "SSSB-DHG", "BBBS-HDG"])
	var ed := _editor(g)
	ed.engrave(0, 1)
	ed.gild(1, 1)
	g.build.assign(ed.draft)
	for id in [&"resonance_stone", &"twin_gears", &"chain_lightning"]:
		_add_relic(g, id)
	var want := HitRateSim.run(HitRateSim.make_input(g.build, PlacementAdvisor.make_context(g)), HitRateSim.profile())
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var sum := [0]
	g.turn_resolved.connect(func(r: Dictionary) -> void: sum[0] += _dealt(r.player_events))
	var t := 0
	var spins := 6000
	for i in spins:
		g.battle.player_max_hp = 1000   # 途中で倒れて回転が止まらないように
		g.battle.player_hp = 900
		g.battle.gem_stacks = 0
		g.battle.units[0].break_value = 0
		g.battle.units[0].broken = 0
		g._full_boards = 0
		t += 5000000
		g.machine.lever_on(t)
		for reel in 3:
			t += 900000 + rng.randi_range(0, 2000000)
			g.machine.stop_reel(reel, t)
		t += 2000000
		g.machine.advance(t)
	_check(absf(float(sum[0]) / spins / want.damage - 1.0) < 0.07, "ダメージの試算 %.2f / 実測 %.2f" % [want.damage, float(sum[0]) / spins])

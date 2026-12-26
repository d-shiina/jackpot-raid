extends SceneTree
## リール構築（個体データ・改造・制限・特殊絵柄・セーブ）の自動テスト（描画なし）。
## 使い方: godot --headless --path . -s tests/test_reelbuild.gd

var _fail := 0
var _count := 0


func _initialize() -> void:
	_test_catalog_and_build()
	_test_editor_ops()
	_test_spread()
	_test_limits()
	_test_commit_validation()
	_test_same_symbol_cap()
	_test_lengths()
	_test_effects_battle()
	_test_duplicate_trigger_rule()
	_test_save_load()
	_test_stats()
	print("%d checks, %d failed" % [_count, _fail])
	quit(1 if _fail > 0 else 0)


func _check(cond: bool, what: String) -> void:
	_count += 1
	if not cond:
		_fail += 1
		printerr("FAIL: ", what)


func _config() -> SlotConfig:
	return load("res://data/slot_config.tres")


func _rules() -> GameRules:
	return load("res://data/game_rules.tres")


func _brules(kick: bool = false) -> ReelBuildRules:
	var r: ReelBuildRules = load("res://data/reel_build_rules.tres").duplicate()
	r.check_kick_on_commit = kick
	return r


func _game(seed_value: int = 1) -> SlotGame:
	var m := SlotMachine.new(_config())
	var g := SlotGame.new(m, _rules(), RngService.new(seed_value), load("res://data/rush_rules.tres"), load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	return g


func _editor(b: ReelBuild, kick: bool = false, source: StringName = &"debug") -> ReelBuildEditor:
	var ed := ReelBuildEditor.new(_brules(kick), _rules(), _config())
	ed.begin(b, source, false)
	return ed


func _test_catalog_and_build() -> void:
	var cat := ReelCatalog.load_default()
	var specials := ["vampire_sword", "twin_blade", "cursed_sword", "reflect_shield", "charged_bolt", "undying_heart", "greed_gem"]
	var ok := true
	for s: String in specials:
		ok = ok and cat.has_symbol(StringName(s))
	_check(ok and cat.enchants.size() == 4, "特殊絵柄 7 種・エンチャント 4 種を外部データから読める")
	_check(cat.role_of(&"vampire_sword") == &"sword" and cat.role_of(&"charged_bolt") == &"bolt" and cat.role_of(&"sword") == &"sword", "特殊絵柄は元の絵柄として判定する")
	var b := ReelBuild.from_strips(_config().strips, cat)
	var ids := {}
	for r in 3:
		for i in b.length(r):
			ids[b.cell_at(r, i).instance_id] = true
	_check(b.reel_count() == 3 and b.length(0) == 21 and ids.size() == 63, "3 本 × 21 コマ、コマごとに別の個体番号")
	var same := true
	var rs := b.role_strips()
	for r in 3:
		same = same and rs[r].symbols == _config().strips[r].symbols
	_check(same, "初期構成の判定用配列は元の配列と同じ")
	_check(b.cell_at(0, -1) == b.cell_at(0, 20), "コマの引き方は停止位置と同じ（剰余）")


func _test_editor_ops() -> void:
	var g := _game()
	_check(g.begin_reel_edit(&"shop") == null, "戦闘中は改造を始められない")
	g.battle.outcome = Battle.Outcome.WIN
	var ed := g.begin_reel_edit(&"debug")
	_check(ed != null, "戦闘の決着後は改造できる")
	var b := g.build
	var before := b.to_dict()
	_check(ed.add(0, 2, &"charged_bolt").ok and ed.draft.length(0) == 22 and b.length(0) == 21, "追加（下書きだけ変わる）")
	_check(ed.remove(1, 2).ok and ed.draft.length(1) == 20, "削除")
	var c1: ReelCell = ed.draft.reels[2][3]
	var old_id := c1.instance_id
	_check(ed.convert_cell(2, 3, &"twin_blade").ok and c1.symbol_id == &"twin_blade" and c1.instance_id == old_id, "変換（個体は同じ）")
	_check(ed.upgrade(2, 3).ok and ed.upgrade(2, 3).ok and c1.upgrade_level == 2, "強化")
	_check(ed.enchant(2, 3, &"flame").ok and c1.enchantment_id == &"flame" and c1.element == &"fire", "エンチャント（属性も付く）")
	_check(ed.duplicate_cell(2, 3, 1, 0).ok, "複製")
	var dup: ReelCell = ed.draft.reels[1][0]
	_check(dup.symbol_id == &"twin_blade" and dup.upgrade_level == 2 and dup.enchantment_id == &"flame" and dup.instance_id != old_id, "複製は強化値・エンチャントを写し、別の個体になる")
	var a: ReelCell = ed.draft.reels[0][4]
	var z: ReelCell = ed.draft.reels[2][9]
	_check(ed.swap(0, 4, 2, 9).ok and ed.draft.reels[0][4] == z and ed.draft.reels[2][9] == a, "入れ替え（別リールとも）")
	ed.cancel()
	_check(b.to_dict() == before, "キャンセルすると何も変わらない")
	var ed2 := g.begin_reel_edit(&"debug")
	ed2.add(0, 0, &"charged_bolt")
	ed2.undo_last()
	_check(ed2.draft.length(0) == 21, "直前の操作を取り消せる")
	ed2.add(0, 0, &"charged_bolt")
	var changed := []
	g.reel_build_changed.connect(func(nb: ReelBuild) -> void: changed.append(nb))
	var r := g.commit_reel_edit(ed2)
	_check(r.ok and b.length(0) == 22 and g.machine.config.strips[0].length() == 22 and g.machine.reels[0].strip_len == 22 and changed.size() == 1, "確定で配列・リールのモデルを作り直し、表示へ知らせる")
	g.start_run()
	_check(g.build.length(0) == 21 and g.machine.config.strips[0].length() == 21, "ラン開始で初期配列に戻る")


## 追加と強化は 3 本まとめて（D-113）。操作としては 1 回ぶんで、1 回で元に戻る。
func _test_spread() -> void:
	var b := ReelBuild.from_strips(_config().strips, ReelCatalog.load_default())
	var ed := _editor(b)
	ed.spread = true
	var n := range(3).map(func(r: int) -> int: return int(b.role_counts(r).get(&"skull", 0)))
	_check(ed.add(0, 5, &"skull").ok and range(3).all(func(r: int) -> bool: return ed.draft.length(r) == 22 and int(ed.draft.role_counts(r).skull) == n[r] + 1), "1 回の追加で 3 本に 1 コマずつ")
	_check(ed.history.size() == 1, "操作は 1 回ぶん")
	ed.undo_last()
	_check(ed.draft.to_dict().reels == b.to_dict().reels, "1 回で元に戻る")
	# 同じ絵柄の隣へ置くと、ほかの 2 本も隣へ入る
	var at: int = ed.draft.role_strips()[0].symbols.find(&"skull")
	ed.add(0, at, &"skull")
	_check(range(3).all(func(r: int) -> bool:
		var s: Array[StringName] = ed.draft.role_strips()[r].symbols
		return range(s.size()).any(func(i: int) -> bool: return s[i] == &"skull" and s[(i + 1) % s.size()] == &"skull")), "隣へ置くと、ほかのリールでも隣どうしになる")
	# 上限のリールは飛ばす
	for r in 3:
		while ed.has_room(r, &"heart") and r > 0:
			ed.spread = false
			ed.add(r, 0, &"heart")
	ed.spread = true
	var full := ed.draft.length(1)
	_check(ed.add(0, 0, &"heart").ok and ed.draft.length(1) == full, "もう入らないリールには足さない")
	var i0: int = ed.draft.role_strips()[0].symbols.find(&"bolt")
	_check(ed.upgrade(0, i0).ok, "強化")
	_check(range(3).all(func(r: int) -> bool: return (ed.draft.reels[r] as Array).filter(func(c: ReelCell) -> bool: return c.symbol_id == &"bolt" and c.upgrade_level == 1).size() == 1), "1 回の強化で 3 本の同じ絵柄に 1 段ずつ")
	var g := _game()
	g.battle.outcome = Battle.Outcome.WIN
	_check(g.begin_reel_edit(&"shop").spread and not g.begin_reel_edit(&"debug").spread, "店や報酬ではまとめて、デバッグの編集では 1 コマずつ")


func _test_limits() -> void:
	var cat := ReelCatalog.load_default()
	var b := ReelBuild.from_strips(_config().strips, cat)
	var ed := _editor(b)
	for i in 9:
		ed.add(0, 0, &"blank")
	_check(ed.draft.length(0) == 30 and not ed.add(0, 0, &"blank").ok, "最大 30 コマ")
	ed.cancel()
	ed = _editor(b)
	var removed := 0
	for i in 21:
		var idx := 0
		while ed.draft.length(1) > 0 and (_rules().is_bonus(ed.draft.reels[1][idx].symbol_id)):
			idx += 1
		if ed.remove(1, idx).ok:
			removed += 1
	_check(ed.draft.length(1) == 12 and removed == 9, "最低 12 コマ")
	ed.cancel()
	ed = _editor(b)
	var swords := int(ed.draft.role_counts(0)[&"sword"])
	var adds := 0
	while ed.add(0, 0, &"vampire_sword").ok:
		adds += 1
	_check(swords + adds == 4, "同じ役（特殊絵柄を含む）は 1 本に 4 個まで（%d + %d）" % [swords, adds])
	ed.cancel()
	ed = _editor(b)
	var w := 0
	var had := int(ed.draft.role_counts(1).get(&"wild", 0))
	while ed.add(1, 0, &"wild").ok:
		w += 1
	_check(had + w == 3 and not ed.has_room(0, &"wild"), "ワイルドは中央に 3 個まで、左右は 1 個まで（中央 %d + %d）" % [had, w])
	_check(int(ed.draft.role_counts(0).get(&"wild", 0)) == 1 and int(ed.draft.role_counts(2).get(&"wild", 0)) == 1, "左右の枚数は変わらない")
	ed.cancel()
	ed = _editor(b)
	ed.spread = true
	var len0 := [ed.draft.length(0), ed.draft.length(2)]
	_check(ed.add(1, 0, &"wild").ok and [ed.draft.length(0), ed.draft.length(2)] == len0, "ワイルドは選んだリールにだけ入る")
	_check(ed.add(1, 0, &"heart").ok and [ed.draft.length(0), ed.draft.length(2)] == [len0[0] + 1, len0[1] + 1], "ほかの絵柄は 3 本へまとめて入る")
	ed.cancel()
	ed = _editor(b)
	var seven_i := 0
	_check(not ed.remove(0, seven_i).ok and not ed.convert_cell(0, seven_i, &"sword").ok and not ed.add(0, 0, &"bar").ok
		and not ed.swap(0, seven_i, 0, 1).ok and not ed.upgrade(0, seven_i).ok, "ボーナス絵柄は通常の改造の対象外")
	(ed.draft.reels[0][1] as ReelCell).is_locked = true
	_check(not ed.convert_cell(0, 1, &"heart").ok and not ed.remove(0, 1).ok, "固定されたコマは改造できない")
	_check(not ed.add(0, 0, &"no_such").ok and not ed.enchant(0, 2, &"no_such").ok, "未定義の絵柄・エンチャントは拒否")
	for i in 3:
		ed.upgrade(0, 2)
	_check(not ed.upgrade(0, 2).ok, "強化は +3 まで")
	ed.cancel()
	var ed3 := _editor(b, false, &"battle_reward")
	_check(ed3.add(0, 0, &"heart").ok and not ed3.add(0, 0, &"heart").ok, "通常の戦闘報酬は 1 コマだけ改造できる")


func _test_commit_validation() -> void:
	var cat := ReelCatalog.load_default()
	var b := ReelBuild.from_strips(_config().strips, cat)
	var rules := _brules(true)
	rules.bonus_editable = true
	var ed := ReelBuildEditor.new(rules, _rules(), _config())
	ed.begin(b, &"debug", false)
	var i := 0
	while i < ed.draft.length(2):
		if ed.draft.reels[2][i].symbol_id == &"rainbow_seven":
			ed.convert_cell(2, i, &"blank")
		i += 1
	var r := ed.commit()
	_check(not r.ok and b.cell_at(2, 11).symbol_id == &"rainbow_seven", "ボーナスを揃えられない構成は確定できない（%s）" % r.get("error", ""))
	ed.cancel()
	ed.begin(b, &"debug", false)
	var t0 := Time.get_ticks_msec()
	ed.convert_cell(1, 2, &"heart")
	r = ed.commit()
	_check(r.ok, "正しい構成は確定できる（蹴飛ばしの総当たり込み %d ms）" % (Time.get_ticks_msec() - t0))


## 15〜30 コマのすべてで、停止・滑り・内部成立との整合が保たれる。
func _test_lengths() -> void:
	var all_ok := true
	var detail := PackedStringArray()
	for n in range(15, 31):
		var g := _game(100 + n)
		g.battle.outcome = Battle.Outcome.WIN
		var ed := g.begin_reel_edit(&"debug")
		ed.rules = _brules(false)
		for r in 3:
			var guard := 0
			while ed.draft.length(r) < n and guard < 40:
				var sym: StringName = [&"heart", &"shield", &"gem", &"blank", &"skull"][guard % 5]
				ed.add(r, (guard * 7) % (ed.draft.length(r) + 1), sym)
				guard += 1
			guard = 0
			while ed.draft.length(r) > n and guard < 40:
				var idx := (guard * 5 + 1) % ed.draft.length(r)
				if not _rules().is_bonus(ed.draft.reels[r][idx].symbol_id):
					ed.remove(r, idx)
				guard += 1
		var res := g.commit_reel_edit(ed)
		if not res.ok or g.build.length(0) != n:
			all_ok = false
			detail.append("%d: %s" % [n, res.get("error", "")])
			continue
		g.start_battle()
		g.battle.player_hp = 1000000
		g.battle.enemy_hp = 1000000
		var t := 0
		var bad := 0
		for i in 60:
			var out: Array = [{}]
			var cb := func(res2: Dictionary) -> void: out[0] = res2
			g.turn_resolved.connect(cb)
			g.machine.lever_on(t)
			var flag_before := g.bonus_flag
			var infos := []
			var cb2 := func(_reel: int, info: Dictionary) -> void: infos.append(info)
			g.machine.reel_stop_accepted.connect(cb2)
			t += 800000 + (i * 37123) % 400000
			for reel in [2, 0, 1] if i % 2 == 0 else [0, 1, 2]:
				g.machine.stop_reel(reel, t)
				t += 150000 + (i * 7919 + reel * 1237) % 90000
			t += 500000
			g.machine.advance(t)
			g.turn_resolved.disconnect(cb)
			g.machine.reel_stop_accepted.disconnect(cb2)
			for info: Dictionary in infos:
				if info.slip < 0 or info.slip > 4 or info.target_index < 0 or info.target_index >= n:
					bad += 1
			var res2: Dictionary = out[0]
			if not res2.voided.is_empty() or (res2.bonus != &"" and res2.bonus != flag_before):
				bad += 1
		if bad > 0:
			all_ok = false
			detail.append("%d: 不整合 %d" % [n, bad])
	_check(all_ok, "15〜30 コマのすべてで停止・滑り（最大 4）・内部成立が整合 %s" % ", ".join(detail))
	# 15 コマは全押し位置・全押し順で蹴飛ばしを総当たり
	var cat := ReelCatalog.load_default()
	var b := ReelBuild.from_strips(_config().strips, cat)
	var ed2 := _editor(b)
	for r in 3:
		var idx := 1
		while ed2.draft.length(r) > 15:
			if not _rules().is_bonus(ed2.draft.reels[r][idx % ed2.draft.length(r)].symbol_id):
				ed2.remove(r, idx % ed2.draft.length(r))
			else:
				idx += 1
	var cfg := ed2.config_of(ed2.draft)
	var leaks := ReelValidator.count_leaks(cfg, _rules(), &"")
	_check(leaks == 0, "15 コマの構成でも未成立のボーナスは全押し位置・全押し順で揃わない（%d）" % leaks)


func _test_effects_battle() -> void:
	var r := _rules()
	var ones := PackedInt32Array([1, 1, 1, 1, 1])
	var b := Battle.new(r)
	var ev := b.resolve_player([{"line": 1, "symbol": &"sword"}], 100, 1, ones, 0, 100, [{"power_percent": 100, "hits": 2}])
	_check(ev.size() == 2 and ev[0].amount == 6 and ev[1].amount == 6, "双刃の剣: 2 回攻撃")
	var b2 := Battle.new(r)
	ev = b2.resolve_player([{"line": 1, "symbol": &"sword"}], 100, 1, ones, 0, 100, [SymbolEffects.line_mods([{&"power_percent": 300}, {}, {}])])
	ev.append_array(b2.apply_triggers([{"cell": 1, "effect": {&"self_damage": 2}, "symbol": &"sword", "line_damage": 18}]))
	_check(ev[0].amount == 18 and b2.player_hp == r.player_max_hp - 2, "呪われた剣: 威力 3 倍、HP 2 消費")
	var b3 := Battle.new(r)
	b3.player_hp = 30
	b3.apply_triggers([{"cell": 1, "effect": {&"lifesteal_percent": 10}, "symbol": &"sword", "line_damage": 50}])
	_check(b3.player_hp == 35, "吸血の剣: 与ダメージの 10% 回復")
	var b4 := Battle.new(r)
	b4.resolve_player([{"line": 1, "symbol": &"shield"}], 100, 1, ones, 0)
	b4.apply_triggers([{"cell": 1, "effect": {&"reflect_percent": 100}, "symbol": &"shield", "line_damage": 0}])
	var hp := b4.enemy_hp
	var e4 := b4.resolve_enemy()
	_check(e4.size() == 3 and e4[1].type == &"reflect" and hp - b4.enemy_hp == 6 and b4.reflect_percent == 0, "反射の盾: 防いだ 6 を反撃、ターンの終わりに消える")
	var b5 := Battle.new(r)
	b5.apply_triggers([{"cell": 1, "effect": {&"charge_next_percent": 50}, "symbol": &"bolt", "line_damage": 0}])
	ev = b5.resolve_player([{"line": 1, "symbol": &"bolt"}], 100, 1, ones, 3)
	var ev2 := b5.resolve_player([{"line": 1, "symbol": &"bolt"}], 100, 1, ones, 3)
	_check(ev[0].amount == 13 and ev2[0].amount == 9, "蓄電の雷: 次の雷撃 +50%（9 → 13）、使ったら消える")
	var g := _game()
	g.battle.apply_triggers([])
	var evs := g.battle.apply_triggers([{"cell": 1, "effect": {&"max_hp_gain": 1}, "symbol": &"heart", "line_damage": 0}])
	_check(g.battle.player_max_hp == 61 and evs[0].type == &"max_hp_gain", "不死の心臓: 最大 HP +1")
	var eff := SymbolEffects.cell_effect(_cell(&"twin_blade", 2, &"flame"), ReelCatalog.load_default(), 25)
	_check(int(eff[&"power_percent"]) == 170 and int(eff[&"hits"]) == 2, "強化 +2（+50%）とエンチャント（+20%）が重なる")


func _cell(sym: StringName, up: int = 0, ench: StringName = &"") -> ReelCell:
	var c := ReelCell.make(999, sym)
	c.upgrade_level = up
	c.enchantment_id = ench
	return c


## 同じコマが複数ラインに乗ったとき: 威力はラインごと、発動はコマごと 1 回。
func _test_duplicate_trigger_rule() -> void:
	var cfg: SlotConfig = _config().duplicate()
	var strips: Array[ReelStrip] = []
	for r in 3:
		var s := ReelStrip.new()
		var arr: Array[StringName] = []
		for i in 21:
			arr.append(&"sword")
		s.symbols = arr
		strips.append(s)
	cfg.strips = strips
	var m := SlotMachine.new(cfg)
	var g := SlotGame.new(m, _rules(), RngService.new(3), load("res://data/rush_rules.tres"), load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	for i in 21:
		(g.build.reels[1][i] as ReelCell).symbol_id = &"vampire_sword"
	g.battle.player_hp = 10
	g.battle.enemy_hp = 1000000
	var out: Array = [{}]
	g.turn_resolved.connect(func(res: Dictionary) -> void: out[0] = res)
	m.lever_on(0)
	for reel in 3:
		m.stop_reel(reel, 900000 + reel * 150000)
	m.advance(3000000)
	var res: Dictionary = out[0]
	var heals := 0
	var dealt := 0
	for e: Dictionary in res.player_events:
		if e.type == &"heal" and e.get("source", &"") == &"lifesteal":
			heals += 1
		if e.type == &"damage_enemy":
			dealt += e.amount
	_check(res.wins.size() == 5, "全ライン剣（吸血の剣を含む）で 5 ライン成立")
	_check(heals == 3, "吸血は見えている吸血の剣 3 コマぶん、各 1 回（ライン数 5 回ではない。%d 回）" % heals)


func _test_save_load() -> void:
	var g := _game()
	g.battle.outcome = Battle.Outcome.WIN
	var ed := g.begin_reel_edit(&"debug")
	ed.add(0, 3, &"charged_bolt")
	ed.upgrade(0, 3)
	ed.enchant(0, 3, &"blood")
	(ed.draft.reels[1][4] as ReelCell).is_locked = true
	g.commit_reel_edit(ed)
	var text := JSON.stringify(g.build.to_dict())
	var parsed: Dictionary = JSON.parse_string(text)
	var loaded := ReelBuild.from_dict(parsed, g.catalog)
	_check(JSON.stringify(loaded.to_dict()) == text, "セーブ（JSON）とロードで構成が一致")
	var c := loaded.cell_at(0, 3)
	_check(c.symbol_id == &"charged_bolt" and c.upgrade_level == 1 and c.enchantment_id == &"blood" and loaded.cell_at(1, 4).is_locked and loaded.next_id == g.build.next_id, "強化値・エンチャント・固定・通し番号も戻る")


func _test_stats() -> void:
	var cat := ReelCatalog.load_default()
	var b := ReelBuild.from_strips(_config().strips, cat)
	var comp := ReelStats.composition(b)
	_check(comp[0][&"sword"].count == 4 and comp[0][&"sword"].percent_x10 == 190, "構成比（剣 4/21 = 19.0%）")
	var rates := ReelStats.line_hit_rates(_config(), _rules())
	_check(rates.spins == 9261 and rates.any > 0 and not rates.lines.has(&"seven"), "実際の成立確率（無作為押し、内部成立なしでボーナスは 0）")


func _test_same_symbol_cap() -> void:
	var r := _brules()
	_check(r.max_same_symbol == 4, "同じ絵柄は 1 リール 4 枚まで（人間の決定、U-805）")
	var g := _game()
	g.build_rules = r
	g.battle.outcome = Battle.Outcome.WIN   # 戦闘中は改造を始められない
	# 上限を下げる前のセーブ: 左リールに剣が 6 枚
	for i in 2:
		(g.build.reels[0] as Array).insert(0, g.build.new_cell(&"sword"))
	var ed := g.begin_reel_edit(&"debug")
	_check(not ed.add(0, 0, &"sword").ok, "超えているリールには、もう足せない")
	_check(ed.upgrade(0, 0).ok, "超えているリールでも強化できる")
	_check(ed.remove(0, 0).ok and ed.problems().is_empty(), "超えているリールでも減らせて、確定できる")
	_check(ReelBuildEditor.can_add(g.build, r, g.rules, &"sword"), "中央リールに空きがある")
	(g.build.reels[1] as Array).insert(0, g.build.new_cell(&"vampire_sword"))
	_check(not ReelBuildEditor.can_add(g.build, r, g.rules, &"sword") and not ReelBuildEditor.can_add(g.build, r, g.rules, &"twin_blade"), "3 本とも上限なら、特殊な剣も置けない")

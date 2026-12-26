extends SceneTree
## 縦役（共鳴）と複合役のテスト（描画なし、数十秒）。docs/RESONANCE.md
## godot --headless --path . -s tests/test_resonance.gd

const LETTERS := {"S": &"sword", "B": &"bolt", "D": &"shield", "H": &"heart", "G": &"gem", "K": &"skull", "W": &"wild", "7": &"seven", "R": &"rainbow_seven", "A": &"bar", "-": &"blank"}

var _checks := 0
var _failed := 0
var rules: GameRules = load("res://data/game_rules.tres")
var res: ResonanceRules = load("res://data/resonance.tres")
var cfg: SlotConfig = load("res://data/slot_config.tres")


func _initialize() -> void:
	_test_vertical()
	_test_formations()
	_test_amounts()
	_test_game()
	_test_caps()
	_test_rush()
	_test_codec()
	_test_slip_unchanged()
	_test_report()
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


## 各リールを index で、中心から off_mk ずらして止める（滑りなしで狙いどおりに止まる位置だけを使う）。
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


func _test_vertical() -> void:
	for x in [["SSS", &"sword"], ["SWS", &"sword"], ["WWS", &"wild"], ["WWW", &"wild"], ["SSB", &""], ["S-S", &""], ["777", &"seven"], ["7W7", &""], ["---", &""], ["AAA", &"bar"], ["W--", &""]]:
		_check(ResonanceJudge.match_vertical(_roles(x[0]), rules, res) == x[1], "縦役 %s → %s" % x)
	# 末尾と先頭をまたぐ
	var spots := ResonanceJudge.spots(_strip("SSBHD-S"), rules, res)
	_check(spots.size() == 1 and spots[0].index == 0 and spots[0].symbol == &"sword", "末尾と先頭をまたぐ縦役 %s" % [spots])
	_check(ResonanceJudge.spots(_strip("SSSSBH"), rules, res).size() == 2, "4 連続なら停止位置が 2 か所")
	# 初期リールには縦役がない（同じ絵柄を隣に置いていない）
	for s in cfg.strips:
		for v in ResonanceJudge.spots(s, rules, res):
			print("  初期リールの縦役: ", v)


func _eval(rows: Array) -> Dictionary:
	# rows: 上・中・下の 3 文字。リール 3 本ぶんの短い帯に直して、中段 = 1 番で止める
	var c: SlotConfig = cfg.duplicate()
	var strips: Array[ReelStrip] = []
	for r in 3:
		strips.append(_strip(rows[2][r] + rows[1][r] + rows[0][r]))
	c.strips = strips
	var idx := PackedInt32Array([1, 1, 1])
	return ResonanceJudge.evaluate(c, rules, res, idx, LineJudge.evaluate(c, rules, idx))


func _test_formations() -> void:
	var cases := [
		[["SBH", "SSS", "BHD"], {}],                     # 横 1 本だけ
		[["SSS", "SSS", "BHD"], {&"sword": &"double"}],
		[["SSS", "BSH", "BSD"], {&"sword": &"t"}],
		[["BSH", "BSD", "SSS"], {&"sword": &"t"}],
		[["BSH", "SSS", "HSD"], {&"sword": &"cross"}],
		[["SBS", "HSD", "SBS"], {&"sword": &"x"}],
		[["SSS", "SHB", "SBH"], {&"sword": &"double"}],   # 左の縦と上段は T ではない
		[["SSS", "SHS", "SBS"], {&"sword": &"triple"}],
		[["SSS", "SSS", "SSS"], {&"sword": &"full_board"}],
		[["SSS", "SWS", "SSS"], {&"sword": &"full_board"}],
		[["WSS", "SWS", "SSS"], {&"sword": &"full_board"}],
		[["WSS", "SWS", "SSW"], {&"sword": &"full_board"}],   # ワイルドは 9 マスに 5 枚まで（D-127）
		[["WSW", "SWS", "WSW"], {&"sword": &"full_board"}],
		[["SWS", "SWS", "SWS"], {&"sword": &"full_board"}],   # 中央の窓がすべてワイルド
		[["WSW", "WWS", "WSW"], {&"sword": &"cross", &"wild": &"x"}],   # 6 枚では 9 マスそろいにならない
		[["SBH", "SBD", "SBH"], {}],
		[["BBB", "BHB", "BDB"], {&"bolt": &"triple"}],
		[["SSS", "SSS", "SSB"], {&"sword": &"cross"}],
	]
	for x in cases:
		var got := {}
		var r := _eval(x[0])
		for f: Dictionary in r.formations:
			_check(not got.has(f.symbol), "同じ絵柄の複合役は 1 つだけ")
			got[f.symbol] = f.id
		_check(got == x[1], "%s → %s（期待 %s）" % [x[0], got, x[1]])
		_check((r.full != &"") == (x[1].values().has(&"full_board")), "FULL BOARD の印 %s" % [x[0]])
	# 別々の絵柄の縦役はそれぞれ成立する
	var v := _eval(["SBH", "SBH", "SBH"])
	_check(v.verticals.size() == 3 and v.formations.is_empty(), "絵柄の違う縦役 3 本 %s" % v)
	# ラインの組 256 通りすべてで、選ばれるのは条件を満たす中で並びが先のもの。倍率は 200% を超えない
	for m in 256:
		var n := 0
		for b in 8:
			n += (m >> b) & 1
		var f := res.formation_for(m, n, false)
		if f != null:
			_check(f.percent <= 200 and f.matches(m, n, false) and not f.full, "組 %d" % m)
			for o in res.formations:
				_check(o.percent <= f.percent or not o.matches(m, n, false), "組 %d: 上位が優先 %s" % [m, f.id])
		else:
			_check(n < 2, "2 本以上なら必ず何かの複合役")


func _dealt(events: Array, source: StringName = &"") -> int:
	var n := 0
	for e: Dictionary in events:
		if e.type == &"damage_enemy" and (source == &"" or e.get("source", &"") == source):
			n += int(e.amount)
	return n


func _action(symbol: StringName, line_count: int = 0) -> SpinAction:
	var a := SpinAction.new()
	a.line_multipliers = PackedInt32Array([1, 1, 1, 1, 1])
	for i in line_count:
		a.wins.append({"line": i, "symbol": symbol})
		a.line_mods.append({})
	a.line_bonus = cfg.line_bonus(line_count)
	return a


func _battle() -> Battle:
	var b := Battle.new(rules)
	b.enemy_hp = 1000000
	b.enemy_max_hp = 1000000
	b.player_hp = 30
	return b


func _test_amounts() -> void:
	_check(ResonanceJudge.amount(6, 40, 100, 100) == 3, "剣の共鳴 6×40%% = 2.4 → 切り上げて 3")
	_check(ResonanceJudge.amount(6, 40, 150, 100) == 4, "PERFECT 3.6 → 4")
	_check(ResonanceJudge.amount(6, 40, 150, 175) == 7, "PERFECT × CROSS 6.3 → 7")
	var one := func(sym: StringName, strength: int, formation: int) -> Array:
		var b := _battle()
		var a := _action(sym)
		a.resonances = [{"reel": 1, "symbol": sym, "perfect": strength > 100, "strength": strength, "formation": formation}]
		return [b, BattleResolver.resolve_now(b, a)]
	var r: Array = one.call(&"sword", 100, 100)
	_check(_dealt(r[1]) == 3 and r[1].all(func(e: Dictionary) -> bool: return e.type != &"damage_enemy" or (e.reel == 1 and e.source == &"resonance")), "剣の共鳴 %s" % [r[1]])
	r = one.call(&"shield", 150, 100)
	_check(r[0].player_block == 4, "盾の共鳴（PERFECT）")
	r = one.call(&"heart", 100, 200)
	_check(r[0].player_hp == 35, "ハートの共鳴は最大 HP の 8%%（切り上げ）。複合役では増えない %d" % r[0].player_hp)
	r = one.call(&"bolt", 100, 100)
	_check(_dealt(r[1]) >= 4, "雷の共鳴 9×40%% → 4（%d）" % _dealt(r[1]))
	r = one.call(&"skull", 100, 100)
	_check(_dealt(r[1]) == 14 and r[0].player_hp == 27, "ドクロの共鳴 HP −3・14 ダメージ")
	r = one.call(&"rainbow_seven", 100, 100)
	_check(_dealt(r[1]) == 60, "虹7 の共鳴")
	# 複合役は同時成立ボーナスに足す: 横 1 本 + CROSS = 1.75 倍、斜め 2 本 = 2 + 1 = 3 倍
	for x in [[1, 75, 6 * 175 / 100], [2, 100, 2 * (6 * 300 / 100)], [1, 0, 6]]:
		var b := _battle()
		var a := _action(&"sword", x[0])
		for i in x[0]:
			a.line_mods[i] = {"formation_add": x[1]}
		_check(_dealt(BattleResolver.resolve_now(b, a)) == x[2], "複合役の倍率 %s" % [x])
	# ハートの複合役は回復を増やさず、ブロックにする
	var bh := _battle()
	var ah := _action(&"heart", 1)
	ah.line_mods[0] = {"formation_add": 100}
	BattleResolver.resolve_now(bh, ah)
	_check(bh.player_hp == 30 + int(rules.role_power[&"heart"]) and bh.player_block == int(rules.role_power[&"heart"]), "ハートの X FORMATION")
	# FULL BOARD: ラインの効果の代わりに 1 回だけ
	for sym in [&"sword", &"shield", &"heart", &"gem", &"bolt", &"skull"]:
		var b := _battle()
		var a := _action(sym, 5)
		a.full_board = {"symbol": sym, "percent": 100}
		var ev := BattleResolver.resolve_now(b, a)
		var e := res.effect_of(sym)
		_check(ev.all(func(z: Dictionary) -> bool: return int(z.get("line", -1)) == -1), "FULL BOARD ではラインの効果を出さない %s" % sym)
		_check(e.full_attack == 0 or _dealt(ev) >= e.full_attack, "%s の FULL BOARD のダメージ %d" % [sym, _dealt(ev)])
		_check(sym != &"heart" or b.player_hp == b.player_max_hp, "ハートの FULL BOARD は全回復")
		_check(sym != &"shield" or b.player_block == e.full_block, "盾の FULL BOARD")
	# FULL BOARD は、くり返して弱まったあとでも、8 マスの X FORMATION（4 ライン + PERFECT 共鳴 2 つ）に負けない
	for sym in [&"sword", &"bolt", &"skull", &"shield", &"gem"]:
		var got := []
		for full in [true, false]:
			var b := _battle()
			var a := _action(sym, 5 if full else 4)
			a.bolt_count = 9 if full else 8
			if full:
				a.full_board = {"symbol": sym, "percent": res.full_repeat(9)}
			else:
				for m: Dictionary in a.line_mods:
					m["formation_add"] = 100
				for reel in [0, 2]:
					a.resonances.append({"reel": reel, "symbol": sym, "perfect": true, "strength": 150, "formation": 200})
			got.append(_dealt(BattleResolver.resolve_now(b, a)) + b.player_block + b.gem_stacks)
		_check(got[0] >= got[1], "%s の FULL BOARD %d は X FORMATION %d 以上" % [sym, got[0], got[1]])
	# 進化したリール（2 回攻撃・威力 3 倍・傷で強くなる）でも、9 マスそろえるほうが X FORMATION より弱くならない
	for mod: Dictionary in [{"hits": 2}, {"power_percent": 300}, {"power_percent": 120, "hits": 2}, {"wound": 200}]:
		var got := []
		for full in [true, false]:
			var b := _battle()
			b.player_hp = b.player_max_hp / 3
			var a := _action(&"sword", 5 if full else 4)
			for m: Dictionary in a.line_mods:
				m.merge(mod, true)
			if full:
				a.full_board = {"symbol": &"sword", "percent": res.full_repeat(9)}
			else:
				for m: Dictionary in a.line_mods:
					m["formation_add"] = 100
				for reel in [0, 2]:
					a.resonances.append({"reel": reel, "symbol": &"sword", "perfect": true, "strength": 150, "formation": 200})
			got.append(_dealt(BattleResolver.resolve_now(b, a)))
		_check(got[0] >= got[1], "進化 %s の FULL BOARD %d は X FORMATION %d 以上" % [mod, got[0], got[1]])
	# 支援 → 攻撃の 2 段に分けても、合計は同じ
	for sym in [&"sword", &"shield", &"heart", &"gem", &"skull"]:
		var a := _action(sym, 5)
		a.full_board = {"symbol": sym, "percent": 70}
		var b1 := _battle()
		BattleResolver.resolve_now(b1, a.copy_for_preview())
		var b2 := _battle()
		BattleResolver.resolve_support(b2, a)
		BattleResolver.resolve_attack(b2, a)
		_check(b1.player_hp == b2.player_hp and b1.player_block == b2.player_block and b1.gem_stacks == b2.gem_stacks and b1.resonance_gold == b2.resonance_gold, "段に分けても同じ %s" % sym)
	# 封印された図柄は、縦役も FULL BOARD も効かない
	var bs := _battle()
	bs.sealed = {"role": &"sword", "turns": 1, "unit": 0}
	var sealed_action := _action(&"sword", 5)
	sealed_action.full_board = {"symbol": &"sword", "percent": 100}
	_check(_dealt(BattleResolver.resolve_now(bs, sealed_action)) == 0, "封印された図柄")


func _test_game() -> void:
	# 左リールだけ剣が 3 連続。1 番で止めると縦役
	var g := _game(["SSS-BH", "BH-GD-", "HG-BD-"])
	var ready := []
	g.resonance_ready.connect(func(i: Dictionary) -> void: ready.append(i))
	var r := _spin(g, [1, 2, 2])
	_check(ready.size() == 1 and ready[0].reel == 0 and ready[0].symbol == &"sword", "止まった瞬間に知らせる %s" % [ready])
	_check(r.resonance.verticals.size() == 1 and (r.action as SpinAction).resonances.size() == 1, "結果に入る")
	_check(r.wins.is_empty() and not (r.action as SpinAction).is_miss() and (r.action as SpinAction).title() == "剣の共鳴", "役なしでも共鳴だけで成立 %s" % (r.action as SpinAction).title())
	_check(r.line_bonus == 0, "縦役は同時成立ボーナスに数えない")
	# PERFECT: 剣を刻印して中心で止める。判定の幅は変わらない
	g.aim_target = &"sword"
	r = _spin(g, [1, 2, 2], 0)
	_check(r.resonance.verticals[0].perfect and r.resonance.verticals[0].strength == 150, "PERFECT 共鳴")
	g.pass_turn()
	g.aim_target = &"heart"
	r = _spin(g, [1, 2, 2], 0)
	_check(not r.resonance.verticals[0].perfect and r.resonance.verticals[0].strength == 100, "狙いと違えば PERFECT 共鳴にならない")
	# ワイルドの共鳴 → 次に成立した通常役が +30%、1 回だけ
	g = _game(["WWH-BD", "WB-SGD", "WH-BSD"])
	r = _spin(g, [0, 1, 1])
	g = _game(["WWWSSD", "SH-BGD", "SH-BGD"])
	g._next_role_percent = 0
	r = _spin(g, [1, 2, 2])
	_check(g._next_role_percent == 30, "ワイルドの共鳴をためる %d" % g._next_role_percent)
	r = _spin(g, [3, 0, 0])
	_check(r.wins.any(func(w: Dictionary) -> bool: return w.symbol == &"sword") and r.resonance.boost == 30 and g._next_role_percent == 0, "次の役で使う %s" % [r.resonance])
	# BAR の共鳴: この回転の攻撃力 +50%。大当たりにはならない
	g = _game(["AAA-BH", "BH-GD-", "HG-BD-"])
	r = _spin(g, [1, 2, 2])
	_check(r.attack_percent == 150 and r.bonus == &"" and not g.rush.is_active(), "BAR の共鳴 %d" % r.attack_percent)
	# FULL BOARD の繰り返し
	g = _game(["SSSSSS", "SSSSSS", "SSSSSS"])
	var got := []
	for i in 4:
		r = _spin(g, [1, 1, 1])
		got.append((r.action as SpinAction).full_board.percent)
		_check((r.action as SpinAction).resonances.is_empty(), "FULL BOARD では縦役を別に数えない")
	_check(got == [100, 80, 80, 80], "同じ戦闘での繰り返し %s" % [got])
	g.start_battle()
	r = _spin(g, [1, 1, 1])
	_check((r.action as SpinAction).full_board.percent == 100, "次の戦闘では元の強さ")


func _test_caps() -> void:
	# 回復は 1 ターンの合計に上限。RUSH の回転を何回続けても超えない
	var b := _battle()
	b.player_max_hp = 100
	b.player_hp = 1
	for i in 50:
		b.resonate({"reel": 0, "symbol": &"heart", "strength": 150, "formation": 100}, 0, 100, true, true)
	_check(b.player_hp == 1 + res.heal_turn_cap_percent, "回復の上限 %d" % b.player_hp)
	b.resolve_enemy()
	var hp := b.player_hp
	b.resonate({"reel": 0, "symbol": &"heart", "strength": 100, "formation": 100}, 0, 100, true, true)
	_check(b.player_hp > hp, "次のターンには戻る")
	for i in 50:
		b.resonate({"reel": 0, "symbol": &"gem", "strength": 150, "formation": 100}, 0, 100, true, true)
	_check(b.resonance_gold == res.gold_battle_cap, "ゴールドの上限 %d" % b.resonance_gold)
	# 魔力は 1 ターンの合計に上限
	var g := _game(["BBBBBB", "HD-HD-", "GS-GS-"])
	g.free_spins = 20
	for i in 6:
		_spin(g, [1, 2, 2])
	_check(g.gauge.mana == res.mana_turn_cap, "魔力の上限 %d" % g.gauge.mana)


func _test_rush() -> void:
	# 赤 7・虹 7 の縦役では RUSH に入らない。次の突入時のストックになり、1 戦闘の上限がある
	for t in ["777-BH", "RRR-BH"]:
		var g := _game([t, "BH-GD-", "HG-BD-"])
		for i in 12:
			_spin(g, [1, 2, 2])
			g.gauge.reset()
		_check(not g.rush.is_active() and int(g.battle_log.get("resonances", 0)) == 12, "%s の縦役だけでは RUSH に入らない" % t)
		_check(g._entry_stock == (res.rush_stock_battle_cap if t[0] == "7" else 0), "ためたストック %d" % g._entry_stock)
	# RUSH 中: ストックは上限まで。昇格はしない
	var g := _game(["777-BH", "BH-GD-", "HG-BD-"])
	g.debug_enabled = true
	g.debug_enter_rush(0)
	var gained := [0]
	g.rush_event.connect(func(e: Dictionary) -> void:
		if e.type == &"stock_gain" and e.source == &"resonance":
			gained[0] += 1
		_check(e.type != &"rank_up", "赤 7 の縦役で昇格しない"))
	var rush_spins := 0
	while g.rush.is_active() and rush_spins < 200:
		rush_spins += 1
		_spin(g, [1, 2, 2])
	_check(gained[0] <= res.rush_stock_battle_cap and rush_spins < 200, "RUSH 中のストックは %d 回まで、%d 回転で終わる" % [gained[0], rush_spins])


func _test_codec() -> void:
	var g := _game(["SSSSBH", "SSSSBH", "SSSSBH"])
	var r := _spin(g, [1, 5, 1])
	var a: SpinAction = r.action
	var b := ActionCodec.decode(bytes_to_var(var_to_bytes(ActionCodec.encode(a))))
	a.flag = &""
	_check(str(a) == str(b), "送って受け取っても同じ")
	var x := _battle()
	var y := _battle()
	_check(str(BattleResolver.resolve_now(x, a)) == str(BattleResolver.resolve_now(y, b)) and BattleSync.sum(x) == BattleSync.sum(y), "どの端末でも同じ結果")
	_check(BattleSync.snapshot(x).players[0].has("resonance_healed"), "合わせ直しの対象に入っている")


## 縦役の調整値を変えても、滑り・停止位置・乱数・成立役は変わらない（判定は盤面を読むだけ）。
func _test_slip_unchanged() -> void:
	var out := []
	for off in 2:
		var g := _game([], 77)
		g.lottery.rules.total_cap_ppm = 200000
		if off == 1:
			g.resonance_rules = ResonanceRules.new()
		var log := []
		g.turn_resolved.connect(func(r: Dictionary) -> void:
			log.append([(r.action as SpinAction).stop_indices, r.bonus, r.wins.size(), r.omens]))
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		var t := 0
		for i in 400:
			g.battle.player_hp = 60
			t += 5000000
			g.machine.lever_on(t)
			for reel in 3:
				t += 900000 + rng.randi_range(0, 700000)
				g.machine.stop_reel(reel, t)
			t += 2000000
			g.machine.advance(t)
		out.append(str(log))
	_check(out[0] == out[1], "縦役の有無で、停止位置・抽選・予告が変わらない")


## 編集画面の調べもの: 縦役の停止位置・届く複合役（総当たりと一致）・理由の文。
func _test_report() -> void:
	var strips: Array[ReelStrip] = [_strip("SSB-DH"), _strip("SSSS-B"), _strip("S-SWBH")]
	var spots := ResonanceReport.spots(strips, rules, res)
	_check(spots[0].is_empty() and spots[1][&"sword"] == PackedInt32Array([1, 2]) and not spots[2].has(&"sword"), "停止位置 %s" % [spots])
	var runs := ResonanceReport.runs(spots[1], 6)
	_check(runs.size() == 1 and runs[0].cells == [0, 1, 2, 3], "4 連続は 1 本の線 %s" % [runs])
	_check(ResonanceReport.runs({&"sword": PackedInt32Array([0, 1, 2])}, 3).size() <= 3, "全部同じ絵柄でも止まる")
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for t in 40:
		strips = []
		for r in 3:
			var text := ""
			for i in 8:
				text += "SSSSBWD-"[rng.randi_range(0, 7)]
			strips.append(_strip(text))
		var c: SlotConfig = cfg.duplicate()
		c.strips = strips
		var want := {}
		for i in 512:
			var idx := PackedInt32Array([i % 8, (i / 8) % 8, i / 64])
			for f: Dictionary in ResonanceJudge.evaluate(c, rules, res, idx, LineJudge.evaluate(c, rules, idx)).formations:
				if f.symbol == &"sword":
					want[f.id] = true
		var got := {}
		for id in ResonanceReport.reachable(strips, &"sword", rules, res):
			got[id] = true
		var same := got.size() == want.size()
		for id in want:
			same = same and got.has(id)
		_check(same, "届く複合役が総当たりと一致 %s / %s %s" % [got.keys(), want.keys(), strips.map(func(s: ReelStrip) -> Array: return s.symbols)])
	# 理由の文
	var g := _game(["SSBDHG", "SBDHGK", "SBDHGK"])
	g.outside_battle = true
	var texts := func(sg: SlotGame, op: StringName, arg: StringName, target: Dictionary) -> String:
		var s := ReelEditSession.open(sg, {"op": op, "arg": arg})
		s.editor.rules = s.editor.rules.duplicate()
		s.editor.rules.min_cells = 3
		var a := PlacementAdvisor.new(s, HitRateService.new())
		a.begin_scan()
		var c := a.evaluate(target)
		_check(c.ok, "置ける %s" % c.error)
		a.simulate_one(c)
		var out := "\n".join(c.reasons.map(func(x: Dictionary) -> String: return x.text))
		s.close()
		return out
	var t1: String = texts.call(g, &"add", &"sword", {"reel": 0, "at": 1})
	_check(t1.contains("ここに剣を追加すると、剣の共鳴が解放されます") and t1.contains("CROSS") == false, t1)
	g = _game(["BBBSHG", "SBDHGK", "SBDHGK"])
	g.outside_battle = true
	var t2: String = texts.call(g, &"add", &"sword", {"reel": 0, "at": 1})
	_check(t2.contains("既存の雷の共鳴が失われます"), t2)


## 編集画面の試算（HitRateSim）と、本番の 1 回転を全押し位置で比べる。刻印なしの等確率。
func _test_sim() -> void:
	for texts: Array in [["SSSWDH-G", "SSS-DHBG", "SSSBDH-K"], ["BBBW-HD", "BBBDH-S", "BBBHS-G"], ["HHHKKK", "HHHDDD", "HHHGGG"], ["SSWDHSW-", "WSSWBH-G", "SWSHDB-S"], ["SSSWDH-K", "WWWSDH-B", "SSWBDH-K"]]:
		var g := _game(texts)
		var input := HitRateSim.make_input(g.build, {"rules": rules, "template": g.base_config, "battle_mods": g.battle_mods, "gear_power": {},
			"attack_percent": 100, "synergies": g.synergies, "upgrade_percent": g.build_rules.upgrade_power_percent})
		var want := HitRateSim.run(input, HitRateSim.profile())
		var n: Array = g.machine.config.strips.map(func(s: ReelStrip) -> int: return s.length())
		var dmg := 0
		var block := 0
		var vert := {}
		var forms := {}
		var total: int = n[0] * n[1] * n[2]
		for i in total:
			var pos := [i % n[0], (i / n[0]) % n[1], i / (n[0] * n[1])]
			var st := {}
			for reel in 3:
				st[reel] = posmod(pos[reel] + ReelControl.choose_slip(g.machine.config, rules, st, reel, pos[reel], &""), n[reel])
			var idx := PackedInt32Array([st[0], st[1], st[2]])
			var a := SpinAction.new()
			a.stop_indices = idx
			a.wins = LineJudge.evaluate(g.machine.config, rules, idx).filter(func(w: Dictionary) -> bool: return not rules.is_bonus(w.symbol))
			var v := ResonanceJudge.evaluate(g.machine.config, rules, res, idx, a.wins)
			var seen := {}
			for x: Dictionary in v.verticals:
				if v.full == &"" and not seen.has(x.symbol):
					seen[x.symbol] = true
					vert[x.symbol] = int(vert.get(x.symbol, 0)) + 1
			for f: Dictionary in v.formations:
				forms[f.id] = int(forms.get(f.id, 0)) + 1
		var ok := true
		for s in vert:
			ok = ok and absf(float(want.resonance.get(s, 0.0)) - float(vert[s]) / total) < 0.0001
		for f in forms:
			ok = ok and absf(float(want.formations.get(f, 0.0)) - float(forms[f]) / total) < 0.0001
		_check(ok and forms.size() == want.formations.size() and vert.size() == want.resonance.size(), "縦役・複合役の試算 %s / %s %s" % [want.resonance, vert, forms])
		# ダメージとブロックは、実際の SlotGame を等間隔の時刻で回した平均と比べる
		var rng := RandomNumberGenerator.new()
		rng.seed = 3
		var spins := 6000
		var hold := [0, 0]
		g.turn_resolved.connect(func(r: Dictionary) -> void:
			hold[0] += _dealt(r.player_events)
			for e: Dictionary in r.player_events:
				if e.type == &"block":
					hold[1] += int(e.amount))
		var t := 0
		for i in spins:
			g.battle.player_max_hp = 1000   # 途中で倒れて回転が止まらないように
			g.battle.player_hp = 900
			g.battle.gem_stacks = 0
			g.battle.resonance_healed = 0
			g.battle.units[0].break_value = 0
			g.battle.units[0].broken = 0
			g._next_role_percent = 0
			g._full_boards = 0
			t += 5000000
			g.machine.lever_on(t)
			for reel in 3:
				t += 900000 + rng.randi_range(0, 2000000)
				g.machine.stop_reel(reel, t)
			t += 2000000
			g.machine.advance(t)
		dmg = hold[0]
		block = hold[1]
		_check(absf(float(dmg) / spins / want.damage - 1.0) < 0.07, "ダメージの試算 %.2f / 実測 %.2f" % [want.damage, float(dmg) / spins])
		_check(want.block < 0.5 or absf(float(block) / spins / want.block - 1.0) < 0.12, "ブロックの試算 %.2f / 実測 %.2f" % [want.block, float(block) / spins])
		print("  %s: ダメージ 試算 %.1f / 実測 %.1f、ブロック %.1f / %.1f、複合役 %s" % [texts, want.damage, float(dmg) / spins, want.block, float(block) / spins, want.formations])

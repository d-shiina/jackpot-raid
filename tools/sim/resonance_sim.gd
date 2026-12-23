extends SceneTree
## 縦役（共鳴）・複合役のバランス検証。ゲーム本体の SlotGame をそのまま回す（リール制御・内部抽選・RUSH・3 スピン制の戦闘を含む）。人間の実測ではない。
## 使い方: godot --headless --path . -s tools/sim/resonance_sim.gd -- [回転数] [出力先.json] [担当番号/分割数 例 0/4] [構成,… / all] [off]
## 最後に off を付けると、縦役と複合役を外した状態（この機能が入る前と同じ計算）で回す。
## まとめは python3 tools/sim/resonance_report.py（docs/reports/RESONANCE_SIM_REPORT.md）。
##
## 打ち手（押す時刻のぶれは正規分布。σ はミリ秒。release_sim.gd と同じ想定）:
##   beginner σ45 / middle σ22 / advanced σ11: 狙う絵柄の、縦に 3 つ並ぶ場所のまん中（無ければいちばん近い 1 枚）を狙う
##   optimal: 誤差 0。滑りまで知っていて、共鳴になる位置を選ぶ（理論値）
## 1 戦は 15 回転（RUSH 中なら終わるまで）。敵は倒れず、HP は毎回転 半分に戻す（回復の量を測るため）。
## combo5（5 連続）は、いまの決まり（同じ絵柄は 1 本 4 枚まで）では作れない。上限を外した検証専用。

const PLAYERS := [&"beginner", &"middle", &"advanced", &"optimal"]
const SIGMA := {&"beginner": 45.0, &"middle": 22.0, &"advanced": 11.0}
const BUILDS := [&"initial", &"run3", &"run5", &"compress", &"wild", &"vertical", &"perfect", &"swordsman", &"mage"]
const BATTLE_TURNS := 5   # 1 ターンは 3 回転。追加の回転があるターンは 4 回転になる
const GUESSES: Array[StringName] = [&"seven", &"bar", &"rainbow_seven"]

var _rng := RandomNumberGenerator.new()
var _off := false
var _slips := {}
const RES: ResonanceRules = preload("res://data/resonance.tres")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var spins := int(args[0]) if args.size() > 0 else 2000
	var out_path: String = args[1] if args.size() > 1 else "/tmp/resonance_sim.json"
	var part := PackedStringArray((args[2] if args.size() > 2 else "0/1").split("/"))
	var only := PackedStringArray(args[3].split(",")) if args.size() > 3 and args[3] != "all" else PackedStringArray()
	_off = args.has("off")
	var results := []
	var i := 0
	for b: StringName in BUILDS:
		if not only.is_empty() and not only.has(String(b)):
			continue
		for p: StringName in PLAYERS:
			if i % int(part[1]) == int(part[0]):
				var r := _run(b, p, spins, 9000 + PLAYERS.find(p))
				r.merge({"build": b, "player": p})
				results.append(r)
			i += 1
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(results))
	f.close()
	quit()


func _relic(g: SlotGame, id: String) -> void:
	g.battle_mods.add_relic(load("res://data/relics/battle/%s.tres" % id))


## 構成を作る。戻り値は狙う絵柄。
func _build(g: SlotGame, b: StringName) -> StringName:
	var main: StringName = &"sword"
	if b == &"swordsman" or b == &"mage":
		var kit: CharacterKit = load("res://data/characters/kits/%s.tres" % ("explorer" if b == &"swordsman" else "mage"))
		g.set_character(kit)
		main = &"bolt" if b == &"mage" else &"sword"
	if b == &"initial":
		return main
	var br: ReelBuildRules = g.build_rules.duplicate()
	br.check_kick_on_commit = false
	if b == &"run5":
		br.max_same_symbol = 9
	var ed := ReelBuildEditor.new(br, g.rules, g.base_config)
	ed.begin(g.build, &"debug", false)
	ed.ops_left = -1
	ed.rare = true
	for r in 3:
		var goal: int = 5 if b == &"run5" else 3
		while int(ed.draft.role_counts(r).get(main, 0)) < goal:
			var at := _first(ed, r, main)
			if not (ed.add(r, at + 1, main) if at >= 0 else ed.add(r, 1, main)).ok:
				break
		if b == &"run5":
			_gather(ed, r, main)
		else:
			ed.align(r, _first(ed, r, main))
		if b == &"wild":
			while int(ed.draft.role_counts(r).get(&"wild", 0)) < 2:
				if not ed.add(r, _first(ed, r, main), &"wild").ok:
					break
		if b == &"compress":
			for role: StringName in [&"blank", &"skull", &"gem", &"heart", &"shield", &"bolt"]:
				while ed.draft.length(r) > br.min_cells and _first(ed, r, role) >= 0 and ed.remove(r, _first(ed, r, role)).ok:
					pass
		if b == &"vertical":
			var strip: ReelStrip = ed.draft.role_strips()[r]
			for i in strip.length():
				if ResonanceJudge.vertical_at(strip, i, g.rules, g.resonance_rules) == main:
					ed.engrave(r, i)
					ed.gild(r, i)
					break
	g.build.assign(ed.draft)
	var c: SlotConfig = g.base_config.duplicate()
	c.strips = g.build.role_strips()
	g.machine.config = c
	g.machine.rebuild_reels()
	g.reel_build_changed.emit(g.build)
	if b == &"vertical":
		for id in ["resonance_stone", "twin_gears", "cross_sigil", "fate_gear", "sage_eye"]:
			_relic(g, id)
	if b == &"perfect":
		g.battle_mods.perfect_effect_add += 50   # 目押し特化の装備を重ねた想定
	return main


func _first(ed: ReelBuildEditor, reel: int, role: StringName) -> int:
	for i in ed.draft.length(reel):
		if ed.draft.catalog.role_of(ed.draft.cell_at(reel, i).symbol_id) == role:
			return i
	return -1


func _gather(ed: ReelBuildEditor, reel: int, role: StringName) -> void:
	var cells: Array = ed.draft.reels[reel]
	var mine := cells.filter(func(c: ReelCell) -> bool: return ed.draft.catalog.role_of(c.symbol_id) == role)
	var at := _first(ed, reel, role)
	for c in mine:
		cells.erase(c)
	for c in mine:
		cells.insert(mini(at, cells.size()), c)


func _run(build: StringName, player: StringName, spins: int, seed_value: int) -> Dictionary:
	_rng.seed = seed_value
	var m := SlotMachine.new(load("res://data/slot_config.tres"))
	var g := SlotGame.new(m, load("res://data/game_rules.tres"), RngService.new(seed_value), load("res://data/rush_rules.tres"),
		load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	var main := _build(g, build)
	_slips.clear()
	if _off:
		g.resonance_rules = RES.duplicate()
		g.resonance_rules.enabled = false
	var strips := []
	for s in m.config.strips:
		strips.append(s.length())
	var r := {"spins": 0, "normal": 0, "hit": 0, "vertical": 0, "perfect_vertical": 0, "formations": {}, "full": 0, "damage": 0, "res_damage": 0, "max_turn": 0, "max_spin": 0,
		"block": 0, "heal": 0, "mana": 0, "all_perfect": 0, "free": 0, "rush_count": 0, "rush_spins": 0, "rush_chain": 0, "rush_max_spins": 0, "battles": 0, "battle_max_spins": 0,
		"bonus": 0, "ultimates": 0, "releases": 0, "gold": 0, "strips": strips, "turns": 0, "stuck": 0}
	var cue := {"on": false}
	var got := [{}]
	var here := [0]
	var count := func(events: Array) -> int:
		var sum := 0
		for e: Dictionary in events:
			match e.type:
				&"damage_enemy":
					sum += int(e.amount)
					if e.get("source", &"") == &"resonance":
						r.res_damage += int(e.amount)
				&"block": r.block += int(e.amount)
				&"heal": r.heal += int(e.amount)
				&"gold_bonus": r.gold += int(e.percent)
		r.damage += sum
		return sum
	g.announce_cue.connect(func(c: Dictionary) -> void:
		if c.kind == &"confirm":
			cue.on = true)
	g.aim_prompt.connect(func(_i: Dictionary) -> void: cue.on = true)
	g.turn_resolved.connect(func(res: Dictionary) -> void: got[0] = res)
	g.player_battle_resolved.connect(func(plan: Dictionary) -> void:
		r.turns += 1
		r.max_turn = maxi(r.max_turn, count.call(plan.events)))
	var t := 0
	var guess := 0
	var held := 0   # ボーナスを持ち越している回転数。告知がなくても 3 回転続けば、止まり方で気づいて狙いはじめる
	var turn0 := 0
	var in_rush := false
	var rush_run := 0
	var idle := 0
	while r.spins < spins:
		var hp_max := g.battle.player_max_hp
		g.battle.units[0].hp = 1 << 40
		g.battle.units[0].max_hp = 1 << 40
		g.battle.player_hp = hp_max / 2
		g.battle.player_block = 0
		if (r.turns - turn0 >= BATTLE_TURNS and not g.rush.is_active()) or g.battle.outcome != Battle.Outcome.ONGOING:
			r.battles += 1
			r.battle_max_spins = maxi(r.battle_max_spins, here[0])
			here[0] = 0
			turn0 = r.turns
			g.start_battle()
			continue
		if g.release_fate():
			r.releases += 1
		elif g.use_ultimate():
			r.ultimates += 1
		cue.on = held >= 3 or (cue.on and held > 0)
		g.aim_target = main
		if not m.lever_on(t):
			t += 100000
			idle += 1
			if idle > 1000:
				r.stuck += 1
				g.start_battle()
				idle = 0
			continue
		idle = 0
		var free0 := g.free_spins
		var mana0 := g.gauge.mana
		t += 800000
		var target := main
		for reel in 3:
			t += _rng.randi_range(200000, 500000)
			target = GUESSES[guess % 3] if cue.on else main
			if reel == 0:
				g.aim_target = target
			t = maxi(t, _press(g, player, reel, t, target))
			m.stop_reel(reel, t)
		t += 1500000
		m.advance(t)
		t += 200000
		var res: Dictionary = got[0]
		r.spins += 1
		here[0] += 1
		r.free += maxi(g.free_spins - free0, 0)
		r.mana += maxi(g.gauge.mana - mana0, 0)
		if cue.on:
			guess = 0 if res.bonus != &"" else guess + 1
		held = held + 1 if g.bonus_flag != &"" else 0
		r.bonus += int(res.bonus != &"")
		r.all_perfect += int(res.all_perfect)
		r.hit += int(not res.wins.is_empty())
		var v: Dictionary = res.resonance
		r.vertical += int(not v.verticals.is_empty())
		r.perfect_vertical += int(v.verticals.any(func(x: Dictionary) -> bool: return x.get("perfect", false)))
		r.full += int(v.full != &"")
		for f: Dictionary in v.formations:
			r.formations[f.id] = int(r.formations.get(f.id, 0)) + 1
		if res.rush_spin:
			r.max_spin = maxi(r.max_spin, count.call(res.player_events) if not res.get("stocked", false) else 0)
			r.rush_spins += 1
			rush_run += 1
			r.rush_max_spins = maxi(r.rush_max_spins, rush_run)
		var now_rush: bool = g.rush.is_active()
		if now_rush and not in_rush:
			r.rush_count += 1
			rush_run = 0
		if now_rush:
			r["_chain"] = g.rush.state.chain
		elif in_rush:
			r.rush_chain += int(r.get("_chain", 0))
		in_rush = now_rush
	return r


## 滑り。同じ条件（配列・止まっているリール・持ち越し）なら同じ結果なので、覚えておく。
func _slip(g: SlotGame, reel: int, index: int, flag: StringName) -> int:
	var key := [reel, index, flag, g._stopped.get(0, -1), g._stopped.get(1, -1)]
	if not _slips.has(key):
		_slips[key] = ReelControl.choose_slip(g.machine.config, g.rules, g._stopped, reel, index, flag)
	return _slips[key]


## 押す時刻。狙う絵柄が縦に 3 つ並ぶ場所があれば、そのまん中を狙う。
func _press(g: SlotGame, player: StringName, reel: int, t0: int, target: StringName) -> int:
	var model := g.machine.reels[reel]
	var strip: ReelStrip = g.machine.config.strips[reel]
	var span := strip.length() * ReelModel.MK
	var speed := model.cruise_speed()
	var from := t0 + 100000
	var pos := model.pos_mk_at(from)
	if player == &"optimal":
		var best := 0
		var best_score := -1
		for b in strip.length():
			var slip := _slip(g, reel, b, g.bonus_flag)
			var sym := strip.symbol_at(b + slip)
			var score := (4 - slip) * 10 + (5 if sym == target else 0)
			if sym == target and ResonanceJudge.vertical_at(strip, b + slip, g.rules, RES) == target:
				score += 3
			if g.bonus_flag != &"" and sym == g.bonus_flag:
				score += 1000
			if score > best_score:
				best_score = score
				best = b
		return from + posmod(best * ReelModel.MK - 250 - pos, span) * 1000000 / speed
	var wait := span * 3
	for i in strip.length():
		if strip.symbols[i] == target:
			var d := posmod(i * ReelModel.MK - pos, span)
			# 並んでいる場所を優先。中級者からは、滑って外れる場所（その回転でボーナスが揃ってしまう所など）を避ける
			var at := i
			if player != &"beginner":
				at += _slip(g, reel, i, &"")
			if ResonanceJudge.vertical_at(strip, at, g.rules, RES) != target:
				d += span * (1 if strip.symbol_at(at) == target else 2)
			wait = mini(wait, d)
	return maxi(from + (wait % span) * 1000000 / speed + int(_rng.randfn(0.0, SIGMA[player]) * 1000.0), t0)

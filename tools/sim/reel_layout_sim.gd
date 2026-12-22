extends SceneTree
## リール配列の比較（docs/REEL_CUSTOMIZATION.md 9 章）。配列の方針ごとに、本番の SlotGame を回して効果を測る。
## 使い方: godot --headless --path . -s tools/sim/reel_layout_sim.gd -- [回転数] [出力先.json] [担当番号/分割数] [上書き…]
##   上書きの例: off（シナジーなし） cap=80（役の効果の上限） max=1（全シナジーの重複上限）
##   line=1-2-3-4-6（同時成立ボーナス） same=6（1 リールの同じ絵柄の上限） only=initial,best（配列を絞る）
##   release（狙う役をマーキングし、魔力がたまりしだい運命解放する。無ければ解放は使わない）
## まとめは python3 tools/sim/reel_layout_report.py（docs/reports/REEL_LAYOUT_REPORT.md）。
##
## 配列はどれも、初期配列に 9 枚足したもの（1 ランで足せる枚数の目安）。
##   random / even / cluster / best は、足す絵柄の並びが同じ（雷 3・剣 2・盾 2・ハート 1・宝石 1）で、置く場所だけが違う。
##   synergy は足す絵柄も自由に選んで、シナジーをできるだけ多く成立させる。mono_* は 1 種類だけを足す（1 リールの上限まで）。
## 打ち手: random = 無作為に押す。casual / skilled = その配列でいちばん効果の大きい役を狙う（早めを狙う。誤差 ±1000 / ±500mk）。
## 告知が出たら、ボーナス絵柄を順に狙う（run_sim と同じ）。告知のないままフラグを持ち越すと通常の役が揃いにくくなるので、
## NOTICE_SPINS 回転続いたら「何かおかしい」と気づいて狙い始めるものとする。

const OFFERS: Array[StringName] = [&"bolt", &"sword", &"shield", &"bolt", &"heart", &"sword", &"gem", &"shield", &"bolt"]
const PLAYERS := {"random": 0, "casual": 1000, "skilled": 500}
const RANDOM_SAMPLES := 6
## ボーナスの告知が出たら順に狙う候補（run_sim と同じ）。
const NOTICE_SPINS := 5
const GUESSES: Array[StringName] = [&"seven", &"bar", &"rainbow_seven"]

var _rng := RandomNumberGenerator.new()
var _same_cap := 0
var _release := false
## 上書きした設定を、読み直しで失わないように持っておく。
var _cfg: SlotConfig = load("res://data/slot_config.tres")
var _svc := HitRateService.new()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var spins := int(args[0]) if args.size() > 0 else 3000
	var out_path: String = args[1] if args.size() > 1 else "/tmp/layout.json"
	var part := (args[2] if args.size() > 2 else "0/1").split("/")
	var cat := SynergyCatalog.load_default()
	var only := PackedStringArray()
	for i in range(3, args.size()):
		var kv: PackedStringArray = args[i].split("=")
		match kv[0]:
			"off": cat.rules.enabled = false
			"cap": cat.rules.role_power_cap = int(kv[1])
			"max":
				for s in cat.list:
					s.max_stacks = int(kv[1])
			"line":
				_cfg.multi_line_bonus = PackedInt32Array(Array(kv[1].split("-")).map(func(x: String) -> int: return int(x)))
			"release": _release = true
			"same": _same_cap = int(kv[1])
			"only": only = kv[1].split(",")
	var jobs := []
	for name in ["initial", "even", "cluster", "best", "synergy", "mono_bolt", "mono_sword", "mono_shield"]:
		for p in PLAYERS:
			jobs.append([name, p, 0])
	for k in RANDOM_SAMPLES:
		for p in PLAYERS:
			jobs.append(["random", p, k])
	var results := []
	var built := {}
	if not only.is_empty():
		jobs = jobs.filter(func(j: Array) -> bool: return only.has(j[0]))
	for i in jobs.size():
		if i % int(part[1]) != int(part[0]):
			continue
		var j: Array = jobs[i]
		var bk := "%s%d" % [j[0], j[2]]
		if not built.has(bk):
			built[bk] = _layout(j[0], j[2])
		var r := _measure(built[bk], j[1], spins, 100 + i)
		r.merge({"layout": j[0], "player": j[1], "sample": j[2]})
		results.append(r)
		print(j, " ", r.damage)
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(results))
	quit()


func _game(seed_value: int) -> SlotGame:
	var m := SlotMachine.new(_cfg)
	var g := SlotGame.new(m, load("res://data/game_rules.tres"), RngService.new(seed_value), load("res://data/rush_rules.tres"),
		load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	g.build_rules = g.build_rules.duplicate()
	g.build_rules.check_kick_on_commit = false
	if _same_cap > 0:
		g.build_rules.max_same_symbol = _same_cap
	g.outside_battle = true
	return g


func _layout(name: String, sample: int) -> ReelBuild:
	var g := _game(1)
	_rng.seed = 700 + sample
	if name == "initial":
		return g.build
	if name == "synergy":
		_synergy_layout(g)
		return g.build
	var offers := OFFERS.duplicate()
	if name.begins_with("mono_"):
		offers.fill(StringName(name.trim_prefix("mono_")))
	for sym in offers:
		_add_one(g, sym, "cluster" if name.begins_with("mono_") else name)
	return g.build


func _add_one(g: SlotGame, sym: StringName, mode: String) -> void:
	var s := ReelEditSession.open(g, {"op": &"add", "arg": sym, "source": &"debug"})
	if mode == "random":
		for tries in 20:
			var reel := _rng.randi_range(0, 2)
			if s.place({"reel": reel, "at": _rng.randi_range(0, g.build.length(reel) - 1)}).ok:
				break
	else:
		var a := PlacementAdvisor.new(s, _svc)
		a.scan()
		a.simulate(true)
		var c := a.suggest(StringName(mode))
		if c.is_empty():
			return
		s.place(c[0].target)
	g.commit_reel_edit(s.editor)


## 9 枚で成立させられるだけ成立させる: 足りない枚数の少ないシナジーから順に（重複の上限まで）。
func _synergy_layout(g: SlotGame) -> void:
	var left := OFFERS.size()
	while left > 0:
		var best := {}
		for s in g.synergies.list:
			if int(g.synergy_state.stacks.get(s.id, 0)) >= s.max_stacks:
				continue
			for r in 3:
				var near := SynergyDetector.nearest(g.build.role_strips()[r].symbols, s)
				var n: int = near.missing.size()
				if n > 0 and n <= left and (best.is_empty() or n < best.near.missing.size()):
					var ed := g.begin_reel_edit(&"debug")
					var ok := _insert_all(ed, r, near.inserts)
					var keeps := true
					if ok:
						var st := SynergyDetector.detect(ed.draft.role_strips(), g.synergies)
						for id in g.synergy_state.stacks:
							keeps = keeps and int(st.stacks.get(id, 0)) >= int(g.synergy_state.stacks[id])
					ed.cancel()
					if ok and keeps:
						best = {"near": near, "reel": r}
		if best.is_empty():
			break
		var ed := g.begin_reel_edit(&"debug")
		_insert_all(ed, best.reel, best.near.inserts)
		g.commit_reel_edit(ed)
		left -= best.near.missing.size()


func _insert_all(ed: ReelBuildEditor, reel: int, inserts: Array) -> bool:
	for i in range(inserts.size() - 1, -1, -1):
		if not ed.add(reel, inserts[i].at, inserts[i].symbol).ok:
			return false
	return true


## いちばん効果の大きい役（試算）。
func _best_target(g: SlotGame, error: int) -> StringName:
	var ctx := PlacementAdvisor.make_context(g)
	var pr: PlacementRules = load("res://data/placement_rules.tres")
	var best: StringName = &"sword"
	var best_v := -1.0
	for role: StringName in [&"sword", &"bolt", &"skull", &"shield", &"heart"]:
		var s := HitRateSim.run(HitRateSim.make_input(g.build, ctx), HitRateSim.profile(role, error))
		var v: float = s.damage + s.block * pr.block_value + s.heal * pr.heal_value
		if v > best_v:
			best_v = v
			best = role
	return best


func _measure(build: ReelBuild, player: String, spins: int, seed_value: int) -> Dictionary:
	var g := _game(seed_value)
	g.build.assign(build)
	g.machine.config = ReelBuildEditor.new(g.build_rules, g.rules, g.base_config).config_of(g.build)
	g.machine.rebuild_reels()
	g.reel_build_changed.emit(g.build)
	var e := EnemyData.new()
	e.max_hp = 1 << 40
	var act := EnemyActionData.new()
	act.kind = &"attack"
	act.value = 12
	e.actions.assign([act])
	g.start_battle(e)
	var error: int = PLAYERS[player]
	var target := _best_target(g, error) if error > 0 else &""
	_rng.seed = seed_value
	var st := {"spins": 0, "normal_spins": 0, "damage": 0, "normal_damage": 0, "max": 0, "max_normal": 0, "block": 0, "heal": 0, "hit": 0, "perfect": 0, "bonus": 0,
		"flags": 0, "rush_enter": 0, "rush_spins": 0, "chain": 0, "counter": 0, "taken": 0, "synergy_damage": 0, "released_spins": 0, "released_damage": 0, "max_released": 0}
	g.bonus_drawn.connect(func(_f: StringName, is_new: bool) -> void:
		if is_new:
			st.flags += 1)
	g.rush_event.connect(func(ev: Dictionary) -> void:
		if String(ev.get("type", "")).contains("enter"):
			st.rush_enter += 1)
	g.enemy_turn_resolved.connect(func(evs: Array) -> void:
		for ev: Dictionary in evs:
			if ev.type == &"reflect":
				st.counter += ev.amount
			if ev.type == &"damage_player":
				st.taken += ev.amount)
	g.turn_resolved.connect(func(r: Dictionary) -> void:
		var d := 0
		for ev: Dictionary in r.player_events:
			match ev.type:
				&"damage_enemy":
					d += ev.amount
					if ev.has("synergy"):
						st.synergy_damage += ev.amount
				&"block": st.block += ev.amount
				&"heal": st.heal += ev.amount
		st.spins += 1
		st.damage += d
		st.max = maxi(st.max, d)
		if r.spin_mode == RushState.Mode.NONE:
			st.normal_spins += 1
			st.normal_damage += d
			st.max_normal = maxi(st.max_normal, d)
		else:
			st.rush_spins += 1
		if r.released:
			st.released_spins += 1
			st.released_damage += d
			st.max_released = maxi(st.max_released, d)
		if not (r.wins as Array).is_empty():
			st.hit += 1
		if r.bonus != &"":
			st.bonus += 1
		for gr: int in r.reel_grades:
			if gr == 0:
				st.perfect += 1)
	var cue := [false]
	var guess := 0
	var held := 0
	g.announce_cue.connect(func(c: Dictionary) -> void:
		if c.kind == &"confirm":
			cue[0] = true)
	g.aim_prompt.connect(func(_i: Dictionary) -> void: cue[0] = true)
	var won := [&""]
	g.turn_resolved.connect(func(r: Dictionary) -> void: won[0] = r.bonus)
	var t := 0
	for i in spins:
		cue[0] = false
		# 宝石の段階は 20 回転（1 戦の長さの目安）ごとに戻す。HP は毎回、減った状態から
		if i % 20 == 0:
			g.battle.gem_stacks = 0
		g.battle.player_hp = g.battle.player_max_hp / 2
		g.battle.enemy_hp = 1 << 40
		if _release:
			g.aim_target = target
			g.release_fate()
		if not g.machine.lever_on(t):
			break
		t += 800000
		held = held + 1 if g.bonus_flag != &"" else 0
		if held > NOTICE_SPINS:
			cue[0] = true
		for reel in 3:
			t += _rng.randi_range(150000, 900000)
			if target != &"":
				t = _aim(g, reel, t, GUESSES[guess % GUESSES.size()] if cue[0] else target, error)
			g.machine.stop_reel(reel, t)
		t += 3000000
		g.machine.advance(t)
		t += 200000
		if cue[0]:
			guess = 0 if won[0] != &"" else guess + 1
	st["target"] = target
	st["synergies"] = g.synergy_state.stacks.duplicate()
	st["lengths"] = [g.build.length(0), g.build.length(1), g.build.length(2)]
	st["strips"] = g.build.role_strips().map(func(s: ReelStrip) -> Array: return s.symbols)
	return st


## 次に来る target を、中心の 0〜2×誤差 手前で押す時刻（run_sim と同じ想定）。
func _aim(g: SlotGame, reel: int, t0: int, target: StringName, error: int) -> int:
	var model := g.machine.reels[reel]
	var syms := g.machine.config.strips[reel].symbols
	var v := model.velocity_at(t0)
	if v <= 0:
		return t0
	var pos := model.pos_mk_at(t0)
	var err := _rng.randi_range(-2 * error, 0)
	var best := -1
	for i in syms.size():
		if syms[i] == target:
			var d := posmod(i * 1000 + err - pos, syms.size() * 1000)
			if best < 0 or d < best:
				best = d
	return t0 if best < 0 else t0 + best * 1000000 / v

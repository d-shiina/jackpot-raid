extends SceneTree
## 目押しと引き込みの影響を分けて測るシミュレーション（U-611）。ゲーム本体の SlotGame をそのまま回す。
## 使い方: godot --headless --path . -s tools/sim/aim_sim.gd -- [回転数] [出力先.json] [担当番号/分割数 例 0/4]
## まとめは python3 tools/sim/aim_report.py（docs/reports/AIM_REPORT.md）。
##
## プレイヤーの想定 = 認識 × 押す精度
##   認識 omniscient: 告知・運命干渉・「狙え！」のどれかを見たら、内部成立した絵柄そのものを全リールで狙う（旧 aimer）
##   認識 human     : 確定告知・「狙え！」を見たらボーナス絵柄を狙う（どれかは分からないので、外すたびに赤 7 → BAR → 虹 7 と替える）。
##                    運命干渉を見たら、最後のリールでリーチの絵柄をリーチのラインの段に狙う。それ以外は適当な時刻に押す
##   認識 none      : いつも適当な時刻に押す
##   精度と狙い方: center = 狙った絵柄の中心を狙い、±誤差 mk（一様）でぶれる（遅れると引き込めない。以前の aimer）。
##                 early  = 遅れないように誤差ぶんだけ早めを狙う（押す位置は中心の 0〜2×誤差 手前。滑りで前へ引き込める）
## 引き込み on = 本番（最大 4 コマ）、off = 成立中のボーナスを引き込まない（滑り 0 のときだけ揃う。蹴飛ばしは残す）。
## 判定幅は、各リールの「押した位置と止まった位置の距離」を記録して、旧（±50/150/300）と新（±500/1000/1500）の両方で付け直す。

const OLD_WINDOWS := [50, 150, 300]
const NEW_WINDOWS := [500, 1000, 1500]

var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var spins := int(args[0]) if args.size() > 0 else 100000
	var out_path: String = args[1] if args.size() > 1 else "/tmp/aim_sim.json"
	var part := PackedStringArray((args[2] if args.size() > 2 else "0/1").split("/"))
	var me := int(part[0])
	var n_parts := int(part[1])
	var cases := []
	for pull in [true, false]:
		cases.append({"recog": &"none", "error": 0, "pull": pull, "aim": &"center"})
		cases.append({"recog": &"omniscient", "error": 250, "pull": pull, "aim": &"center"})
		for recog in [&"omniscient", &"human"]:
			for err in [250, 500, 1000, 2000]:
				cases.append({"recog": recog, "error": err, "pull": pull, "aim": &"early"})
	var results := []
	for i in cases.size():
		if i % n_parts != me:
			continue
		var c: Dictionary = cases[i]
		var r := _run(c.recog, c.error, c.pull, c.aim, spins, 5000 + i)
		r.merge(c)
		results.append(r)
		print("done ", c)
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(results))
	f.close()
	quit()


func _grade(d: int, windows: Array) -> int:
	for i in windows.size():
		if d <= windows[i]:
			return i
	return windows.size()


func _run(recog: StringName, error: int, pull: bool, aim: StringName, spins: int, seed_value: int) -> Dictionary:
	_rng.seed = seed_value
	var m := SlotMachine.new(load("res://data/slot_config.tres"))
	var rules: GameRules = (load("res://data/game_rules.tres") as GameRules).duplicate()
	if not pull:
		rules.bonus_pull_slip = 0
	var g := SlotGame.new(m, rules, RngService.new(seed_value), load("res://data/rush_rules.tres"),
		load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	var r := {
		"spins": 0, "flag_spins": 0, "flag_won": 0,
		"fate": 0, "fate_flag": 0, "fate_won": 0, "fate_carry": 0,
		"fate_tier": {}, "won_grades_old": [0, 0, 0, 0], "won_grades_new": [0, 0, 0, 0],
		"known_flag_spins": 0, "known_won": 0,
	}
	var spin := {"confirm": false, "fate": {}, "prompt": false}
	g.announce_cue.connect(func(c: Dictionary) -> void:
		if c.kind == &"confirm":
			spin.confirm = true)
	g.fate_intervention.connect(func(f: Dictionary) -> void: spin.fate = f)
	g.aim_prompt.connect(func(_i: Dictionary) -> void: spin.prompt = true)
	var dists := {}
	g.reel_aimed.connect(func(a: Dictionary) -> void: dists[a.reel] = int(a.stop_distance_mk))
	var result := [{}]
	g.turn_resolved.connect(func(res: Dictionary) -> void: result[0] = res)
	var guess := 0
	const GUESSES: Array[StringName] = [&"seven", &"bar", &"rainbow_seven"]
	var t := 0
	for i in spins:
		g.battle.enemy_hp = 1000000
		g.battle.player_hp = g.battle.player_max_hp
		spin.confirm = false
		spin.fate = {}
		spin.prompt = false
		dists.clear()
		if not g.can_play():
			g.start_battle()
		if not m.lever_on(t):
			t += 1000000
			continue
		var flag := g.bonus_flag
		t += 800000
		for reel in [0, 1, 2]:
			t += _rng.randi_range(100000, 700000)
			var target: StringName = &""
			var row := 0
			var fate_reel: bool = not spin.fate.is_empty() and reel == int(spin.fate.reel)
			match recog:
				&"omniscient":
					if flag != &"" and (spin.confirm or spin.prompt or not spin.fate.is_empty()):
						target = flag
				&"human":
					if fate_reel:
						target = spin.fate.symbol
					elif spin.confirm or spin.prompt:
						target = GUESSES[guess % GUESSES.size()]
			if fate_reel and target != &"":
				row = int(spin.fate.get("row", 0))
			var tt := _aim_time(g, reel, t, target, error, row, aim == &"early") if target != &"" else t
			m.stop_reel(reel, tt)
			t = tt
		t += 3000000
		m.advance(t)
		t += 200000
		var res: Dictionary = result[0]
		r.spins += 1
		var won: bool = res.get("bonus", &"") != &""
		if recog == &"human" and (spin.confirm or spin.prompt):
			guess = 0 if won else guess + 1
		if flag != &"":
			r.flag_spins += 1
			if won:
				r.flag_won += 1
			if spin.confirm or spin.prompt:
				r.known_flag_spins += 1
				if won:
					r.known_won += 1
		if won:
			var worst_old := 0
			var worst_new := 0
			for reel in dists:
				worst_old = maxi(worst_old, _grade(dists[reel], OLD_WINDOWS))
				worst_new = maxi(worst_new, _grade(dists[reel], NEW_WINDOWS))
			r.won_grades_old[worst_old] += 1
			r.won_grades_new[worst_new] += 1
		if not spin.fate.is_empty():
			r.fate += 1
			r.fate_tier[spin.fate.tier] = int(r.fate_tier.get(spin.fate.tier, 0)) + 1
			if flag == spin.fate.symbol:
				r.fate_flag += 1
				if won:
					r.fate_won += 1
				elif g.bonus_flag == flag:
					r.fate_carry += 1
	return r


## symbol が段 row（ライン上の段。止める位置 = 絵柄のコマ + row）に来るように押す時刻（±error mk のぶれ）。見つからなければ t0。
func _aim_time(g: SlotGame, reel: int, t0: int, symbol: StringName, error: int, row: int = 0, early: bool = false) -> int:
	var model := g.machine.reels[reel]
	var strip: ReelStrip = g.machine.config.strips[reel]
	var span := strip.length() * ReelModel.MK
	var err := _rng.randi_range(-error, error)
	if early:
		err -= error   # 0〜2×誤差 手前
	for k in 3000:
		var t := t0 + k * 1000
		var pos := model.pos_mk_at(t)
		for idx in strip.length():
			if strip.symbols[idx] == symbol:
				var d := posmod((idx + row) * ReelModel.MK - pos + err, span)
				if d <= 30:
					return t
	return t0

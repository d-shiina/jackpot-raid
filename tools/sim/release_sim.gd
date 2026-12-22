extends SceneTree
## 目押し・魔力ゲージ・運命解放のシミュレーション。ゲーム本体の SlotGame をそのまま回す。人間の実測ではない。
## 使い方: godot --headless --path . -s tools/sim/release_sim.gd -- [回転数] [出力先.json] [担当番号/分割数 例 0/4]
## まとめは python3 tools/sim/release_report.py（docs/reports/RELEASE_REPORT.md）。
##
## 打ち手（押す時刻のぶれは正規分布。σ はミリ秒。すべて想定）:
##   random   : 適当な時刻に押す
##   beginner : 剣を狙う。σ 45ms。絵柄がラインに重なる瞬間を狙う
##   middle   : 剣を狙う。σ 22ms。同上
##   advanced_center : 剣を狙う。σ 11ms。同上（PERFECT の幅が手前側だけなのを知らない）
##   advanced : 剣を狙う。σ 11ms。ラインの少し手前（PERFECT の幅の真ん中）を狙う
##   optimal  : 誤差 0。リール制御の滑りまで知っていて、滑らない位置から選ぶ（理論上の上限）
## 確定告知・「狙え！」を見たらボーナス絵柄を推測して狙う（random 以外）。魔力が最大になったらすぐ発動する。
## 進め方: battle = 1 戦 15 回転（RUSH 中なら終わるまで）で魔力が消える。endless = 戦闘が終わらない。
## 条件: off = 運命解放なし、それ以外は FateReleaseRules.profile。_add は目押し倍率に増加分を足す重ね方。
##       _press / _target は魔力の条件（FateReleaseRules.perfect_basis）。無印は画面の判定（grade）。

const PLAYERS := [&"random", &"beginner", &"middle", &"advanced_center", &"advanced", &"optimal"]
const SIGMA := {&"beginner": 45.0, &"middle": 22.0, &"advanced_center": 11.0, &"advanced": 11.0}
const ARMS := [["off", "battle"], ["three_spins", "battle"], ["one_spin", "battle"], ["three_spins", "endless"], ["three_spins_press", "endless"],
	["three_spins_target", "battle"], ["one_spin_target", "battle"], ["three_spins_add_target", "battle"], ["three_spins_target", "endless"]]
const BATTLE_SPINS := 15
const GUESSES: Array[StringName] = [&"seven", &"bar", &"rainbow_seven"]

var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var spins := int(args[0]) if args.size() > 0 else 20000
	var out_path: String = args[1] if args.size() > 1 else "/tmp/release_sim.json"
	var part := PackedStringArray((args[2] if args.size() > 2 else "0/1").split("/"))
	var results := []
	var i := 0
	for p: StringName in PLAYERS:
		for arm: Array in ARMS:
			if i % int(part[1]) == int(part[0]):
				# 同じ打ち手の条件どうしは同じ種（内部抽選の列をそろえて差を見やすくする）
				var r := _run(p, arm[0], arm[1], spins, 9000 + PLAYERS.find(p))
				r.merge({"player": p, "arm": arm[0], "mode": arm[1]})
				results.append(r)
			i += 1
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(results))
	f.close()
	quit()


func _run(player: StringName, arm: String, mode: String, spins: int, seed_value: int) -> Dictionary:
	_rng.seed = seed_value
	var m := SlotMachine.new(load("res://data/slot_config.tres"))
	var g := SlotGame.new(m, load("res://data/game_rules.tres"), RngService.new(seed_value), load("res://data/rush_rules.tres"),
		load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	var rr: FateReleaseRules = (load("res://data/fate_release.tres") as FateReleaseRules).duplicate()
	rr.perfect_basis = &"grade"
	if arm.contains("_add"):
		rr.combine = &"add"
	if arm.ends_with("_press"):
		rr.perfect_basis = &"press"
	if arm.ends_with("_target"):
		rr.perfect_basis = &"target"
	rr.profile = &"one_spin" if arm.begins_with("one_spin") else &"three_spins"
	g.gauge.rules = rr
	var r := {"spins": 0, "reel_perfect": [0, 0, 0], "reel_slip0": [0, 0, 0], "all_perfect": 0, "aimed": 0, "aim_center": 0, "aim_line": 0,
		"battles": 0, "releases": 0, "release_battles": 0, "fills": 0, "fill_spins": 0, "damage": 0, "block": 0, "heal": 0,
		"normal_spins": 0, "normal_damage": 0, "rush_count": 0, "rush_spins": 0, "rush_chain": 0, "released_spins": 0, "released_all_perfect": 0,
		"battle_damage_sq": 0.0, "battle_damage": 0}
	var aims := {}
	var cue := {"on": false}
	var got := [{}]
	g.reel_aimed.connect(func(a: Dictionary) -> void: aims[a.reel] = a)
	g.announce_cue.connect(func(c: Dictionary) -> void:
		if c.kind == &"confirm":
			cue.on = true)
	g.aim_prompt.connect(func(_i: Dictionary) -> void: cue.on = true)
	g.turn_resolved.connect(func(res: Dictionary) -> void: got[0] = res)
	var t := 0
	var guess := 0
	var in_battle := 0
	var released_here := false
	var since_empty := 0
	var in_rush := false
	var last_chain := 0
	var battle_dmg := 0
	while r.spins < spins:
		g.battle.enemy_hp = 1000000
		g.battle.player_max_hp = 1000000
		g.battle.player_hp = 500000
		if mode == "battle" and in_battle >= BATTLE_SPINS and not g.rush.is_active():
			r.battles += 1
			r.release_battles += 1 if released_here else 0
			released_here = false
			r.battle_damage += battle_dmg
			r.battle_damage_sq += float(battle_dmg) * battle_dmg
			battle_dmg = 0
			in_battle = 0
			since_empty = 0
			g.start_battle()
			continue
		if arm != "off" and g.release_fate():
			r.releases += 1
			released_here = true
		cue.on = false
		g.aim_target = &"sword"   # マーキング。random も剣に付けたまま適当に押す
		aims.clear()
		if not m.lever_on(t):
			t += 100000
			continue
		t += 800000
		var target: StringName = &"sword"
		for reel in 3:
			t += _rng.randi_range(200000, 500000)
			target = GUESSES[guess % 3] if cue.on else &"sword"
			t = maxi(t, _press(g, player, reel, t, target))
			m.stop_reel(reel, t)
		t += 1500000
		m.advance(t)
		t += 200000
		var res: Dictionary = got[0]
		r.spins += 1
		in_battle += 0 if res.rush_spin else 1
		if cue.on:
			guess = 0 if res.bonus != &"" else guess + 1
		for reel in 3:
			if int(aims[reel].grade) == 0:
				r.reel_perfect[reel] += 1
			if int(aims[reel].slip) == 0:
				r.reel_slip0[reel] += 1
		if res.all_perfect:
			r.all_perfect += 1
		if not cue.on:
			# 狙った絵柄（剣）がすべて中段で止まった割合と、剣の役がどこかのラインに揃った割合
			r.aimed += 1
			var center := true
			for reel in 3:
				center = center and m.config.strips[reel].symbol_at(m.reels[reel].stopped_index()) == &"sword"
			r.aim_center += 1 if center else 0
			for w: Dictionary in res.wins:
				if w.symbol == &"sword":
					r.aim_line += 1
					break
		if res.released:
			r.released_spins += 1
			r.released_all_perfect += 1 if res.all_perfect else 0
		else:
			since_empty += 1
			if res.mana.became_full:
				r.fills += 1
				r.fill_spins += since_empty
				since_empty = 0
		var dmg := 0
		for e: Dictionary in res.player_events:
			match e.type:
				&"damage_enemy":
					dmg += int(e.amount)
				&"block":
					r.block += int(e.amount)
				&"heal":
					r.heal += int(e.amount)
		r.damage += dmg
		if not res.rush_spin:
			r.normal_spins += 1
			r.normal_damage += dmg
			battle_dmg += dmg
		else:
			r.rush_spins += 1
		var now_rush: bool = g.rush.is_active()
		if now_rush:
			last_chain = g.rush.state.chain
		if now_rush and not in_rush:
			r.rush_count += 1
		if in_rush and not now_rush:
			r.rush_chain += last_chain
		in_rush = now_rush
	return r


## 押す時刻。
func _press(g: SlotGame, player: StringName, reel: int, t0: int, target: StringName) -> int:
	if player == &"random":
		return t0
	var model := g.machine.reels[reel]
	var strip: ReelStrip = g.machine.config.strips[reel]
	var span := strip.length() * ReelModel.MK
	var speed := model.cruise_speed()
	# ぶれと反応のぶん、t0 より十分あとの通過を狙う
	var from := t0 + 100000
	var pos := model.pos_mk_at(from)
	if player == &"optimal":
		var best := 0
		var best_score := -1
		for b in strip.length():
			var slip := ReelControl.choose_slip(g.machine.config, g.rules, g._stopped, reel, b, g.bonus_flag)
			var sym := strip.symbol_at(b + slip)
			var score := (4 - slip) * 10 + (5 if sym == target else 0)
			if g.bonus_flag != &"" and sym == g.bonus_flag:
				score += 1000
			if score > best_score:
				best_score = score
				best = b
		return from + posmod(best * ReelModel.MK - 250 - pos, span) * 1000000 / speed
	var wait := span
	for i in strip.length():
		if strip.symbols[i] == target:
			wait = mini(wait, posmod(i * ReelModel.MK - pos, span))
	var at := from + wait * 1000000 / speed
	if player == &"advanced":
		at -= g.rules.aim_window_mk[0] / 2 * 1000000 / speed
	return maxi(at + int(_rng.randfn(0.0, SIGMA[player]) * 1000.0), t0)

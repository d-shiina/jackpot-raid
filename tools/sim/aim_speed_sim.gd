extends SceneTree
## リールの速さ × 判定の幅 × 打ち手のばらつきの試算。ゲーム本体の SlotGame をそのまま回す。人間の実測ではない。
## 使い方: godot --headless --path . -s tools/sim/aim_speed_sim.gd -- [条件ごとの回転数] [出力先.json] [担当番号/分割数 例 0/4]
## まとめは python3 tools/sim/aim_speed_report.py（docs/reports/AIM_SPEED_REPORT.md）。
##
## 打ち手の仮定（すべて想定）:
##   random : 剣に刻印したまま、適当な時刻に押す
##   s70 / s45 / s25 / s12 : 刻印した剣の中心を狙い、押す時刻が σ = 70 / 45 / 25 / 12 ミリ秒の正規分布でぶれる。かたよりは 0
## random 以外は、確定告知・「狙え！」を見たらボーナス絵柄に刻印し直して狙う。告知がなくても、左リールの中段にボーナス絵柄が引き込まれたら、
## 残りの 2 本はそれを狙う（追いかけ。刻印は替えられないので、この回転は評価の集計から外す）。追いかけないと、告知のない成立がいつまでも残る。
## σ は速さによらず同じとした。実際には、速いほど見えにくくなって σ も増えるはずなので、速さの差はここに出る数字より大きくなりうる。
## 役どころ: none = キャラクターの性能なし（魔力は運命解放に使う）、explorer / mage = 剣士 / 魔法使い（魔力は必殺技に使う）。
##   built = 性能なしで、各リールの剣を 3 枚まとめて並べたもの（縦役を狙う構築の例。まとまりの中央を狙う）。初期リールには縦に 3 つ並ぶ絵柄が無く、縦役は起きない。
## 敵は GameRules の標準の敵 1 体。倒すまでを 1 戦とし、プレイヤーは倒れない。

const SPEEDS := [14, 18, 22, 28]
const PLAYERS := [&"random", &"s70", &"s45", &"s25", &"s12"]
const HEROES := [&"none", &"explorer", &"mage", &"built"]
const GUESSES: Array[StringName] = [&"seven", &"bar", &"rainbow_seven"]
## 次の停止へ目を移して狙い始めるまでの時間（マイクロ秒）。毎回ばらつかせる。一定にすると、いつも同じコマを狙うことになり、
## 速さによっては成立中のボーナスに永遠に届かない回り方にはまる。
const LOOK_MIN := 100000
const LOOK_MAX := 600000

var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var spins := int(args[0]) if args.size() > 0 else 3000
	var out_path: String = args[1] if args.size() > 1 else "/tmp/aim_speed.json"
	var part := (args[2] if args.size() > 2 else "0/1").split("/")
	var results := []
	var i := 0
	for hero: StringName in HEROES:
		for p: StringName in PLAYERS:
			for relaxed: bool in [false, true]:
				for speed: int in SPEEDS:
					if i % int(part[1]) == int(part[0]):
						# 同じ役どころ・打ち手の条件どうしは同じ種（内部抽選の列をそろえる）
						var r := _run(hero, p, speed, relaxed, spins, 500 + HEROES.find(hero) * 10 + PLAYERS.find(p))
						r.merge({"hero": hero, "player": p, "speed": speed, "relaxed": relaxed})
						results.append(r)
					i += 1
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(results))
	f.close()
	quit()


func _run(hero: StringName, player: StringName, speed: int, relaxed: bool, spins: int, seed_value: int) -> Dictionary:
	_rng.seed = seed_value
	var m := SlotMachine.new(load("res://data/slot_config.tres"))
	m.base_koma_per_sec = speed
	var g := SlotGame.new(m, load("res://data/game_rules.tres"), RngService.new(seed_value), load("res://data/rush_rules.tres"),
		load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	if hero == &"built":
		g.common_config = _gather(m.config)
		g.set_character(null)
	elif hero != &"none":
		g.set_character(CharacterKit.load_id(hero))
	g.start_run()
	g.aim_window_percent = 150 if relaxed else 100
	var r := {"spins": 0, "normal_spins": 0, "grades": [0, 0, 0, 0], "stop_grades": [0, 0, 0, 0], "all_perfect": 0, "judged_spins": 0, "role_spins": 0, "wins": 0,
		"vertical_spins": 0, "verticals": 0, "perfect_verticals": 0, "formation_spins": 0, "has_resonance": false,
		"mana": 0, "ability_mana": 0, "releases": 0, "ultimates": 0, "battles": 0, "turns": 0, "reel_usec": 0,
		"rush_enter": 0, "rush_spin_end": 0, "rush_end": 0, "bonuses": 0, "damage": 0}
	var cue := {"on": false}
	var got := [{}]
	var aims := []
	g.reel_aimed.connect(func(a: Dictionary) -> void: aims.append(a))
	g.announce_cue.connect(func(c: Dictionary) -> void:
		if c.kind == &"confirm":
			cue.on = true)
	g.aim_prompt.connect(func(_i: Dictionary) -> void: cue.on = true)
	g.turn_resolved.connect(func(res: Dictionary) -> void: got[0] = res)
	g.rush_event.connect(func(e: Dictionary) -> void:
		if r.has(String(e.type)):
			r[String(e.type)] += 1)
	var t := 0
	var guess := 0
	while r.spins < spins or g.battle.outcome == Battle.Outcome.ONGOING and r.spins < spins * 2:
		if g.battle.outcome != Battle.Outcome.ONGOING:
			r.battles += 1
			r.turns += g.battle.turn
			r.damage += int(g.battle_log.dealt)
			g.start_battle()
		g.battle.player_max_hp = 1000000
		g.battle.player_hp = 1000000
		if hero == &"none" or hero == &"built":
			r.releases += 1 if g.release_fate() else 0
		else:
			r.ultimates += 1 if g.use_ultimate() else 0
		cue.on = false
		g.aim_target = &"sword"
		if not m.lever_on(t):
			t += 100000
			continue
		var start := t
		var chase := &""
		aims.clear()
		t += 800000
		for reel in 3:
			var target: StringName = chase if chase != &"" else (GUESSES[guess % 3] if cue.on else &"sword")
			if reel == 0:
				g.aim_target = target
			t = maxi(t, _press(g, player, reel, t + _rng.randi_range(LOOK_MIN, LOOK_MAX), target))
			m.stop_reel(reel, t)
			if reel == 0 and player != &"random":
				var middle := m.config.strips[0].symbol_at(int(g._stopped[0]))
				if middle != target and GUESSES.has(middle):
					chase = middle
		r.reel_usec += t - start
		t += 1500000
		m.advance(t)
		t += 200000
		var res: Dictionary = got[0]
		r.spins += 1
		r.normal_spins += 0 if res.rush_spin else 1
		if cue.on:
			guess = 0 if res.bonus != &"" else guess + 1
		r.bonuses += 1 if res.bonus != &"" else 0
		if chase == &"":
			r.judged_spins += 1
			r.all_perfect += 1 if res.all_perfect else 0
			for a: Dictionary in aims:
				r.grades[a.grade] += 1
				r.stop_grades[a.stop_grade] += 1
		var normal := 0
		for w: Dictionary in res.wins:
			normal += 0 if g.rules.is_bonus(w.symbol) else 1
		r.role_spins += 1 if normal > 0 else 0
		r.wins += normal
		r.mana += int(res.mana.gained)
		r.ability_mana += int(res.ability.get("mana", 0))
		if res.has("resonance"):
			r.has_resonance = true
			r.vertical_spins += 1 if not res.resonance.verticals.is_empty() else 0
			r.verticals += res.resonance.verticals.size()
			for v: Dictionary in res.resonance.verticals:
				r.perfect_verticals += 1 if v.perfect else 0
			r.formation_spins += 1 if not res.resonance.formations.is_empty() else 0
	return r


## 各リールの剣を 3 枚だけ 1 か所にまとめた配列。枚数は変えない。
func _gather(config: SlotConfig) -> SlotConfig:
	var out: SlotConfig = config.duplicate()
	var strips: Array[ReelStrip] = []
	for s in config.strips:
		var line := Array(s.symbols)
		var moved := 0
		while moved < 3 and line.has(&"sword"):
			line.erase(&"sword")
			moved += 1
		for k in moved:
			line.insert(line.find(&"shield"), &"sword")
		var n: ReelStrip = s.duplicate()
		n.symbols = Array(line, TYPE_STRING_NAME, &"", null) as Array[StringName]   # 元の配列（共有されている）には書かない
		strips.append(n)
	out.strips = strips
	return out


## 押す時刻。from より後で最初に target が判定ラインへ来る瞬間に、ぶれを足す。
func _press(g: SlotGame, player: StringName, reel: int, from: int, target: StringName) -> int:
	if player == &"random":
		return from + _rng.randi_range(0, 1500000)
	var model := g.machine.reels[reel]
	var strip: ReelStrip = g.machine.config.strips[reel]
	var span := strip.length() * ReelModel.MK
	var pos := model.pos_mk_at(from)
	var wait := span
	for i in strip.length():
		# 3 枚並んでいるときは、その中央だけを狙う
		var beside := strip.symbol_at(i - 1) == target or strip.symbol_at(i + 1) == target
		if strip.symbols[i] == target and (not beside or strip.symbol_at(i - 1) == strip.symbol_at(i + 1)):
			wait = mini(wait, posmod(i * ReelModel.MK - pos, span))
	var sigma := float(String(player).trim_prefix("s")) * 1000.0
	return maxi(from + wait * 1000000 / model.cruise_speed() + int(_rng.randfn(0.0, sigma)), from - LOOK_MIN)

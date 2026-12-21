extends SceneTree
## 戦闘のバランスを数字で見るための試算（表示なし）。適当なタイミングで止める打ち手で多数回戦わせる。
## 使い方: godot --headless --path . -s tools/sim/sim_battle.gd -- [戦闘回数] [1 ターンのスピン数...]
## 打ち手は「狙わずに止める」だけなので、目押しの上手い人よりは弱い側の数字になる。


var _override := {}


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var battles := int(args[0]) if args.size() > 0 else 2000
	var variants: Array[int] = []
	for i in range(1, args.size()):
		if args[i].contains("="):
			# 試しに変える値: hp=260（敵の HP）、intents=12,16,20,26（敵の行動の値）
			var kv := args[i].split("=")
			_override[kv[0]] = kv[1]
		else:
			variants.append(int(args[i]))
	if variants.is_empty():
		variants = [1, 3]
	for spins in variants:
		_run(battles, spins)
	quit(0)


func _run(battles: int, spins_per_turn: int) -> void:
	var base_rules: GameRules = load("res://data/game_rules.tres")
	var rules: GameRules = base_rules.duplicate()
	rules.spins_per_turn = spins_per_turn
	if _override.has("hp"):
		rules.enemy_max_hp = int(_override.hp)
	if _override.has("intents"):
		var vals := PackedInt32Array()
		for v: String in String(_override.intents).split(","):
			vals.append(int(v))
		rules.enemy_intent_values = vals
	var config: SlotConfig = load("res://data/slot_config.tres")
	var wins := 0
	var turns_sum := 0
	var spins_sum := 0
	var dmg_sum := 0
	var block_sum := 0
	var heal_sum := 0
	var taken_sum := 0
	var jackpots := 0
	var player_turns := 0
	var st := {"dmg": 0, "block": 0, "heal": 0, "taken": 0, "jackpots": 0, "turns": 0}
	var timing := RandomNumberGenerator.new()
	timing.seed = 20261221
	for n in battles:
		var m := SlotMachine.new(config)
		var g := SlotGame.new(m, rules, RngService.new(1000 + n))
		m.slip_provider = g.provide_slip
		g.turn_resolved.connect(_on_spin.bind(st))
		g.enemy_turn_resolved.connect(_on_enemy.bind(st))
		var t := 0
		var guard := 0
		while g.battle.outcome == Battle.Outcome.ONGOING and guard < 2000:
			guard += 1
			if not g.can_play():
				break
			m.lever_on(t)
			t += 800000 + timing.randi_range(0, 400000)
			for reel in [0, 1, 2]:
				m.stop_reel(reel, t)
				t += 150000 + timing.randi_range(0, 250000)
			t += 500000
			m.advance(t)
		if g.battle.outcome == Battle.Outcome.WIN:
			wins += 1
		turns_sum += g.battle.turn
		spins_sum += g.battle.spin_count
	dmg_sum = st.dmg
	block_sum = st.block
	heal_sum = st.heal
	taken_sum = st.taken
	jackpots = st.jackpots
	player_turns = st.turns
	var pt := maxf(player_turns, 1.0)
	print("--- 1 ターン %d スピン / %d 戦 ---" % [spins_per_turn, battles])
	print("撃破率 %.1f%%　平均ターン %.1f　平均スピン %.1f" % [100.0 * wins / battles, float(turns_sum) / battles, float(spins_sum) / battles])
	print("1 ターンあたり: 与ダメージ %.1f　防御値 %.1f　回復 %.1f　被ダメージ %.1f" % [dmg_sum / pt, block_sum / pt, heal_sum / pt, taken_sum / pt])
	print("赤7 成立 1 / %.1f スピン" % [float(spins_sum) / maxf(jackpots, 1.0)])


func _on_spin(res: Dictionary, st: Dictionary) -> void:
	if res.jackpot:
		st.jackpots += 1
	for e: Dictionary in res.player_events:
		match e.type:
			&"damage_enemy":
				st.dmg += e.amount
			&"block":
				st.block += e.amount
			&"heal":
				st.heal += e.amount


func _on_enemy(events: Array, st: Dictionary) -> void:
	st.turns += 1
	for e: Dictionary in events:
		if e.type == &"damage_player":
			st.taken += e.amount

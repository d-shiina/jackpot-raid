extends SceneTree
## ラン全体のシミュレーション（敵の数値・報酬の調整用）。ゲーム本体の SlotGame と RunState をそのまま動かす。
## 使い方: godot --headless --path . -s tools/sim/run_sim.gd -- [ラン数] [出力先.json] [打ち手 random|casual|skilled|aim0〜aim100] [シードの始まり]
## 6 つ目に explorer / mage を付けると、そのキャラクターで遊ぶ（省くと共通の性能）。狙う役は剣士が剣、魔法使いは宝石 → 雷。必殺技は魔力が足りしだい使う（運命解放は使わない）。
## 5 つ目に party2〜party4 を付けると、仲間（コンピューター）と戦う。まとめは python3 tools/sim/run_report.py（docs/reports/RUN_SIM_REPORT.md）。
##
## 打ち手（すべて暫定の想定。人間の実測ではない）:
##   random  : 狙わずに適当な時刻に押す。防御回転は使わない。道は最初の候補、報酬は先頭。
##   casual  : 剣（被ダメージが大きそうなら盾）を中段に早めに狙う（誤差 ±1000mk）。確定告知・「狙え！」を見たら
##             ボーナス絵柄を推測して狙う（赤 7 → BAR → 虹 7）。大技・大ダメージの予告で防御回転。道・報酬は単純な好み。
##   skilled : casual と同じ考え方で誤差 ±500mk。
##   s70 / s45 / s25 / s12 : 考え方は casual と同じで、刻印した絵柄の中心を狙い、押す時刻が σ ミリ秒の正規分布でぶれる（かたより 0。aim_speed_sim.gd と同じ仮定）。
##             casual / skilled は揃いやすいように必ず早めに押すが、こちらは PERFECT を狙う人に近い。腕前の差はこちらで比べる。
##   aim0〜aim100 : 考え方は casual と同じで、リールごとに その割合（%）だけ正確に（誤差 ±150mk）狙い、外れたら適当な時刻に押す。

var _rng := RandomNumberGenerator.new()
## 0 以外なら打ち手の誤差（mk）をこの値にする（測定用）。
var ERR := 0
## aim0〜aim100 の割合（-1 なら使わない）。
var AIM := -1
## s70 などの、押す時刻のぶれ（ミリ秒、0 なら使わない）。
var SIGMA := 0
## いっしょに戦う人数。
var PARTY := 1
## 遊ぶキャラクター。
var HERO: StringName = &""
## 狙う絵柄（ターンの回転ごとに順に使う）。
var FIT := false
var FAVORS: Array[StringName] = [&"sword"]
## 引数に hunt を付けると、縦役（共鳴）を育てる打ち手: 改造はすべて得意な絵柄を並べるために使い、並んだ場所のまん中を狙って押す。
var HUNT := false
## off を付けると、縦役・複合役・レア改造が入る前と同じ決まりで回す（比較用）。
var OFF := false
## wild を付けると、ワイルドが出たら必ず取り（店でも買う）、続くように置く打ち手（ワイルド特化の比較用）。
var WILD := false
## tactic を付けると、3 スピンの組み合わせの案内（TurnRules.guide）に従って次の役を狙う。
var TACTIC := false
## events を付けると、道を選ぶとき出来事を優先する（比較用）。
var EVENTS := false
## noevolve を付けると、図柄の進化を選ばない（比較用）。
var NO_EVOLVE := false
## build=剣の系譜の id などを付けると、その進化を最優先で選ぶ（系譜ごとの比較用。例 build=chase_blade）。
var BUILD: StringName = &""
var GEAR_IDS: PackedStringArray = []
var SET: StringName = &""
var NO_STYLE := false
## bring=シリーズ:数 で、その数だけ部位を持ち込んで始める（強化なし。1 = 筐体、2 = ＋起動核、3〜5 = ＋ボタン）。持ち込める数の比較用。
## noset を付けると、シリーズの 2・3・5 部位の効果を切る（装備そのものの値だけを見る）。
var BRING := PackedStringArray()
var NO_SET := false
## nostat は逆に、装備そのものの値を切る。wear= は _wear_ids。staged=0/1・manual=0/1・growth=act/wins/none・levels=0,1,3・quick=0/1 は新旧の決まりの切り替え。
var NO_STAT := false
## place=even / cluster / hand で、足す絵柄の置き方と整備所の使い方を変える（省くと以前と同じ、適当なリールの先頭近く）。
## hand は、縦役がいちばん増える場所を全部の場所から選ぶ（手で突き詰める人の代わり）。
## noarrange を付けると、整備所の並べ替えを使わない。
## buy を付けると、店で得意な絵柄・特殊絵柄・進化も買う（報酬の作り直しの前後を同じ打ち手で比べるため）。
var PLACE: StringName = &""
var BUY := false
## 選ぶことの重さを測る比較用: mono（ずっと得意な絵柄だけを狙い、守らない）、shuffle（毎回てきとうな絵柄を狙う）、
## boost=rand（通常戦の強化を乱数で選ぶ）、path=rand（道を乱数で選ぶ）。
var MONO := false
var SHUFFLE := false
var BOOST_RAND := false
var PATH_RAND := false
var BOOST_NONE := false   # boost=none: 通常戦の強化を受け取らない（報酬そのものの重さを測る）
## chase を付けると、装備のシリーズと覚醒を最優先で追う打ち手になる（覚醒にどこまで届くかの上限を見る）。
## awaken=1〜3 は覚醒に要る強化段階、cells=N は「絵柄を強化」の対象コマ数、
## ehp=N / eatk=N はすべての敵の HP と攻撃（%）、
## depth=N はランの深度、wager=swift / clean は張れるだけその賭け札を張る（wager=swift:2 で条件の値も変える）。
var CHASE := false
## win=120 などで PERFECT の幅（%）、chain で連続 PERFECT のあいだ次の幅を広げる設定にする（D-136 の比較用）。
var CHAIN := false
## fate=first（魔力がたまりしだい運命解放。必殺技は使わない）/ mix（必殺技の必要量が運命解放以上なら運命解放）で、運命解放を使う打ち手になる。
## fcost=N / fpow=N は、運命解放に要る魔力と効果（%）を変える（比較用）。
var FATE: StringName = &""
var OVER := {}
var _tally: Dictionary = {}
var _kit: CharacterKit
var _catalog := ReelCatalog.load_default()
## この戦闘の集計（_fight が作り、_run_once が記録する）。
var _stat: Dictionary = {}
const SHORT := {"7": "seven", "R": "rainbow_seven", "B": "bar", "W": "wild", "剣": "sword", "盾": "shield", "雷": "bolt", "宝": "gem", "心": "heart", "髑": "skull"}
const GUESSES: Array[StringName] = [&"seven", &"bar", &"rainbow_seven"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var runs := int(args[0]) if args.size() > 0 else 100
	var out_path: String = args[1] if args.size() > 1 else "/tmp/run_sim.json"
	var profile: StringName = StringName(args[2]) if args.size() > 2 else &"casual"
	var seed0 := int(args[3]) if args.size() > 3 else 1
	PARTY = int(args[4].trim_prefix("party")) if args.size() > 4 else 1
	HERO = StringName(args[5]) if args.size() > 5 else &""
	if HERO == &"mage":
		FAVORS = [&"gem", &"bolt", &"bolt"]
	if String(profile).begins_with("aim"):
		AIM = int(String(profile).trim_prefix("aim"))
		ERR = 150
	if String(profile).trim_prefix("s").is_valid_int():
		SIGMA = int(String(profile).trim_prefix("s"))
	HUNT = args.has("hunt")
	OFF = args.has("off")
	WILD = args.has("wild")
	TACTIC = args.has("tactic")
	EVENTS = args.has("events")
	NO_EVOLVE = args.has("noevolve")
	NO_STYLE = args.has("nostyle")
	NO_SET = args.has("noset")
	NO_STAT = args.has("nostat")
	BUY = args.has("buy")
	MONO = args.has("mono")
	SHUFFLE = args.has("shuffle")
	BOOST_RAND = args.has("boost=rand")
	CHASE = args.has("chase")
	CHAIN = args.has("chain")
	OVER = {}
	for a in args:
		if a.begins_with("fate="):
			FATE = StringName(a.trim_prefix("fate="))
		for k: String in ["awaken", "cells", "depth", "wager", "fcost", "fpow", "ehp", "eatk", "wear", "staged", "manual", "growth", "quick", "levels", "gold", "elite", "boss", "win"]:
			if a.begins_with(k + "="):
				OVER[k] = a.trim_prefix(k + "=")
	for a in args:
		if a.begins_with("p."):
			OVER[a.get_slice("=", 0)] = a.get_slice("=", 1)
		if a == "aim=fit":   # 回し方と真覚醒に合わせて、回転ごとに狙いを変える
			FIT = true
			continue
		if a.begins_with("aim="):   # 回転ごとに狙う役を順に指定（例 aim=bolt,bolt,sword）
			FAVORS = []
			for x in a.trim_prefix("aim=").split(","):
				FAVORS.append(StringName(x))
	for a in args:
		if a.begins_with("strips="):   # 初期リールを差し替える（配列の比較用。文字は tools/data/gen_characters.py と同じ。例 strips=7剣盾…/7…/7…）
			_kit = CharacterKit.load_id(HERO)   # 持っていないと、差し替えたものが捨てられる
			var parts := a.trim_prefix("strips=").split("/")
			for i in 3:
				var syms: Array[StringName] = []
				for c in parts[i]:
					syms.append(StringName(SHORT[c]))
				_kit.strips[i].symbols = syms
	BOOST_NONE = args.has("boost=none")
	PATH_RAND = args.has("path=rand")
	for a in args:
		if a.begins_with("gear="):   # 武器か心得を選んで回る（比較用。例 gear=twin_fang,closing）
			GEAR_IDS = a.trim_prefix("gear=").split(",")
		if a.begins_with("place="):
			PLACE = StringName(a.trim_prefix("place="))
		if a.begins_with("set="):   # 5 部位をそろえて始める（真覚醒の比較用。例 set=blood_pact、nostyle で以前の倍率だけの覚醒）
			SET = StringName(a.trim_prefix("set="))
		if a.begins_with("bring="):
			BRING = a.trim_prefix("bring=").split(":")
		if a.begins_with("build="):
			BUILD = StringName(a.trim_prefix("build="))
			var role := _catalog.role_of(BUILD)
			var fav: Array[StringName] = [role]
			if SpinAction.is_support(role):
				fav.append(FAVORS[-1])
			FAVORS = fav
	var results := []
	var started := Time.get_ticks_msec()
	for i in runs:
		results.append(_run_once(profile, seed0 + i))
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"profile": String(profile) + ("" if PARTY == 1 else " party%d" % PARTY), "character": String(HERO), "runs": results}))
	f.close()
	print("done %s %d runs %.1fs" % [profile, runs, (Time.get_ticks_msec() - started) / 1000.0])
	quit()


## 回し方の計器を見て狙う役を決める（人が画面を見て考えることの、簡単なまね）。
func _fit(g: SlotGame) -> StringName:
	var art := g.hero.art
	var main: StringName = FAVORS[-1]
	var order: Array[StringName] = [main, &"sword", &"bolt", &"gem", &"shield", &"heart"]
	if art.n("per_new") > 0 or art.n("volley") > 0:   # 巡星剣・星弾斉射: まだ出していない役
		for r in order:
			if not art.seen.has(r):
				return r
	if art.n("fuse") > 0:   # 星界融合: まだ入れていない材料
		for r in order:
			if not art.pot.has(r):
				return r
	if art.n("special") > 0 and art.loaded == &"" and g.spins_left > 0 and art.value * 2 < art.n("cap"):   # 雑食装填: 弾が減ったら宝石で装填
		return &"gem"
	return main


## 進化した絵柄のコマの数 { 絵柄: 数 }。
func _evolved(g: SlotGame) -> Dictionary:
	var out := {}
	for reel in g.build.reels:
		for c: ReelCell in reel:
			if g.catalog.get_symbol(c.symbol_id).evolves_from != &"":
				out[String(c.symbol_id)] = int(out.get(String(c.symbol_id), 0)) + 1
	return out


## シリーズ SET の部位を、付けられるところへすべて付ける。
func _equip_set(run: RunState) -> void:
	for e: EquipmentData in run.loadout.catalog.items.values():
		if e.set_id != SET:
			continue
		for slot in run.loadout.rules.slots:
			if run.loadout.rules.slot_kind_of(slot) == e.slot_kind:
				run.loadout.equip(run.loadout.add_item(e.id), slot)
	for slot in run.loadout.rules.upgradable_slots:
		run.loadout.upgrades[slot] = run.loadout.rules.max_upgrade
	run._apply_equipment()


## 持ち込み: 同じシリーズを筐体・起動核・ボタンの順に、数だけ付ける。
## p.名前=値 で、シリーズの戦い方の値（BattleRelicData.play）を変える（調整用）。
func _tune_play(run: RunState) -> void:
	for sd: EquipmentSetData in run.loadout.catalog.sets.values():
		for r: BattleRelicData in sd.bonus_effects:
			for k: String in r.play.keys():
				if OVER.has("p." + k) and int(OVER["p." + k]) < 0:
					r.play.erase(k)   # 負の値は、その効果を切る（どれが効いているかを調べる）
				elif OVER.has("p." + k):
					r.play[k] = int(OVER["p." + k])


## 編成: 部位の並び（筐体・起動核・左・中・右）に、シリーズの頭文字か装備の id を / で並べる。
## 例 wear=t/t/t/t/t、wear=t/t/t/b/b、wear=t/t/b/b/sword_button。- は、はじめから持っている装備。
const LETTERS := {"t": &"thunder_legacy", "b": &"blood_pact", "m": &"maw_feast", "o": &"orrery_core"}
func _wear_ids(cat: EquipmentCatalog, r: EquipmentRules) -> Dictionary:
	var out := Collection.starter_loadout(cat, r)
	var parts := String(OVER.get("wear", "")).split("/", false)
	for i in parts.size():
		var slot: StringName = r.upgradable_slots[i]
		for e: EquipmentData in cat.items.values():
			if e.slot_kind == r.slot_kind_of(slot) and (String(e.id) == parts[i] or (LETTERS.has(parts[i]) and e.set_id == LETTERS[parts[i]])):
				out[slot] = e.id
	return out


func _bring(run: RunState) -> void:
	var left := int(BRING[1])
	for kind: StringName in [&"cabinet", &"lever", &"button"]:
		for e: EquipmentData in run.loadout.catalog.items.values():
			if e.set_id != StringName(BRING[0]) or e.slot_kind != kind:
				continue
			for slot in run.loadout.rules.upgradable_slots:
				if left > 0 and run.loadout.rules.slot_kind_of(slot) == kind:
					run.loadout.equip(run.loadout.add_item(e.id, &"brought"), slot)
					left -= 1
	run._apply_equipment()
	run.hp = run.max_hp


func _run_once(profile: StringName, seed_value: int) -> Dictionary:
	_rng.seed = seed_value * 7919
	_tally = {"adds": 0, "upgrades": 0, "evolves": 0, "enchants": 0, "removes": 0, "exchanges": 0, "arranges": 0, "clicks": 0, "rewards": 0, "screens": 0, "workshops": 0, "ready_at": -1, "gear_ops": 0, "picks": 0, "spent": 0, "reel_edits": 0, "after_battle": [], "relics_at": {}}
	var m := SlotMachine.new(load("res://data/slot_config.tres"))
	var g := SlotGame.new(m, load("res://data/game_rules.tres"), RngService.new(seed_value), load("res://data/rush_rules.tres"),
		load("res://data/bonus_lottery.tres"), load("res://data/announce_config.tres"))
	m.slip_provider = g.provide_slip
	g.aim_window_percent = int(OVER.get("win", 100))
	g.aim_chain = CHAIN
	if OVER.has("fcost") or OVER.has("fpow"):
		var fr: FateReleaseRules = g.gauge.rules.duplicate()
		fr.release_cost = int(OVER.get("fcost", fr.release_cost))
		var pow := int(OVER.get("fpow", fr.attack_percent))
		fr.attack_percent = pow
		fr.guard_percent = pow
		fr.heal_percent = pow
		g.gauge.rules = fr
	# 改造の確定時の蹴飛ばし検査（1 回 数秒）は省く。結果に効くのは不正な配列を拒むときだけで、シミュレーションでは影響が小さい
	g.build_rules = g.build_rules.duplicate()
	g.build_rules.check_kick_on_commit = false
	var run_rules: RunRules = load("res://data/run_rules.tres")
	if OFF:
		g.resonance_rules = g.resonance_rules.duplicate()
		g.resonance_rules.enabled = false
		run_rules = run_rules.duplicate()
		run_rules.rare_reel_weights = {}
		var out: Array[StringName] = run_rules.relic_excluded.duplicate()
		out.append_array([&"resonance_stone", &"twin_gears", &"cross_sigil", &"chain_lightning", &"phoenix_plume", &"berserker_mark", &"fate_gear", &"sage_eye"])
		run_rules.relic_excluded = out
	if OVER.has("quick") or OVER.has("elite") or OVER.has("boss") or OVER.has("cells") or OVER.has("wager") or OVER.has("ehp") or OVER.has("eatk"):
		run_rules = run_rules.duplicate()
		run_rules.enemy_hp_percent = int(OVER.get("ehp", run_rules.enemy_hp_percent))
		run_rules.enemy_attack_percent = int(OVER.get("eatk", run_rules.enemy_attack_percent))
		run_rules.boost_upgrade_cells = int(OVER.get("cells", run_rules.boost_upgrade_cells))
		run_rules.quick_rewards = int(OVER.get("quick", int(run_rules.quick_rewards))) == 1
		for k: String in ["elite", "boss"]:
			if OVER.has(k):
				run_rules.set(k + "_pick", PackedInt32Array(Array(String(OVER[k]).split(",")).map(func(x: String) -> int: return int(x))))
		if OVER.has("wager") and String(OVER.wager).contains(":"):
			var w: PackedStringArray = String(OVER.wager).split(":")
			run_rules.wagers = {StringName(w[0]): int(w[1])}
	var run := RunState.new(run_rules)
	run.equipment_rules = run.equipment_rules.duplicate()
	run.equipment_rules.awaken_level = int(OVER.get("awaken", run.equipment_rules.awaken_level))
	var er := run.equipment_rules
	er.staged = int(OVER.get("staged", int(er.staged))) == 1
	er.manual_forge = int(OVER.get("manual", int(er.manual_forge))) == 1
	er.growth = StringName(String(OVER.get("growth", er.growth)))
	if OS.get_cmdline_user_args().has("full"):   # はじめから 5 部位すべてが開いている（真覚醒だけを短く比べる）
		er.stage_pieces = PackedInt32Array([5, 5, 5])
	if OVER.has("levels"):
		er.growth_levels = PackedInt32Array(Array(String(OVER.levels).split(",")).map(func(x: String) -> int: return int(x)))
	run.loadout = Loadout.new(er)
	if NO_STAT:   # 装備そのものの値を切る（セット効果と覚醒だけを見る）
		for e: EquipmentData in run.loadout.catalog.items.values():
			e.base_effects = [] as Array[Resource]
			e.upgrade_effects = [] as Array[Resource]
	run.depth = int(OVER.get("depth", 0))
	run.collection = Collection.new()   # 素材の数を数える（持ち込みはしない）
	run.party_size = PARTY
	run.character_id = HERO
	for id in GEAR_IDS:
		run.collection.gear.append(StringName(id))
		run.collection.choose_gear(HERO, CharacterGearTable.table().get_item(StringName(id)).slot, StringName(id))
	if NO_SET:
		for sd: EquipmentSetData in run.loadout.catalog.sets.values():
			sd.bonus_counts = PackedInt32Array()
	_tune_play(run)
	if OS.get_cmdline_user_args().has("nohero"):   # キャラクターごとの真覚醒を切り、共通のゲージの一撃に戻す（比較用）
		for sd: EquipmentSetData in run.loadout.catalog.sets.values():
			sd.style = sd.style.duplicate()
			sd.style.heroes = {}
	var ids := _wear_ids(run.loadout.catalog, run.equipment_rules)
	for slot: StringName in ids:
		run.collection.owned[ids[slot]] = 1
		run.collection.wear(HERO, slot, ids[slot], run.loadout.catalog, run.equipment_rules)
	run.start(seed_value, g)
	if OVER.has("wear") and not run.equipment_rules.staged:   # 比較用: 以前の決まりのまま、5 部位を付けて始める
		for slot: StringName in ids:
			run.loadout.equip(run.loadout.add_item(ids[slot], &"brought"), slot)
		run._apply_equipment()
		run.hp = run.max_hp
	var gold_spent := 0
	if not BRING.is_empty():
		_bring(run)
	if SET != &"":
		_equip_set(run)
	if CHASE:
		run.offer_starting_equipment()
	var awake_at := -1
	var bets := [0, 0]
	var battles := []
	var trials := []
	var guard := 0
	var t := [0]
	while run.screen != RunState.Screen.RUN_WON and run.screen != RunState.Screen.RUN_LOST and guard < 500:
		guard += 1
		if OS.has_environment("RUN_SIM_DEBUG"):
			print("screen=", run.screen, " act=", run.act, " hp=", run.hp, " t=", Time.get_ticks_msec())
		match run.screen:
			RunState.Screen.MAP:
				run.choose_node(_choose_path(run, profile))
			RunState.Screen.BATTLE:
				var e := run.current_enemy()
				var hp_before := run.hp
				if NO_STYLE:
					g.awaken_styles = {}
				if OVER.has("wager"):
					run.set_wager(StringName(String(OVER.wager).split(":")[0]))
				if awake_at < 0 and run.loadout.awakening().type != &"none":
					awake_at = battles.size()
				run.begin_battle(g)
				if int(_tally.ready_at) < 0 and _build_ready(g):
					_tally.ready_at = battles.size()
				_fight(g, profile, t)
				run.finish_battle(g)
				_tally.after_battle.append([_tally.clicks, _tally.screens + _tally.rewards])
				if run.last_battle.has("wager"):
					bets[0] += 1
					bets[1] += int(run.last_battle.wager.won)
				battles.append({"id": "+".join(run.enemies.map(func(x: EnemyData) -> String: return String(x.id))), "tier": String(e.tier), "act": run.act, "win": g.battle.outcome == Battle.Outcome.WIN,
					"turns": g.battle.turn, "hp_before": hp_before, "hp_after": g.battle.player_hp, "fallen": g.battle.everyone().filter(func(b: Battle) -> bool: return b.fallen).size(), "spins": int(g.battle_log.spins),
					"ultimates": int(g.battle_log.get("ultimates", 0)), "mana": _stat.mana, "max_hp": g.battle.player_max_hp, "bursts": g.battle.awaken_bursts, "ult_dealt": _stat.ult_dealt, "releases": _stat.releases,
					"src": _stat.src, "combos": _stat.combos, "finisher": _stat.finisher, "turn_damage": _stat.turn_damage, "dealt": int(g.battle_log.dealt), "bonuses": int(g.battle_log.bonuses), "max_chain": int(g.battle_log.max_chain),
					"taken": int(g.battle_log.taken), "worst_turn": _stat.worst_turn, "jams": _stat.jams, "rush": _stat.rush, "stops": _stat.stops, "hits": _stat.hits, "perfect": _stat.perfect, "all_perfect": _stat.all_perfect, "lines": _stat.lines, "verticals": _stat.verticals, "counted": _stat.counted,
					"rare": run.rare_encounter, "mutations": run.enemies.reduce(func(a: Array, x: EnemyData) -> Array: return a + x.mutations.map(func(m: StringName) -> String: return String(m)), []),
					"breaks": g.battle.units.reduce(func(a: int, u: EnemyUnit) -> int: return a + u.break_count, 0),
					"fled": g.battle.units.filter(func(u: EnemyUnit) -> bool: return u.fled).size(),
					"overkill": g.battle.units.map(func(u: EnemyUnit) -> int: return u.overkill * 100 / u.max_hp if u.down and not u.fled else -1)})
			RunState.Screen.REWARD:
				_take_rewards(run, g, profile)
				if not (_tally.after_battle as Array).is_empty() and (_tally.after_battle[-1] as Array).size() == 2:
					var at: Array = _tally.after_battle[-1]
					_tally.after_battle[-1] = [_tally.clicks - int(at[0]), _tally.screens + _tally.rewards - int(at[1]), String(battles[-1].tier)]
			RunState.Screen.SHOP:
				_shop(run, g, profile)
				run.leave()
			RunState.Screen.REST:
				var how := _rest_kind(run, g, profile)
				_tally.gear_ops += int(how == &"forge")
				var r := run.rest(how)
				if r.has("reel_edit"):
					_apply_edit(run, g, r.reel_edit)
			RunState.Screen.WORKSHOP:
				var r := run.workshop(&"duplicate" if run.workshop_options()[2].enabled and _tally.workshops % 2 == 1 else &"upgrade")
				_tally.workshops += 1
				while not run.pending_reel_edit().is_empty():
					var left := int(run.pending_reel_edit().get("repeat", 1))
					_apply_edit(run, g, run.pending_reel_edit())
					if int(run.pending_reel_edit().get("repeat", 0)) == left:   # 置けるところがない
						run.cancel_reel_edit()
			RunState.Screen.TRIAL:
				trials.append(_trial(run, g, profile))
				run.leave()
			RunState.Screen.EVENT:
				var v := run.event_view()
				var pick := 0 if profile == &"random" else _event_choice(run, v)
				var r := run.choose_event(pick)
				if r.has("reel_edit"):
					_apply_edit(run, g, r.reel_edit)
				if run.screen == RunState.Screen.EVENT and not r.has("next"):
					run.leave()
	var ev := run.equipment_view()
	var gear_state := {"sets": ev.sets.map(func(x: Dictionary) -> int: return int(x.count)), "worn": ev.slots.filter(func(x: Dictionary) -> bool: return int(x.item) >= 0).size(), "forged": ev.slots.reduce(func(a: int, x: Dictionary) -> int: return a + int(x.upgrade), 0), "items": ev.items.size()}
	return {"awake_at": awake_at, "bets": bets, "gear_state": gear_state, "tally": _tally, "trials": trials, "reels": _reel_shape(g), "won": run.screen == RunState.Screen.RUN_WON, "act": run.act, "battles": battles, "relics": run.relic_ids.size(), "evolved": _evolved(g), "awaken": String(run.loadout.awakening().type), "runs3": ResonanceReport.spots(g.build.role_strips(), g.rules, g.resonance_rules).filter(func(d: Dictionary) -> bool: return d.has(FAVORS[-1])).size(),
		"gold": run.gold, "gold_spent": int(run.stats.get("gold_earned", 0)) + run.rules.start_gold - run.gold, "stats": run.stats, "materials": run.collection.to_dict().materials, "blueprints": run.collection.blueprints.size()}


## ビルドの完成の目安: 得意な絵柄の 2 段目の進化があるか、得意な絵柄の縦役が 2 本以上のリールにある。
func _build_ready(g: SlotGame) -> bool:
	for reel: Array in g.build.reels:
		for c: ReelCell in reel:
			if g.catalog.get_symbol(c.symbol_id).evolved_only:
				return true
	return ResonanceReport.spots(g.build.role_strips(), g.rules, g.resonance_rules).filter(func(d: Dictionary) -> bool: return d.has(FAVORS[-1])).size() >= 2


## 終わったときのリールの形: コマ数の差、絵柄ごとのリール間の差の平均、いちばん多い絵柄の割合。
func _reel_shape(g: SlotGame) -> Dictionary:
	var lens := range(3).map(func(r: int) -> int: return g.build.length(r))
	var counts := range(3).map(func(r: int) -> Dictionary: return g.build.role_counts(r))
	var gap := 0.0
	var top := 0
	var roles: Array[StringName] = [&"sword", &"shield", &"heart", &"bolt", &"gem", &"skull"]
	for role in roles:
		var c := counts.map(func(d: Dictionary) -> int: return int(d.get(role, 0)))
		gap += c.max() - c.min()
		top = maxi(top, c[0] + c[1] + c[2])
	return {"lengths": lens, "length_gap": lens.max() - lens.min(), "role_gap": gap / roles.size(), "top_share": top * 100.0 / (lens[0] + lens[1] + lens[2])}


func _rest_kind(run: RunState, g: SlotGame, profile: StringName) -> StringName:
	if run.hp * 100 < run.max_hp * 65 or profile == &"random":
		return &"heal"
	if CHASE and run.rest_options()[2].enabled:
		return &"forge"
	if PLACE != &"" and not OS.get_cmdline_user_args().has("noarrange") and run.rest_options().any(func(o: Dictionary) -> bool: return o.kind == &"arrange") and not AutoPlacer.next_swap(g, g.build, AutoPlacer.EVEN if PLACE == &"even" else AutoPlacer.CLUSTER, run.gold / g.build_rules.workshop_bond_price, &"" if PLACE == &"even" else FAVORS[-1]).is_empty() and int(_tally.arranges) < 2:
		return &"arrange"
	return &"upgrade"


# ---------------------------------------------------------------- 道・報酬・ショップ

func _choose_path(run: RunState, profile: StringName) -> int:
	var nx := run.next_nodes()
	if profile == &"random":
		return nx[0].id
	if PATH_RAND:
		return nx[_rng.randi_range(0, nx.size() - 1)].id
	var hp_pct := run.hp * 100 / maxi(run.max_hp, 1)
	var best: int = nx[0].id
	var best_score := -999
	for n in nx:
		var s := 0
		match n.type:
			&"rest":
				s = 60 if hp_pct < 55 else 5
			&"elite":
				s = 40 if hp_pct > 75 else -50
			&"shop":
				s = 30 if run.gold >= 120 else 0
			&"event":
				s = 45 if EVENTS else 20
			&"trial":
				s = 22
			&"workshop":
				s = 24
			&"treasure":
				s = 50
			&"battle":
				s = 25 if hp_pct > 40 else 0
		if s > best_score:
			best_score = s
			best = n.id
	return best


func _take_rewards(run: RunState, g: SlotGame, profile: StringName) -> void:
	var rw := run.rewards()
	_tally.rewards += 1
	for i in rw.size():
		if run.screen != RunState.Screen.REWARD:
			return
		var r: Dictionary = run.rewards()[i]   # 賭けに勝ったあとの 2 つ目からは、受け取るたびに中身が決まる
		_tally.clicks += 1 if r.kind in [&"gold", &"relic"] or rw.size() == 1 else 2   # 一覧から開く + 選ぶ
		match r.kind:
			&"gold", &"relic":
				run.take_reward(i)
			&"relic_choice":
				run.take_reward(i, 0)
			&"pick":
				var c := 0 if profile == &"random" else _pick_choice(run, r.choices)
				var res := run.take_reward(i, c)
				if res.has("reel_edit"):
					_apply_edit(run, g, res.reel_edit)
			&"equipment":
				run.take_reward(i, _set_choice(run, r.choices) if CHASE else 0)
				if CHASE:
					_wear(run)
			&"boost":
				var c := 0 if profile == &"random" else _boost_choice(r.choices)
				if c < 0:
					continue
				var o: Dictionary = r.choices[c]
				_tally.upgrades += int(run.rules.get(&"boost_upgrade_cells")) if o.kind == &"upgrade" else 0
				_tally.enchants += int(o.kind == &"enchant")
				_tally.evolves += int(o.kind == &"evolve")
				run.take_reward(i, c)
			&"reel":
				var c := 0 if profile == &"random" else _reel_choice(r.choices)
				var res := run.take_reward(i, c)
				if res.has("reel_edit"):
					_apply_edit(run, g, res.reel_edit)
	if run.screen == RunState.Screen.REWARD:
		run.skip_rewards()


## レリックと改造から 1 つ: いまの戦い方に合う改造 → 珍しいレリック → 先頭。
func _pick_choice(run: RunState, choices: Array) -> int:
	for i in choices.size():
		if choices[i].has("op") and (choices[i].op in [&"align", &"duplicate"] or (choices[i].op == &"evolve" and FAVORS.has(_catalog.role_of(choices[i].arg)))):
			return i
	for i in choices.size():
		if choices[i].kind == &"relic" and choices[i].rarity == &"rare":
			return i
	return 0


## その場で効く強化: 進化 → 得意な絵柄に懸ける・強化 → 刻印 → 装備 → ほか。
func _boost_choice(choices: Array) -> int:
	if CHASE:
		for i in choices.size():
			if choices[i].kind == &"forge":
				return i
	if BOOST_NONE:
		return -1
	if BOOST_RAND:
		return _rng.randi_range(0, choices.size() - 1)
	if TACTIC:   # tactic: 作戦札があれば選ぶ
		for i in choices.size():
			if choices[i].kind == &"tactic":
				return i
	for i in choices.size():
		if choices[i].kind == &"evolve" and not NO_EVOLVE and (choices[i].arg == BUILD or (BUILD == &"" and (choices[i].rarity == &"rare" or FAVORS.has(choices[i].role)))):
			return i
	for want: Array in [[&"lean", true], [&"upgrade", true], [&"enchant", true], [&"forge", false], [&"upgrade", false]]:
		for i in choices.size():
			if choices[i].kind == want[0] and (not want[1] or FAVORS.has(choices[i].role)):
				return i
	return 0


func _reel_choice(choices: Array) -> int:
	if WILD:
		for i in choices.size():
			if choices[i].op in [&"add", &"convert"] and choices[i].arg == &"wild":
				return i
	if HUNT:
		for want: Array in [[&"align", &""], [&"duplicate", &""], [&"add", FAVORS[-1]], [&"convert", FAVORS[-1]], [&"transplant", &""], [&"engrave", &""], [&"gild", &""], [&"add", &"wild"]]:
			for i in choices.size():
				if choices[i].op == want[0] and (want[1] == &"" or choices[i].arg == want[1]):
					return i
	if BUILD != &"":
		var want: Array[StringName] = [BUILD, _catalog.get_symbol(BUILD).evolves_from]
		for w in want:
			for i in choices.size():
				if choices[i].arg == w and (choices[i].op == &"evolve" or w != BUILD):
					return i
	for i in choices.size():   # 進化: いま持っている系譜の続きか、得意な絵柄
		if choices[i].op == &"evolve" and not NO_EVOLVE and (choices[i].rarity == &"rare" or FAVORS.has(_catalog.role_of(choices[i].arg))):
			return i
	var order := [&"align", &"engrave", &"duplicate", &"gild", &"transplant", &"convert", &"remove", &"upgrade", &"enchant", &"add_special", &"add_symbol"]
	for k in order:
		for i in choices.size():
			if choices[i].kind == k and not (k == &"add_symbol" and choices[i].arg in [&"skull", &"wild"]):
				return i
	return 0


func _apply_edit(run: RunState, g: SlotGame, edit: Dictionary) -> void:
	var key: StringName = {&"add": &"adds", &"upgrade": &"upgrades", &"evolve": &"evolves", &"enchant": &"enchants", &"remove": &"removes", &"convert": &"exchanges", &"arrange": &"arranges"}.get(StringName(edit.op), &"")
	if key != &"":
		_tally[key] += 1
	# 押す回数: 配置画面は場所を選ぶ + 確定。自動配置の窓は確定だけ（前回の置き方が選ばれている）
	_tally.screens += 1
	_tally.clicks += 1 if edit.op == &"add" and PLACE in [&"even", &"cluster"] else 2
	if edit.op == &"arrange":
		var ed := g.begin_reel_edit(&"workshop")
		var mode := AutoPlacer.EVEN if PLACE == &"even" else AutoPlacer.CLUSTER
		var room: int = run.gold / g.build_rules.workshop_bond_price
		var spots := AutoPlacer.bonds_of(g, g.build)
		for turn in 64:
			var m := AutoPlacer.next_swap(g, ed.draft, mode, room - (AutoPlacer.bonds_of(g, ed.draft) - spots), FAVORS[-1] if mode == AutoPlacer.CLUSTER else &"")
			if m.is_empty() or not ed.swap(m.reel, m.index, m.reel, m.index_b).ok:
				break
		if not run.commit_reel_editor(g, ed).ok:
			run.cancel_reel_edit()
		return
	if edit.op == &"add" and (PLACE in [&"even", &"cluster"] or (WILD and edit.arg == &"wild")):
		for c in AutoPlacer.places(g, g.build, edit.arg, AutoPlacer.CLUSTER if edit.arg == &"wild" else PLACE):
			if run.apply_reel_edit(g, {"reel": c.reel, "at": c.at}).ok:
				return
		run.cancel_reel_edit()
		return
	var reel := _rng.randi_range(0, 2)
	var target := {"reel": reel, "index": 0, "at": 1}
	var op: StringName = edit.op
	var best := -1
	for i in g.build.length(reel):
		var s := g.build.cell_at(reel, i).symbol_id
		var role := g.catalog.role_of(s)
		if op == &"remove" and (role == &"blank" or role == &"skull") and best < 0:
			best = i
		if op in [&"upgrade", &"enchant"] and role == FAVORS[-1] and best < 0:
			best = i
	if best < 0:
		for i in g.build.length(reel):
			var s := g.build.cell_at(reel, i).symbol_id
			if not g.rules.is_bonus(s):
				best = i
				break
	target.index = maxi(best, 0)
	if op == &"evolve":   # その絵柄がいちばん多いリールで
		var from := g.catalog.get_symbol(edit.arg).evolves_from
		var most := 0
		for r in 3:
			var at := range(g.build.length(r)).filter(func(i: int) -> bool: return g.build.cell_at(r, i).symbol_id == from)
			if at.size() > most:
				most = at.size()
				target = {"reel": r, "index": at[0]}
	if edit.get("rare", false) or ((HUNT or PLACE == &"hand") and op == &"add"):
		target = _rare_target(run, g, op, edit.arg)
	var r := run.apply_reel_edit(g, target)
	if not r.ok:
		run.cancel_reel_edit()


## レア改造の場所: 剣・雷などの得意な絵柄で、縦役の停止位置がいちばん増えるところ（同じなら最初に見つかったところ）。
func _rare_target(run: RunState, g: SlotGame, op: StringName, arg: StringName) -> Dictionary:
	var best := {}
	var best_score := -1000000
	for r in 3:
		for i in g.build.length(r):
			var froms := [{}] if op != &"transplant" else [0, 1, 2].filter(func(x: int) -> bool: return x != r).map(func(x: int) -> Dictionary: return {"from_reel": x, "from_index": _rng.randi_range(0, g.build.length(x) - 1)})
			for f: Dictionary in froms:
				var t := {"reel": r, "index": i, "at": i}
				t.merge(f)
				var ed := ReelBuildEditor.new(g.build_rules, g.rules, g.base_config)
				ed.begin(g.build, &"debug", false)
				ed.ops_left = -1
				ed.rare = true
				if not ReelEditSession.apply_op(ed, op, arg, t).ok:
					continue
				var score := FAVORS.find(g.catalog.role_of(g.build.cell_at(r, i).symbol_id))
				for s: Dictionary in ResonanceReport.spots(ed.draft.role_strips(), g.rules, g.resonance_rules):
					for k: StringName in s:
						score += (s[k] as PackedInt32Array).size() * (200 if k == FAVORS[-1] else 20)
				# まだ並んでいないリールで、得意な絵柄が隣り合うところ
				for strip: ReelStrip in ed.draft.role_strips():
					for j in strip.length():
						score += 30 if strip.symbol_at(j) == FAVORS[-1] and strip.symbol_at(j + 1) == FAVORS[-1] else 0
				if score > best_score:
					best_score = score
					best = t
	return best


func _shop(run: RunState, g: SlotGame, profile: StringName) -> void:
	if profile == &"random":
		return
	if CHASE:
		_shop_gear(run)
	var items := run.shop_items()
	for i in items.size():
		var it: Dictionary = items[i]
		if not it.affordable:
			continue
		if it.kind == &"heal" and run.hp * 100 < run.max_hp * 45:
			run.buy(i)
		elif it.kind == &"relic":
			run.buy(i)
		elif it.kind == &"reel" and (it.get("kind_offer", &"") == &"remove" or it.get("rare", false)) and run.gold >= int(it.price) + 60:
			var r := run.buy(i)
			if r.has("reel_edit"):
				_apply_edit(run, g, r.reel_edit)
		elif it.kind == &"reel" and run.gold >= int(it.price) + 40 and ((BUY and it.op in [&"add", &"evolve"] and FAVORS.has(_catalog.role_of(it.arg))) or (WILD and it.op == &"add" and it.arg == &"wild")):
			var r := run.buy(i)
			if r.has("reel_edit"):
				_apply_edit(run, g, r.reel_edit)
		items = run.shop_items()


## 目押しの試練を、戦闘と同じ押し方のぶれで回す。PERFECT の数を返す。
func _trial(run: RunState, g: SlotGame, profile: StringName) -> int:
	var play := TrialPlay.create(g, g.build, _rng.randi())
	var error := ERR if ERR > 0 else (1000 if profile == &"casual" else 500)
	var t := 1000000
	while not run.trial_view().done:
		play.game.bonus_flag = &""
		play.reset()
		play.game.aim_target = run.trial_view().symbol
		play.lever(t)
		t += 800000
		for reel in 3:
			t += _rng.randi_range(150000, 600000)
			if profile != &"random" and (AIM < 0 or _rng.randi_range(0, 99) < AIM):
				t = _aim_time(play.game, reel, t, run.trial_view().symbol, error, 0)
			play.stop(reel, t)
		t += 3000000
		play.advance(t)
		run.record_trial_spin(play.last.reel_grades, play.lined_up(run.trial_view().symbol))
	return run.trial_view().perfects


func _main_set(run: RunState) -> StringName:
	var count := {}
	for i in run.loadout.items.size():
		var sid := run.loadout.set_of(i)
		if sid != &"":
			count[sid] = int(count.get(sid, 0)) + 1
	var best: StringName = &""
	for sid: StringName in count:
		if best == &"" or int(count[sid]) > int(count[best]):
			best = sid
	return best


func _set_choice(run: RunState, choices: Array) -> int:
	var main := _main_set(run)
	for i in choices.size():
		if run.loadout.catalog.get_item(choices[i].id).set_id == main and main != &"":
			return i
	for i in choices.size():
		if run.loadout.catalog.get_item(choices[i].id).set_id != &"":
			return i
	return 0


## 中心のシリーズの部位を、付けられるところへ付ける。
func _wear(run: RunState) -> void:
	var main := _main_set(run)
	for slot in run.equipment_rules.upgradable_slots:
		if int(run.loadout.slots[slot]) >= 0 and run.loadout.set_of(int(run.loadout.slots[slot])) == main:
			continue
		for i in run.loadout.items.size():
			if run.loadout.set_of(i) == main and not run.loadout.slots.values().has(i) and run.loadout.catalog.get_item(run.loadout.items[i].id).slot_kind == run.equipment_rules.slot_kind_of(slot):
				if run.equip(i, slot).ok:
					_tally.gear_ops += 1
					break


func _shop_gear(run: RunState) -> void:
	var items := run.shop_items()
	for i in items.size():
		if items[i].kind == &"equipment" and items[i].affordable:
			run.buy(i)
	_wear(run)
	for turn in 20:
		var slot := run._weakest_slot()
		if slot == &"" or int(run.loadout.upgrades[slot]) >= run.equipment_rules.awaken_level or not run.buy_upgrade(slot).ok:
			break
		_tally.gear_ops += 1
	var main := _main_set(run)
	for slot in run.equipment_rules.upgradable_slots:
		var i := int(run.loadout.slots[slot])
		if main != &"" and i >= 0 and run.loadout.set_of(i) != main:
			_tally.gear_ops += int(run.change_series(i, main).ok)


func _event_choice(run: RunState, v: Dictionary) -> int:
	var opts: Array = v.options
	for i in opts.size():
		if not opts[i].enabled:
			continue
		var d := String(opts[i].description)
		if run.hp * 100 < run.max_hp * 40 and (d.contains("HP −") or d.contains("HP -")):
			continue
		return i
	return opts.size() - 1


# ---------------------------------------------------------------- 戦闘

func _fight(g: SlotGame, profile: StringName, t: Array) -> void:
	var cues := {"confirm": false, "prompt": false, "fate": {}}
	var on_cue := func(c: Dictionary) -> void:
		if c.kind == &"confirm":
			cues.confirm = true
	var on_prompt := func(_i: Dictionary) -> void: cues.prompt = true
	var on_fate := func(f: Dictionary) -> void: cues.fate = f
	g.announce_cue.connect(on_cue)
	g.aim_prompt.connect(on_prompt)
	g.fate_intervention.connect(on_fate)
	var guess := [0]
	var res := [{}]
	var on_res := func(r: Dictionary) -> void: res[0] = r
	g.turn_resolved.connect(on_res)
	var error := 1000 if profile == &"casual" else 500
	if ERR > 0:
		error = ERR
	_stat = {"mana": 0, "releases": 0, "worst_turn": 0, "jams": 0, "rush": [], "ult_dealt": 0, "all_perfect": 0, "hits": [0, 0, 0, 0], "stops": 0, "perfect": 0, "combos": {}, "finisher": 0, "turn_damage": [], "lines": 0, "verticals": 0, "counted": 0, "src": {}}
	var on_enemy := func(events: Array) -> void:
		var sum := 0
		for e: Dictionary in events:
			if int(e.get("member", 0)) == g.battle.member and e.type == &"damage_player":
				sum += int(e.amount)
		_stat.worst_turn = maxi(_stat.worst_turn, sum)
		# 次のターンにかかる妨害（リールの加速・図柄の封印・スピンの減少）
		if not g.battle.reel_haste.is_empty() or not g.battle.sealed.is_empty() or g.battle.spin_penalty > 0:
			_stat.jams += 1
	var on_rush := func(e: Dictionary) -> void:
		if e.type == &"rush_enter":
			_stat.rush.append({"rank": int(e.rank), "top": int(e.rank), "chain": 0, "upper": 0})
		elif not _stat.rush.is_empty():
			var last: Dictionary = _stat.rush[-1]
			last.top = maxi(last.top, g.rush.state.max_rank)
			last.chain = maxi(last.chain, g.rush.state.chain)
			if e.type == &"rush_spin_end" and g.rush.state.rank > 0:
				last.upper += 1
	var on_battle := func(plan: Dictionary) -> void:
		for c: Dictionary in plan.combos:
			_stat.combos[String(c.id)] = int(_stat.combos.get(String(c.id), 0)) + 1
		var sum := 0
		for e: Dictionary in plan.events:
			if e.type == &"damage_enemy" and int(e.get("member", 0)) == g.battle.member:
				sum += int(e.amount)
				_stat.finisher += int(e.amount) if e.has("finisher") else 0
		_stat.turn_damage.append(sum)
		_count_sources(plan.events, g.battle.member)
		for e: Dictionary in plan.events:
			if e.get("source", &"") == &"ultimate" and int(e.get("member", 0)) == g.battle.member:
				_stat.ult_dealt += int(e.amount)
	var on_mana := func(m: Dictionary) -> void:
		var now := int(m.mana)
		_stat.mana += maxi(now - int(_stat.get("_mana", 0)), 0)
		_stat["_mana"] = now
	g.mana_changed.connect(on_mana)
	g.player_battle_resolved.connect(on_battle)
	g.enemy_turn_resolved.connect(on_enemy)
	g.rush_event.connect(on_rush)
	var spins := 0
	while g.battle.outcome == Battle.Outcome.ONGOING and spins < 400:
		if not g.can_play():
			break
		spins += 1
		cues.confirm = false
		cues.prompt = false
		cues.fate = {}
		if profile != &"random":
			var fate_first: bool = FATE == &"first" or (FATE == &"mix" and g.hero.kit != null and g.hero.cost(g.gauge.rules.gauge_max) >= g.gauge.cost())
			if fate_first and g.release_fate():
				_stat.releases += 1
			elif not fate_first and (g._blood_price() == 0 or g.gauge.mana >= g.hero.cost(g.gauge.rules.gauge_max) or g.battle.player_hp * 100 >= g.battle.player_max_hp * 85):   # HP で払うのは余裕があるときだけ
				g.use_ultimate()
		var target_normal: StringName = _fit(g) if FIT else FAVORS[g.stock.actions.size() % FAVORS.size()]
		if profile != &"random":
			# 防御も回復もターンの終わりに反映されるので、貯めたぶんを含めた見込みで判断する（画面の予告と同じ値）
			var stock := g.stock_preview()
			var pv: Dictionary = stock.incoming
			var hp := mini(g.battle.player_hp + int(stock.heal), g.battle.player_max_hp)
			var it := g.battle.enemy_intent()
			_pick_target(g)
			var big: bool = (it.kind == &"charge" and g.battle.target_unit().data.trait_id != &"overcharge") or int(pv.damage) >= 18 or int(pv.damage) * 100 >= hp * 45
			if big and not g.rush_spin_available():
				g.set_guard_spin(true)
			if TACTIC and not g.rush_spin_available():
				var list := g.stock.guide(g.spins_left + g.free_spins)
				for x: Dictionary in list:
					if x.finisher:
						var step: StringName = x.steps[0]
						target_normal = {&"attack": FAVORS[-1], &"guard": &"shield", &"heal": &"heart", &"boost": &"gem", &"miss": target_normal}.get(step, step)
						break
			if int(pv.damage) > 0 and big:
				target_normal = &"shield"
			if hp * 100 < g.battle.player_max_hp * 35 and int(pv.damage) == 0:
				target_normal = &"skull" if g.battle.play.has("skull_drain") else &"heart"   # 血族はドクロで回復する
			if MONO:
				target_normal = FAVORS[-1]
				g.set_guard_spin(false)
			elif SHUFFLE:
				target_normal = [&"sword", &"shield", &"heart", &"bolt", &"gem"][_rng.randi_range(0, 4)]
		g.aim_target = target_normal if profile != &"random" else &""   # 狙う打ち手は刻印もする
		if not g.machine.lever_on(t[0]):
			t[0] += 1000000
			continue
		t[0] += 800000
		for reel in [0, 1, 2]:
			t[0] += _rng.randi_range(150000, 600000)
			var target: StringName = &""
			var row := 0
			if profile != &"random":
				var fate_reel: bool = not (cues.fate as Dictionary).is_empty() and reel == int(cues.fate.reel)
				if fate_reel:
					target = cues.fate.symbol
					row = int(cues.fate.get("row", 0))
				elif cues.confirm or cues.prompt:
					target = GUESSES[guess[0] % GUESSES.size()]
				else:
					target = target_normal
			if AIM >= 0 and _rng.randi_range(0, 99) >= AIM:
				target = &""
			var tt: int = _aim_time(g, reel, t[0], target, error, row) if target != &"" else t[0]
			g.machine.stop_reel(reel, tt)
			t[0] = tt
		t[0] += 3000000
		g.machine.advance(t[0])
		t[0] += 200000
		var r: Dictionary = res[0]
		for grade: int in r.get("reel_grades", []):
			_stat.stops += 1
			_stat.perfect += 1 if grade == 0 else 0
		_stat.all_perfect += 1 if r.get("all_perfect", false) else 0
		if r.has("wins") and not g._rush_spin:
			_stat.counted += 1
			_stat.lines += int(not (r.wins as Array).is_empty())
			_stat.verticals += int(r.has("resonance") and not (r.resonance.verticals as Array).is_empty())
		if profile != &"random" and not (cues.confirm or cues.prompt) and not r.is_empty():
			# 通常の狙いの回転: [ALL PERFECT, そのうち狙った役が揃った, それ以外, そのうち狙った役が揃った]
			var at := 0 if r.all_perfect else 2
			_stat.hits[at] += 1
			_stat.hits[at + 1] += 1 if (r.wins as Array).any(func(w: Dictionary) -> bool: return w.symbol == target_normal) else 0
		if cues.confirm or cues.prompt:
			guess[0] = 0 if r.get("bonus", &"") != &"" else guess[0] + 1
	g.announce_cue.disconnect(on_cue)
	g.aim_prompt.disconnect(on_prompt)
	g.fate_intervention.disconnect(on_fate)
	g.turn_resolved.disconnect(on_res)
	g.player_battle_resolved.disconnect(on_battle)
	g.mana_changed.disconnect(on_mana)
	g.enemy_turn_resolved.disconnect(on_enemy)
	g.rush_event.disconnect(on_rush)


## 出どころごとの与ダメージ・ブロック・回復（どの決まりがどれだけ効いているか）。
func _count_sources(events: Array, me: int) -> void:
	for e: Dictionary in events:
		if int(e.get("member", 0)) != me or not e.type in [&"damage_enemy", &"block", &"heal"]:
			continue
		var from := String(e.get("fx", e.get("source", &""))) if e.has("fx") or String(e.get("source", &"")) != "" else "role_" + String(e.get("symbol", &""))
		var key := {&"damage_enemy": "d:", &"block": "b:", &"heal": "h:"}[e.type] as String + from
		_stat.src[key] = int(_stat.src.get(key, 0)) + int(e.amount)


## 狙う敵: 回復役がいればそれ、いなければ残り HP が最も少ない敵。
func _pick_target(g: SlotGame) -> void:
	var best: EnemyUnit = null
	for u in g.battle.alive_units():
		if best == null or (u.data.trait_id == &"life" and best.data.trait_id != &"life") or (u.hp < best.hp and best.data.trait_id != &"life"):
			best = u
	if best != null and best.index != g.battle.target:
		g.set_target(best.index)


## symbol が段 row に来るように、誤差ぶん早めに押す時刻。見つからなければ t0。定速で回っている前提で解析的に求める。
func _aim_time(g: SlotGame, reel: int, t0: int, symbol: StringName, error: int, row: int = 0) -> int:
	var model := g.machine.reels[reel]
	var strip: ReelStrip = g.machine.config.strips[reel]
	var span := strip.length() * ReelModel.MK
	var err := _rng.randi_range(-error, error) - error
	var v := model.velocity_at(t0)
	if v <= 0:
		return t0
	if SIGMA > 0:
		err = roundi(_rng.randfn(0.0, float(SIGMA)) * v / 1000.0)
	var pos := model.pos_mk_at(t0)
	var best := -1
	var stand_in := row == 0 and not g.rules.is_bonus(symbol)   # ワイルドも代わりに狙う（D-128）
	for idx in strip.length():
		if strip.symbols[idx] == symbol or (stand_in and strip.symbols[idx] == g.rules.wild_symbol):
			var d := posmod((idx + row) * ReelModel.MK + err - pos, span)
			if HUNT and row == 0 and ResonanceJudge.vertical_at(strip, idx, g.rules, g.resonance_rules) != symbol:
				d += span   # 並んでいる場所があれば、1 周待ってでもそこを狙う
			if best < 0 or d < best:
				best = d
	if best < 0:
		return t0
	return t0 + best % span * 1000000 / v

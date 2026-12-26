class_name RunState
extends RefCounted
## 1 回のラン（幕・マップ・HP・ゴールド・レリック・報酬・ショップ・休憩・イベント）。ロジック層、ノードなし。
## 画面は screen を見て切り替え、changed のたびに読み直す（docs/RUN_SYSTEM.md）。
## 乱数はランの専用系列（rng）だけを使う。スロットの内部抽選（RngService.game）とは混ぜない。

signal changed

enum Screen { MAP, BATTLE, REWARD, SHOP, REST, EVENT, RUN_WON, RUN_LOST, TRIAL, WORKSHOP }   # セーブに番号で残るので、足すときは末尾へ

## ワイルドを足す品の説明（ほかの絵柄と違い、選んだリールにだけ入る。D-128）。
const WILD_TEXT := "好きなリールに 1 コマ足す（中央は 3 枚、左右は 1 枚まで）。中央に 3 枚並べると、窓がすべてワイルドになる"
const SPECIAL_SOURCE := {&"reward": &"battle_reward", &"shop": &"shop", &"rest": &"smith", &"event": &"event"}

var rules: RunRules
var relic_catalog: RelicCatalog
var game: SlotGame
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var seed_value: int = 0

var screen: Screen = Screen.MAP
var act: int = 1
var hp: int = 0
var max_hp: int = 0
var gold: int = 0
## いっしょに戦う人数（自分を含む 1〜4。2 人以上の仲間はコンピューター）。start の前に決める。
var party_size: int = 1
## 選んだキャラクター（CharacterKit の id）。start の前に決める。空なら共通の性能（テスト用）。
var character_id: StringName = &""
## このランの武器と心得 { weapon, creed }（start で所持品から決まり、ランの途中では替わらない）。
var gear: Dictionary = {}
## オンライン協力のランか。マップ・敵・出来事は全員同じ（ランの種から作る）、報酬・店・ゴールドは席ごとに別。
var shared: bool = false
var seat: int = 0
var map: RunMap
## マップへの書き込み（覚え書き。結果には関わらない）
var sketch := MapSketch.new()
var current_id: int = -1
var visited: Array[int] = []
## この幕で戦った回数（敵の HP の伸びに使う）。
var battles_this_act: int = 0
## 持っているレリックの ID（得た順）。
var relic_ids: Array[StringName] = []
## いま戦っている敵（HP の伸びを反映した複製）。
var enemy: EnemyData
## いっしょに現れた敵の全員（先頭が enemy）。
var enemies: Array[EnemyData] = []
var encounters: EncounterTable = preload("res://data/encounters.tres")
var mutations: MutationTable = preload("res://data/mutations.tres")
var rares: RareTable = preload("res://data/rare_encounters.tres")
## いまの戦闘がレア敵の乱入か、このランで乱入した回数。
var rare_encounter: bool = false
var rares_met: int = 0
## 次の戦闘で必ず乱入させるレア敵（確認用。空なら抽選）。
var force_rare: StringName = &""
var _last_enemy_id: StringName = &""
var _rewards: Array[Dictionary] = []
var _shop: Array[Dictionary] = []
var _event: EventData
var _event_result: String = ""
var _rest_done: bool = false
## 目押しの試練の途中 { symbols: 回転ごとに狙う絵柄, grades: 回転ごとの評価 [[左, 中, 右]], reward: 結果の文 }。
var _trial: Dictionary = {}
var _pending_edit: Dictionary = {}
var _remove_bought: int = 0
## 戦闘の結果（最後の 1 戦）。
var last_battle: Dictionary = {}
## いまの戦闘に張った賭け札（wager_options の kind。空なら張っていない）と、この幕で張れる残り。
var wager: StringName = &""
var wagers_left: int = 0
## このランの深度（0 = ふつう）。start の前に決める。
var depth: int = 0
## このランを踏破して新しく開いた深度（無ければ 0）。
var opened_depth: int = 0
## この幕の主（編成の先頭の敵の id）。幕の始めに決まり、マップに予兆が出る。
var boss_id: StringName = &""
## 強化の「懸ける」{ 強くした役: 代わりに弱くした役 } と、作戦札 { TurnComboData.id: +% }。ランの間ずっと効く。
var leans: Dictionary = {}
var tactics: Dictionary = {}
## ランの統計（リザルト用）。
var stats: Dictionary = {}

## 装備（ラン内）。付け替え・強化のたびに game.set_equipment_effects へ渡す。
var loadout: Loadout
var equipment_rules: EquipmentRules
## ランをまたぐ所持品（永続）。表示側が読み書きして渡す。null なら永続の処理（素材・図鑑・持ち込み）をしない。
var collection: Collection
var _run_end_recorded: bool = false
var _awakening_type: StringName = &"none"
## 持ち込みなしで始めたか（U-129 の見返り）。
var no_bring: bool = true
## 幕を越えて開いた覚醒の段階のうち、まだ画面で見せていないもの（表示側が読んで空にする）。{ stage, lines, awakening }
var fresh_awakening: Dictionary = {}

var _enemies: Array[EnemyData] = []
var _events: Array[EventData] = []
var _seen_events: Array[StringName] = []


func _init(p_rules: RunRules = null) -> void:
	rules = p_rules if p_rules != null else load("res://data/run_rules.tres")
	relic_catalog = RelicCatalog.load_default(rules)
	_enemies.assign(_load_all("res://data/enemies/"))
	_events.assign(_load_all("res://data/events/"))
	equipment_rules = load("res://data/equipment_rules.tres")
	loadout = Loadout.new(equipment_rules)


## 敵の定義の一覧（図鑑用）。
func all_enemies() -> Array[EnemyData]:
	return _enemies


static func _load_all(dir: String) -> Array:
	var files := PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		files.append(f.trim_suffix(".remap"))
	files.sort()
	var out := []
	for f in files:
		if f.ends_with(".tres"):
			out.append(load(dir + f))
	return out


## 選んだ武器と心得を重ねた性能。
func geared_kit() -> CharacterKit:
	var kit := CharacterKit.load_id(character_id)
	if kit == null or gear.is_empty():
		return kit
	var t := CharacterGearTable.table()
	return kit.with_gear(t.get_item(StringName(str(gear.get("weapon", "")))), t.get_item(StringName(str(gear.get("creed", "")))))


## 勝った戦闘で条件を満たした武器・心得を解放する。
func _earn_gear(b: Battle) -> void:
	if collection == null or character_id == &"" or game == null:
		return
	var L := game.battle_log
	var facts := {"win": 1, "ultimates": int(L.get("ultimates", 0)), "perfects": int(L.get("perfects", 0)), "blocked": int(L.get("blocked", 0)), "max_hit": int(L.get("max_hit", 0)),
		"unhurt": 1 if int(L.get("taken", 0)) == 0 else 0, "low_hp": 1 if b.player_hp * 100 <= b.player_max_hp * 25 else 0, "tier_boss": 0, "tier_elite": 0}
	for u in b.units:
		if not u.fled:
			facts["tier_" + String(u.data.tier)] = 1
	var labels: Array = last_battle.get("gear", [])
	for g in CharacterGearTable.table().earned(character_id, facts, collection.gear):
		collection.gear.append(g.id)
		labels.append(g.display_name)
	if not labels.is_empty():
		last_battle["gear"] = labels


# ---------------------------------------------------------------- ラン

## 新しいラン。p_game を渡すと、そのスロットのラン状態（設定・フラグ・RUSH・リール・レリック）も初期化する。
## 装備は、collection で選んだ編成の 5 部位を付けて始まる。
## bring: 以前の決まり（EquipmentRules.staged が偽）のときだけ。持ち込む永続装備の ID（空なら持ち込みなし）。
func start(p_seed: int = 0, p_game: SlotGame = null, bring: StringName = &"") -> void:
	if p_game != null:
		game = p_game
	seed_value = p_seed if p_seed != 0 else int(Time.get_unix_time_from_system() * 1000.0) % 2147483647
	rng.seed = hash([seed_value, "run"]) if not shared else hash([seed_value, "run", seat])
	if game != null:
		game.party = null
		gear = {}
		if collection != null and character_id != &"":
			for slot: StringName in [CharacterGear.WEAPON, CharacterGear.CREED]:
				var g := collection.chosen_gear(character_id, slot)
				if g != null:
					gear[String(slot)] = String(g.id)
		game.set_character(geared_kit())
		game.start_run()
		game.party = Party.create(game, party_size)
		game.outside_battle = true
	act = 1
	depth = clampi(depth, 0, rules.depth_max)
	opened_depth = 0
	wager = &""
	leans = {}
	tactics = {}
	sketch.reset()
	gold = rules.start_gold
	relic_ids.clear()
	_remove_bought = 0
	rares_met = 0
	rare_encounter = false
	_seen_events.clear()
	_pending_edit = {}
	stats = {"battles": 0, "elites": 0, "bosses": 0, "dealt": 0, "taken": 0, "gold_earned": 0, "max_chain": 0, "max_hit": 0, "spins": 0}
	_run_end_recorded = false
	_awakening_type = &"none"
	loadout.clear()
	fresh_awakening = {}
	no_bring = true
	if equipment_rules.staged:
		no_bring = false
		var worn := collection.worn(character_id, loadout.catalog, equipment_rules) if collection != null else Collection.starter_loadout(loadout.catalog, equipment_rules)
		for s: StringName in worn:
			loadout.equip(loadout.add_item(worn[s], &"brought"), s)
	else:
		var starter := loadout.add_item(equipment_rules.starter_cabinet, &"starter")
		if starter >= 0:
			loadout.equip(starter, &"cabinet")
	if not equipment_rules.staged and bring != &"" and collection != null and int(collection.owned.get(bring, 0)) > 0:
		no_bring = false
		var bi := loadout.add_item(bring, &"brought")
		var be := loadout.catalog.get_item(bring)
		if bi >= 0:
			loadout.equip(bi, _free_slot(be.slot_kind))
	max_hp = game.player_max_hp() if game != null else load("res://data/game_rules.tres").player_max_hp
	if has_law(&"frail"):
		var cut := max_hp * rules.law_frail_percent / 100
		if game != null:
			game.run_max_hp_bonus -= cut
		max_hp -= cut
	hp = max_hp
	_grow()
	_apply_equipment()
	hp = max_hp
	_start_act()


## いまの幕と勝った数に合わせて、覚醒の段階と部位の強化を引き上げる（操作は要らない）。
func _grow() -> void:
	if not equipment_rules.staged:
		return
	var s := clampi(act - 1, 0, equipment_rules.stage_pieces.size() - 1)
	var level := 0
	match equipment_rules.growth:
		&"act": level = equipment_rules.growth_levels[mini(s, equipment_rules.growth_levels.size() - 1)]
		&"wins": level = int(stats.battles) / equipment_rules.growth_wins
	loadout.advance(s, level)


# ---------------------------------------------------------------- 深度

## その決まりが、いまの深度で効いているか。
func has_law(id: StringName) -> bool:
	return rules.depth_laws.has(id) and depth >= int(rules.depth_laws[id])


## 深度 d の説明（選ぶ画面と、設定の確認用）。[{ id, at, text }]。d までに加わる決まりを、浅い順に。
static func depth_laws_text(p_rules: RunRules, d: int) -> Array[Dictionary]:
	var text := {&"mutation": "変異した敵が増える", &"scar": "幕を越えたときの回復が %d%%" % p_rules.law_scar_percent, &"price": "店の値段 +%d%%" % p_rules.law_price_percent,
		&"boss_mutation": "幕の主も変異する", &"frail": "最大 HP −%d%%" % p_rules.law_frail_percent}
	var out: Array[Dictionary] = []
	for id: StringName in p_rules.depth_laws:
		if int(p_rules.depth_laws[id]) <= d:
			out.append({"id": id, "at": int(p_rules.depth_laws[id]), "text": text.get(id, String(id))})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at < b.at)
	return out


func _depth_hp() -> int:
	return rules.enemy_hp_percent * (100 + rules.depth_hp_percent * depth) / 100


func _depth_attack() -> int:
	return rules.enemy_attack_percent * (100 + rules.depth_attack_percent * depth) / 100


## 装備が付いていて、強化できるスロットのうち段階が最も低いもの（並びの先が優先）。無ければ &""。
func _weakest_slot() -> StringName:
	var best: StringName = &""
	for s in equipment_rules.upgradable_slots:
		if loadout.equipped(s) != null and loadout.can_upgrade(s) and (best == &"" or int(loadout.upgrades[s]) < int(loadout.upgrades[best])):
			best = s
	return best


## 持ち込みなしの見返り（7B.2 B）: レア以上の装備 no_bring_choices 択から 1 つを、最初の報酬として出す。
## ラン開始直後（start のあと、最初のマスを選ぶ前）に呼ぶ。報酬画面から始まり、受け取るとマップへ。
func offer_starting_equipment() -> void:
	if screen != Screen.MAP or current_id >= 0 or not equipment_rules.manual_forge:
		return
	var w := {}
	for k in equipment_rules.rarity_weights:
		if k in [&"rare", &"epic", &"legendary"]:
			w[k] = equipment_rules.rarity_weights[k]
	_rewards = [_equipment_choice_reward(equipment_rules.no_bring_choices, w, &"")]
	screen = Screen.REWARD
	changed.emit()


func _start_act() -> void:
	map = RunMap.generate(rules, _world_rng("map"))
	sketch.enter_act(act)
	current_id = -1
	visited.clear()
	battles_this_act = 0
	wagers_left = rules.wagers_per_act
	boss_id = _pick_boss()
	screen = Screen.MAP
	changed.emit()


## 幕の主を候補から 1 体決める。ランの乱数は進めず、全員同じ種から引く。
func _pick_boss() -> StringName:
	var w := {}
	for e in encounters.pool(act, &"boss", 0):
		w[e.enemy_ids[0]] = e.weight
	if w.is_empty():
		return &""
	var r := RandomNumberGenerator.new()
	r.seed = hash([seed_value, act, "boss"])
	return RunMap._weighted(w, [], r)


## マップに出す、この幕の主の予兆 { id, name, omen, trait_name, trait_text, counter_text, weak: [役] }。
func boss_omen() -> Dictionary:
	var e := _enemy_by_id(boss_id)
	if e == null:
		return {}
	return {"id": e.id, "name": e.display_name, "omen": e.omen, "trait_name": e.trait_name, "trait_text": e.trait_text, "counter_text": e.counter_text, "weak": e.weak_roles.duplicate(), "data": e}


# ---------------------------------------------------------------- マップ

func map_nodes() -> Array[Dictionary]:
	var reach := _reachable_ids()
	var out: Array[Dictionary] = []
	for n in map.nodes:
		var d := n.duplicate(true)
		d["visited"] = visited.has(n.id)
		d["current"] = n.id == current_id
		d["reachable"] = reach.has(n.id)
		d["label"] = node_label(n.type)
		out.append(d)
	return out


func current_node() -> Dictionary:
	return map.node(current_id).duplicate(true) if current_id >= 0 else {}


func next_nodes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if screen != Screen.MAP:
		return out
	for id in _reachable_ids():
		var d := map.node(id).duplicate(true)
		d["label"] = node_label(d.type)
		out.append(d)
	return out


func _reachable_ids() -> Array[int]:
	if current_id < 0:
		return map.start_ids()
	var out: Array[int] = []
	for l in map.node(current_id).links:
		out.append(int(l))
	return out


static func node_label(type: StringName) -> String:
	match type:
		&"battle":
			return "戦闘"
		&"elite":
			return "強敵"
		&"event":
			return "出来事"
		&"shop":
			return "ショップ"
		&"rest":
			return "休憩"
		&"treasure":
			return "宝箱"
		&"trial":
			return "試練"
		&"workshop":
			return "工房"
		&"boss":
			return "ボス"
	return String(type)


func choose_node(id: int) -> Dictionary:
	if screen != Screen.MAP:
		return {"ok": false, "error": "いまはマップではない"}
	if not _reachable_ids().has(id):
		return {"ok": false, "error": "そのノードへは進めない"}
	if not _pending_edit.is_empty():
		_pending_edit = {}
	current_id = id
	visited.append(id)
	var n := map.node(id)
	match n.type:
		&"battle", &"elite", &"boss":
			enemy = _pick_enemy(n.type)
			screen = Screen.BATTLE
		&"shop":
			_make_shop()
			screen = Screen.SHOP
		&"rest":
			_rest_done = false
			screen = Screen.REST
		&"event":
			_event = _pick_event()
			_event_result = ""
			screen = Screen.EVENT
		&"trial":
			_trial = {"symbols": _trial_symbols(), "grades": [], "lined": [], "reward": ""}
			screen = Screen.TRIAL
		&"workshop":
			screen = Screen.WORKSHOP
		&"treasure":
			_rewards = []
			if rules.quick_rewards:
				_rewards.append(_pick_reward("宝箱の中から 1 つ選ぶ", rules.treasure_pick, rules.rarity_weights, rules.rare_reel_treasure_percent))
			else:
				_rewards.append(_relic_reward(rules.rarity_weights))
				_offer_rare(rules.rare_reel_treasure_percent)
			screen = Screen.REWARD
	changed.emit()
	return {"ok": true, "screen": screen}


# ---------------------------------------------------------------- 戦闘

## ふつうの戦闘で張れる賭け札 [{ kind, value }]。残りが無い・強敵・幕の主・乱入では空。
func wager_options() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if screen != Screen.BATTLE or enemy == null or enemy.tier != &"normal" or rare_encounter or wagers_left <= 0:
		return out
	for k: StringName in rules.wagers:
		out.append({"kind": k, "value": int(rules.wagers[k])})
	return out


## いま賭け札を選べるか。敵を見てから決められるように、最初の 1 回転を始めるまで選べる。
func wager_open() -> bool:
	if wager_options().is_empty():
		return false
	if game == null or game.battle == null or game.battle.units[0].data != enemy:
		return true   # まだ戦闘を始めていない
	return game.battle.turn == 1 and int(game.battle_log.get("spins", 0)) == 0 and game.machine.state == SlotMachine.State.IDLE


## 張った賭け札のようす。{ kind, value, open, state: &"none" / &"alive" / &"broken", turn, taken }
func wager_view() -> Dictionary:
	var v := {"kind": wager, "value": int(rules.wagers.get(wager, 0)), "open": wager_open(), "left": wagers_left, "boosts": 1 + rules.wager_win_boosts, "state": &"none", "turn": 1, "taken": 0}
	if wager != &"" and game != null and game.battle != null and game.battle.units[0].data == enemy:
		v.turn = game.battle.turn
		v.taken = int(game.battle_log.get("taken", 0))
		v.state = &"alive" if _wager_won(game.battle, game.battle_log) else &"broken"
	elif wager != &"":
		v.state = &"alive"
	return v


## 賭け札を張る（&"" で取り消し）。最初の 1 回転を始めるまで。
func set_wager(kind: StringName) -> bool:
	if not wager_open():
		return false
	if kind != &"" and not wager_options().any(func(o: Dictionary) -> bool: return o.kind == kind):
		return false
	wager = kind
	return true


func _wager_won(b: Battle, log: Dictionary) -> bool:
	match wager:
		&"swift": return b.turn <= int(rules.wagers[wager])
		&"clean": return int(log.get("taken", 0)) <= int(rules.wagers[wager])
	return false


func current_enemy() -> EnemyData:
	return enemy if screen == Screen.BATTLE else null


func current_enemies() -> Array[EnemyData]:
	return enemies if screen == Screen.BATTLE else [] as Array[EnemyData]


## 編成（data/encounters.tres）から 1 つ選び、幕と戦った回数に合わせた強さの複製を作る。先頭の敵を返す。
func _pick_enemy(type: StringName) -> EnemyData:
	var tier: StringName = &"normal" if type == &"battle" else type
	var pool := encounters.pool(act, tier, battles_this_act)
	if tier == &"boss" and pool.any(func(e: EncounterData) -> bool: return e.enemy_ids[0] == boss_id):
		pool = pool.filter(func(e: EncounterData) -> bool: return e.enemy_ids[0] == boss_id)
	elif pool.size() > 1:
		pool = pool.filter(func(e: EncounterData) -> bool: return e.enemy_ids[0] != _last_enemy_id)
	rare_encounter = false
	if type == &"battle":
		var id := _roll_rare()
		if id != &"":
			rare_encounter = true
			rares_met += 1
			_last_enemy_id = id
			var row: Dictionary = rares.entries[id]
			enemies = [_scaled(_enemy_by_id(id), encounters.act_hp(act, id) * int(row.hp) / 100 * _depth_hp() / 100, encounters.act_attack(act, id) * int(row.attack) / 100 * _depth_attack() / 100)]
			for e in enemies:   # 後の幕ではゴールドも増える
				e.gold_min = e.gold_min * (100 + 40 * (act - int(row.home))) / 100
				e.gold_max = e.gold_max * (100 + 40 * (act - int(row.home))) / 100
			return enemies[0]
	var total := 0
	for e in pool:
		total += e.weight
	var roll := _world_rng("encounter").randi_range(0, total - 1)
	var picked := pool[0]
	for e in pool:
		roll -= e.weight
		if roll < 0:
			picked = e
			break
	_last_enemy_id = picked.enemy_ids[0]
	var growth := 100 if tier == &"boss" else 100 + rules.hp_growth_percent_per_battle * battles_this_act
	enemies = []
	for id in picked.enemy_ids:
		enemies.append(_scaled(_enemy_by_id(id), encounters.act_hp(act, id) * picked.hp_percent / 100 * growth / 100 * _depth_hp() / 100, encounters.act_attack(act, id) * picked.attack_percent / 100 * _depth_attack() / 100))
	_mutate(tier)
	return enemies[0]


## 戦闘の組み立てと戦利品の乱数。ラン・スロットの乱数を進めないよう、マスごとに作り直す（保存も要らない）。
func _side_rng(tag: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([seed_value, act, current_id, battles_this_act, tag])
	return r


## 全員で同じになる抽選（マップ・敵・出来事）の乱数。1 人のランでは、これまでどおりランの乱数を使う。
func _world_rng(tag: String) -> RandomNumberGenerator:
	return _side_rng(tag) if shared else rng


func _roll_rare() -> StringName:
	if force_rare != &"":
		var id := force_rare
		force_rare = &""
		return id
	if rares_met >= rares.max_per_run or (act == 1 and battles_this_act < rares.min_battles):
		return &""
	return rares.roll(_side_rng("rare"), act)


## 現れた敵に変異を付ける。
func _mutate(tier: StringName) -> void:
	if tier == &"boss":
		if has_law(&"boss_mutation"):
			EnemyMutations.apply(enemies[0], mutations.roll_boss(_side_rng("mutation"), act))
		return
	if act == 1 and battles_this_act < mutations.min_battles:
		return
	var r := _side_rng("mutation")
	var left := mutations.max_per_battle[clampi(act - 1, 0, mutations.max_per_battle.size() - 1)]
	var more := rules.law_mutation_percent if has_law(&"mutation") else 0
	left += rules.law_mutation_count if more > 0 else 0
	for e in enemies:
		var ids := mutations.roll(r, act, tier, enemies.size(), more)
		if left > 0 and not ids.is_empty():
			EnemyMutations.apply(e, ids)
			left -= 1


func _enemy_by_id(id: StringName) -> EnemyData:
	for e in _enemies:
		if e.id == id:
			return e
	return null


## 強さを掛けた複製。元の定義は書き換えない。
static func _scaled(base: EnemyData, hp_percent: int, attack_percent: int) -> EnemyData:
	var e: EnemyData = base.duplicate(true)
	e.set_meta(&"scale", [hp_percent, attack_percent])
	e.max_hp = maxi(e.max_hp * hp_percent / 100, 1)
	for list: Array[EnemyActionData] in [e.actions, e.phase_actions]:
		for a in list:
			if a.kind in [&"attack", &"multi_attack", &"devour", &"count", &"mimic", &"guard"]:
				a.value = a.value * attack_percent / 100
	return e


## SlotGame.start_battle が呼ぶ。いっしょに現れた 2 体目以降。
func other_enemies(first: EnemyData) -> Array[EnemyData]:
	var out: Array[EnemyData] = []
	if not enemies.is_empty() and enemies[0] == first:
		out.assign(enemies.slice(1))
	return out


## SlotGame.start_battle が呼ぶ。最初の行動を並びのどこから始めるか。
func enemy_start_index(e: EnemyData) -> int:
	if e == null or not e.start_random or e.actions.is_empty():
		return 0
	return _world_rng("start").randi_range(0, e.actions.size() - 1)


func begin_battle(p_game: SlotGame = null) -> void:
	if p_game != null:
		game = p_game
	if screen != Screen.BATTLE or game == null:
		return
	if game.party != null:
		game.party.act = act
	if shared:
		game.rng.enemy.seed = _side_rng("ai").seed   # 敵の行動の選択も全員で同じにする
	game.start_battle(enemy, self)


## 戦闘の決着を取り込む。勝てば報酬へ、負ければ RUN_LOST。{ outcome, gold, hp }
func finish_battle(p_game: SlotGame = null) -> Dictionary:
	if p_game != null:
		game = p_game
	if screen != Screen.BATTLE or game == null or game.battle.outcome == Battle.Outcome.ONGOING:
		return {"ok": false}
	game.restore_reels()
	var b := game.battle
	var log := game.battle_log
	stats.battles += 1
	stats.dealt += int(log.get("dealt", 0))
	stats.taken += int(log.get("taken", 0))
	stats.spins += int(log.get("spins", 0))
	stats.max_chain = maxi(int(stats.max_chain), int(log.get("max_chain", 0)))
	stats.max_hit = maxi(int(stats.max_hit), int(log.get("max_hit", 0)))
	max_hp = b.player_max_hp
	hp = b.player_hp
	game.outside_battle = true
	battles_this_act += 1
	last_battle = {"outcome": b.outcome, "enemy": enemy.display_name, "turns": b.turn, "log": log.duplicate(), "rare": rare_encounter}
	_record_enemies(b)
	if wager != &"":
		wagers_left -= 1
	if b.outcome != Battle.Outcome.WIN:
		hp = 0
		screen = Screen.RUN_LOST
		_record_run_end()
		changed.emit()
		return {"ok": true, "outcome": b.outcome}
	if game.battle_mods.heal_after_battle > 0:
		hp = mini(hp + game.battle_mods.heal_after_battle, max_hp)
	var tier := enemy.tier
	var slain := b.units.filter(func(u: EnemyUnit) -> bool: return not u.fled)
	if tier == &"elite":
		stats.elites += 1
	if tier == &"boss":
		stats.bosses += 1
	var g := 0
	var kills: Array[Dictionary] = []
	for u in b.units:   # 逃げた敵のぶんも引いてから捨てる（続きの乱数を変えない）
		var n := rng.randi_range(u.data.gold_min, maxi(u.data.gold_min, u.data.gold_max)) / (1 if u.index == 0 else 2)
		if u.fled:
			continue
		var rank := b.overkill_rank(u)
		g += n * (100 + (b.overkill_rules.gold_percent[rank - 1] if rank > 0 else 0)) / 100
		if rank > 0:
			kills.append({"name": u.data.display_name, "rank": rank, "label": b.overkill_rules.labels[rank - 1], "percent": u.overkill * 100 / u.max_hp})
			stats["overkills"] = int(stats.get("overkills", 0)) + 1
	last_battle["overkills"] = kills
	last_battle["fled"] = b.units.size() - slain.size()
	if equipment_rules.staged and equipment_rules.growth == &"wins":
		_grow()
		_apply_equipment()
	_gain_drops(b)
	_earn_gear(b)
	g = g * (100 + game.gold_bonus_percent() + int(log.get("gold_percent", 0))) / 100
	_rewards = []
	_gain_gold(g)   # ゴールドは選ぶ余地がないので、その場で受け取る（画面は last_battle の gold を出す）
	match tier:
		&"normal":
			if rng.randi_range(0, 99) < rules.normal_relic_percent:
				_rewards.append(_relic_reward(rules.rarity_weights))
			if not slain.is_empty():
				_add_spoils(enemy.spoils)
			if wager == &"":
				_rewards.append(_boost_reward())
			else:
				var won := _wager_won(b, log)
				last_battle["wager"] = {"kind": wager, "won": won}
				var n := 1 + rules.wager_win_boosts if won else 0
				for i in n:
					_rewards.append(_boost_reward(i == 0) if i == 0 else {"kind": &"boost", "label": "", "description": "", "choices": [], "taken": false})
					_rewards[-1].label = "強化を 1 つ選ぶ（%d / %d）" % [i + 1, n]
		&"elite" when rules.quick_rewards:
			_rewards.append(_pick_reward("強敵の遺したものから 1 つ選ぶ", rules.elite_pick, rules.rarity_weights, rules.rare_reel_elite_percent))
			if collection != null and rules.elite_dust > 0:
				_add_material(equipment_rules.default_material, rules.elite_dust)
		&"elite":
			_rewards.append(_relic_reward(rules.rarity_weights))
			_rewards.append(_reel_reward(rules.evolve_elite_percent, rules.elite_reel_weights))
			if equipment_rules.manual_forge and rng.randi_range(0, 99) < equipment_rules.elite_drop_percent:
				_rewards.append(_equipment_choice_reward(1, equipment_rules.rarity_weights, &""))
			_offer_rare(rules.rare_reel_elite_percent)
		&"boss":
			var sid := _boss_set(enemy.id)
			if final_boss():
				pass
			elif rules.quick_rewards:
				var r := _pick_reward("幕の主の遺産から 1 つ選ぶ", rules.boss_pick, {&"uncommon": 50, &"rare": 50}, 100)
				var board := _board_choice()
				if not board.is_empty():
					r.choices.append(board)
				_rewards.append(r)
			else:   # 最後の幕の主を倒すとランが終わるので、使う場面のないレリック・装備・改造は出さない（D-129）
				_rewards.append(_relic_choice_reward())
				if equipment_rules.manual_forge:
					_rewards.append(_equipment_choice_reward(equipment_rules.boss_choices, equipment_rules.rarity_weights, sid))
				_offer_rare(100)
			_gain_material(sid)
	last_battle["gold"] = g
	wager = &""
	screen = Screen.REWARD
	if final_boss():
		_after_rewards()   # 選ぶものがないので、そのまま踏破の記録へ
	changed.emit()
	return {"ok": true, "outcome": b.outcome, "gold": g, "hp": hp}


## レア敵の特別な報酬。
func _add_spoils(spoils: Dictionary) -> void:
	if spoils.has(&"heal"):
		hp = mini(hp + max_hp * int(spoils[&"heal"]) / 100, max_hp)
	if spoils.has(&"relic"):
		_rewards.append(_relic_reward({&"uncommon": 60, &"rare": 40}))
	if spoils.has(&"relic_choice"):
		_rewards.append(_relic_choice_reward())
	if spoils.has(&"equipment"):
		_rewards.append(_equipment_choice_reward(int(spoils[&"equipment"]), {&"rare": 60, &"epic": 32, &"legendary": 8}, &""))


## 倒した敵の素材（永続）。変異した敵は必ず落とす。余りのダメージが大きいほど増える（1 戦の上限あり）。
func _gain_drops(b: Battle) -> void:
	if collection == null:
		return
	var r := _side_rng("drop")
	var o := b.overkill_rules
	var bonus_left := o.material_cap
	var got := {}
	for u in b.units:
		var roll := r.randi_range(0, 99)
		var rare_roll := r.randi_range(0, 99)
		if u.fled:
			continue
		var rank := b.overkill_rank(u)
		var bonus := mini(o.materials[rank - 1] if rank > 0 else 0, bonus_left)
		bonus_left -= bonus
		var boss := u.data.tier == &"boss"   # ボスの素材は _gain_material が渡す。ここでは余りのぶんだけ
		var n := bonus + (1 if not boss and (roll < u.data.material_percent or not u.data.mutations.is_empty()) else 0)
		if n > 0 and u.data.material != &"":
			got[u.data.material] = int(got.get(u.data.material, 0)) + n
		if rank >= o.labels.size() and rare_roll < o.rare_material_percent:
			got[equipment_rules.default_material] = int(got.get(equipment_rules.default_material, 0)) + 1
	for m: StringName in got:
		_add_material(m, int(got[m]))
	for u in b.units:
		if not u.fled and u.data.tier != &"boss" and u.data.material != &"" and (u.data.tier == &"elite" or u.data.rare or int(collection.enemy_record(u.data.id).kills) % equipment_rules.blueprint_kills == 0):
			_gain_blueprint(u.data.material)


func _add_material(id: StringName, n: int) -> void:
	collection.add_material(id, n)
	var list: Array = last_battle.get("materials", [])
	list.append({"id": id, "count": n, "label": equipment_rules.material_names.get(id, String(id))})
	last_battle["materials"] = list


## 素材を使う設計図のうち、まだ持っていないものを 1 つ得る。
func _gain_blueprint(material: StringName) -> void:
	var bp := collection.next_blueprint(loadout.catalog, material)
	if bp == &"":
		return
	collection.blueprints.append(bp)
	last_battle["blueprint"] = bp
	last_battle["blueprint_label"] = loadout.catalog.get_item(bp).display_name


## 図鑑の記録（勝っても負けても、出会ったぶんを残す）。
func _record_enemies(b: Battle) -> void:
	if collection == null:
		return
	for u in b.units:
		collection.record_enemy(u.data.id, not u.alive() and not u.fled, u.max_hit, u.data.mutations if not u.data.rare else [] as Array[StringName],
			u.parts_broken.keys(), b.overkill_rank(u))


# ---------------------------------------------------------------- 報酬

func rewards() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in _rewards:
		out.append(_public(r))
	return out


func take_reward(index: int, choice: int = -1) -> Dictionary:
	if screen != Screen.REWARD or index < 0 or index >= _rewards.size():
		return {"ok": false, "error": "受け取れる報酬がない"}
	var r: Dictionary = _rewards[index]
	if r.taken:
		return {"ok": false, "error": "受け取り済み"}
	var res := {"ok": true}
	match r.kind:
		&"gold":
			_gain_gold(int(r.amount))
		&"relic":
			_gain_relic(r.id)
		&"relic_choice", &"reel", &"equipment", &"boost", &"pick":
			var choices: Array = r.choices
			if choice < 0 or choice >= choices.size():
				return {"ok": false, "error": "選択肢を選んでいない"}
			var c: Dictionary = choices[choice]
			if r.kind == &"relic_choice" or c.get("kind", &"") == &"relic":
				_gain_relic(c.id)
				res["relic"] = c.id
			elif c.get("kind", &"") == &"board":
				_gain_board(c.id)
				res["board"] = c.id
			elif r.kind == &"equipment":
				_gain_equipment(c.id)
				res["equipment"] = c.id
			elif r.kind == &"boost":
				var done := BattleBoost.apply(self, c)
				if not done.ok:
					return done
				res["boost"] = c.duplicate()
				res["cells"] = done.cells
				if done.has("awakening"):
					res["awakening"] = done.awakening
			else:
				_pending_edit = c.duplicate(true)
				_pending_edit["source"] = &"battle_reward"
				res["reel_edit"] = _pending_edit.duplicate()
	r.taken = true
	_open_next_boost()
	if _rewards.all(func(x: Dictionary) -> bool: return x.taken) and _pending_edit.is_empty():
		_after_rewards()
	changed.emit()
	return res


## 賭けに勝ったあとの 2 回目からの強化は、前の 1 つを受け取ってから中身を決める（いまのリールに合わせるため）。
func _open_next_boost() -> void:
	for r: Dictionary in _rewards:
		if r.kind == &"boost" and not r.taken:
			if (r.choices as Array).is_empty():
				r.choices = _boost_reward(false).choices
				r.description = "選ぶとすぐに効く"
			return


func skip_rewards() -> void:
	if screen != Screen.REWARD:
		return
	_after_rewards()
	changed.emit()


## いまのマスが、最後の幕の主か。
func final_boss() -> bool:
	return act >= rules.acts and current_id >= 0 and map.node(current_id).get("type", &"") == &"boss"


func _after_rewards() -> void:
	if current_id < 0:
		screen = Screen.MAP
		return
	var n := map.node(current_id)
	if n.get("type", &"") == &"boss":
		if act >= rules.acts:
			screen = Screen.RUN_WON
			_record_run_end()
			return
		act += 1
		_open_stage()
		hp = mini(hp + (max_hp - hp) * rules.act_heal_percent / 100 * (rules.law_scar_percent if has_law(&"scar") else 100) / 100, max_hp)
		_start_act()
		return
	screen = Screen.MAP


## 次の幕へ進んだ: 装備の段階が上がる。見せる中身を fresh_awakening に置く。
func _open_stage() -> void:
	if not equipment_rules.staged:
		return
	_grow()
	var aw := _apply_equipment()
	var lines: PackedStringArray = loadout.growth_view()[loadout.stage].lines
	fresh_awakening = {"stage": loadout.stage, "lines": lines, "awakening": aw}


## 1 つ選んで終わる報酬。count = [レリック, リールの改造]。改造は、確率 rare_percent でレア改造、外れたら進化か特別な絵柄。
func _pick_reward(label: String, count: PackedInt32Array, weights: Dictionary, rare_percent: int) -> Dictionary:
	var choices := []
	var picked: Array[StringName] = []
	for i in count[0]:
		var id := relic_catalog.pick(rng, weights, _relics_out(), picked)
		if id == &"":
			id = relic_catalog.pick(rng, rules.rarity_weights, _relics_out(), picked)
		if id == &"":
			break
		picked.append(id)
		var e := relic_catalog.get_entry(id)
		choices.append({"id": id, "kind": &"relic", "label": e.label, "description": e.description, "rarity": e.rarity})
	var mods: Array = _rare_offers(count[1], "rare_reel") if _side_rng("rare_roll").randi_range(0, 99) < rare_percent else []
	if mods.size() < count[1]:
		for o: Dictionary in _reel_reward(rules.evolve_elite_percent, rules.elite_reel_weights).choices.slice(-(count[1] - mods.size())):
			mods.append(o)
	choices.append_array(mods)
	return {"kind": &"pick", "label": label, "description": "", "choices": choices, "taken": false}


## 幕の主が持つ魔導基板。制作してあるものを先に、無ければどれか 1 つ。付けられるのは 1 枚だけで、選ぶと入れ替わる。
func _board_choice() -> Dictionary:
	var cat := loadout.catalog
	var now := loadout.equipped(&"core_board")
	var pool := cat.ids.filter(func(id: StringName) -> bool: return cat.get_item(id).slot_kind == &"core_board" and (now == null or now.id != id))
	var made := pool.filter(func(id: StringName) -> bool: return collection != null and int(collection.owned.get(id, 0)) > 0)
	if not made.is_empty():
		pool = made
	if pool.is_empty():
		return {}
	var d := cat.describe(pool[_side_rng("board").randi_range(0, pool.size() - 1)])
	d["kind"] = &"board"
	if now != null:
		d["description"] = "%s（いまの「%s」と入れ替わる）" % [d.description, now.display_name]
	return d


func _gain_board(id: StringName) -> void:
	loadout.equip(loadout.add_item(id, &"run"), &"core_board")
	if collection != null:
		collection.see(id)
	_apply_equipment()


## 抽選に入れないレリック: 持っているものと、いまのリールでは効果の出ない共鳴のレリック。
func _relics_out() -> Array[StringName]:
	var out := relic_ids.duplicate()
	var have := {}
	if game != null:
		for d in ResonanceReport.spots(game.build.role_strips(), game.rules, game.resonance_rules):
			have.merge(d)
	for id in relic_catalog.ids:
		var r := relic_catalog.entries[id].res as BattleRelicData
		if r != null and r.needs_vertical != &"" and not (have.has(r.needs_vertical) or (r.needs_vertical == &"any" and not have.is_empty())):
			out.append(id)
	return out


func _relic_reward(weights: Dictionary) -> Dictionary:
	var id := relic_catalog.pick(rng, weights, _relics_out())
	if id == &"":
		return {"kind": &"gold", "amount": 50, "label": "50 ゴールド", "description": "（レリックが尽きた）", "taken": false}
	var e := relic_catalog.get_entry(id)
	return {"kind": &"relic", "id": id, "label": e.label, "description": e.description, "rarity": e.rarity, "taken": false}


func _relic_choice_reward() -> Dictionary:
	var choices := []
	var picked: Array[StringName] = []
	var w := {&"uncommon": 50, &"rare": 50}
	for i in rules.boss_relic_choices:
		var id := relic_catalog.pick(rng, w, _relics_out(), picked)
		if id == &"":
			id = relic_catalog.pick(rng, rules.rarity_weights, _relics_out(), picked)
		if id == &"":
			break
		picked.append(id)
		var e := relic_catalog.get_entry(id)
		choices.append({"id": id, "label": e.label, "description": e.description, "rarity": e.rarity})
	return {"kind": &"relic_choice", "label": "レリックを 1 つ選ぶ", "description": "", "choices": choices, "taken": false}


## ふつうの戦闘の報酬: 3 つから 1 つ選ぶと、その場で効く。進化が出たときは最後の品と入れ替える。
func _boost_reward(with_evolve: bool = true) -> Dictionary:
	var choices := BattleBoost.offers(self, rules.boost_choices)
	var evolved := _evolve_offers(rules.evolve_normal_percent if with_evolve else 0, "evolve")
	for i in evolved.size():
		choices[choices.size() - evolved.size() + i] = BattleBoost.from_evolve(self, evolved[i])
	return {"kind": &"boost", "label": "強化を 1 つ選ぶ", "description": "選ぶとすぐに効く", "choices": choices, "taken": false}


## weights が空なら、すべての種類から引く。
func _reel_reward(evolve_percent: int, weights: Dictionary = {}) -> Dictionary:
	var choices := []
	var seen := {}
	for i in rules.reel_reward_choices:
		for tries in 8:
			var o := _reel_offer(RunMap._weighted(weights, [], rng) if not weights.is_empty() else &"")
			var key := "%s:%s" % [o.op, o.get("arg", "")]
			if not seen.has(key):
				seen[key] = true
				choices.append(o)
				break
	# 進化: ほかの抽選をずらさないように別の系列で引き、最後の品と入れ替える（選ぶ数は増やさない）
	var evolved := _evolve_offers(evolve_percent, "evolve")
	for i in evolved.size():
		choices[choices.size() - evolved.size() + i] = evolved[i]
	return {"kind": &"reel", "label": "リールを改造する", "description": "1 つ選んで、リールのどこに施すかを決める", "choices": choices, "taken": false}


## いまのリールで進化できる絵柄から 1 つを選び、進化先を最大 2 つ返す（枝分かれなら 2 つから選べる）。確率 percent で起きる。
## 2 段目に進める絵柄があるときは、そちらを優先する（始めたビルドが完成へ向かうように）。
func _evolve_offers(percent: int, tag: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var r := _side_rng(tag)
	if game == null or r.randi_range(0, 99) >= percent:
		return out
	var cat := game.catalog
	var counts := {}   # 進化できる絵柄 → 枚数
	for reel in game.build.reels:
		for c: ReelCell in reel:
			if not c.is_locked and not cat.evolutions_of(c.symbol_id).is_empty():
				counts[c.symbol_id] = int(counts.get(c.symbol_id, 0)) + 1
	var deep := counts.keys().filter(func(id: StringName) -> bool: return cat.get_symbol(id).evolves_from != &"")
	if not deep.is_empty() and r.randi_range(0, 99) < rules.evolve_deep_percent:
		for id: StringName in counts.keys():
			if not deep.has(id):
				counts.erase(id)
	var from := RunMap._weighted(counts, [], r) if not counts.is_empty() else &""
	if from == &"":
		return out
	var into := cat.evolutions_of(from)
	while into.size() > 2:
		into.remove_at(r.randi_range(0, into.size() - 1))
	for id in into:
		var d := cat.get_symbol(id)
		out.append({"op": &"evolve", "arg": id, "kind": &"evolve", "label": "%s → %s" % [cat.get_symbol(from).display_name, d.display_name],
			"description": "【%sの系譜】%s（%d コマ）" % [d.evolve_path, d.description, game.build_rules.evolve_cells], "rarity": &"rare" if d.evolved_only else &"uncommon"})
	return out


## その絵柄を置けるリールがあるか（上限で置けない品は出さない・売らない）。
func _can_add(symbol: StringName) -> bool:
	return game == null or ReelBuildEditor.can_add(game.build, game.build_rules, game.rules, symbol)


## リール改造の品 1 つ。{ op, arg, kind, label, description }
func _reel_offer(kind: StringName = &"") -> Dictionary:
	if kind == &"":
		kind = RunMap._weighted(rules.reel_offer_weights, [], rng)
	var cat := game.catalog if game != null else ReelCatalog.load_default()
	match kind:
		&"add_special":
			var specials: Array = []
			for id: StringName in cat.symbols:
				var s: SymbolData = cat.symbols[id]
				if s.base_symbol != &"" and s.base_symbol != id and not s.evolved_only and _can_add(id):
					specials.append(id)
			specials.sort()
			if specials.is_empty():
				return _reel_offer(&"upgrade")
			var sid: StringName = specials[rng.randi_range(0, specials.size() - 1)]
			var sd: SymbolData = cat.symbols[sid]
			return {"op": &"add", "arg": sid, "kind": kind, "label": "%s を足す" % sd.display_name, "description": "3 本のリールに 1 コマずつ。%s" % sd.description}
		&"add_symbol":
			var syms := rules.add_symbols.filter(_can_add)
			if syms.is_empty():
				return _reel_offer(&"upgrade")
			var sym: StringName = syms[rng.randi_range(0, syms.size() - 1)]
			var nd: SymbolData = cat.get_symbol(sym)
			return {"op": &"add", "arg": sym, "kind": kind, "label": "%s を足す" % (nd.display_name if nd != null else String(sym)), "description": WILD_TEXT if sym == &"wild" else "3 本のリールに 1 コマずつ足す"}
		&"exchange":
			var into: Array = rules.add_symbols.filter(func(id: StringName) -> bool: return id != &"wild" and _can_add(id))
			if into.is_empty():
				return _reel_offer(&"upgrade")
			var ex: StringName = into[rng.randi_range(0, into.size() - 1)]
			return {"op": &"convert", "arg": ex, "kind": kind, "label": "%s に替える" % cat.get_symbol(ex).display_name, "description": "選んだコマを別の絵柄に替える。コマ数は変わらない"}
		&"remove":
			return {"op": &"remove", "arg": &"", "kind": kind, "label": "コマを 1 つ削る", "description": "いらない絵柄を減らして、狙いやすくする"}
		&"upgrade":
			return {"op": &"upgrade", "arg": &"", "kind": kind, "label": "絵柄を強化（3 本とも）", "description": "選んだコマと、ほかの 2 本の同じ絵柄 1 コマずつの効果 +25%（3 段まで）"}
		&"enchant":
			var ens: Array = cat.enchants.keys()
			ens.sort()
			var en: StringName = ens[rng.randi_range(0, ens.size() - 1)]
			var ed: EnchantData = cat.enchants[en]
			return {"op": &"enchant", "arg": en, "kind": kind, "label": "%s を刻む" % ed.display_name, "description": ed.description}
	return {"op": &"upgrade", "arg": &"", "kind": &"upgrade", "label": "絵柄を強化（3 本とも）", "description": ""}


## レア改造（強敵・ボス・宝箱）。確率 percent で、報酬に 1 つ足す。受け取らなくてもよい。
func _offer_rare(percent: int) -> void:
	if _side_rng("rare_roll").randi_range(0, 99) >= percent:
		return
	var choices := _rare_offers(rules.rare_reel_choices, "rare_reel")
	if not choices.is_empty():
		_rewards.append({"kind": &"reel", "label": "レア改造", "description": "リールの並びそのものを変える、特別な改造", "rarity": &"rare", "choices": choices, "taken": false})


## いまのリールに施せるレア改造を、種類が重ならないように count 個。抽選は別の系列で、ほかの抽選をずらさない。
func _rare_offers(count: int, tag: String, except: Array[StringName] = []) -> Array[Dictionary]:
	var r := _side_rng(tag)
	var left := rules.rare_reel_weights.duplicate()
	for k in except:
		left.erase(k)
	var out: Array[Dictionary] = []
	while out.size() < count and not left.is_empty():
		var kind: StringName = RunMap._weighted(left, [], r)
		left.erase(kind)
		var arg: StringName = rules.add_symbols[r.randi_range(0, rules.add_symbols.size() - 1)] if kind == &"convert" else &""
		if _rare_possible(kind, arg):
			out.append(_rare_offer(kind, arg))
	return out


func _rare_offer(kind: StringName, arg: StringName) -> Dictionary:
	var br := game.build_rules if game != null else SymbolEffects.RULES
	var text: Array = {
		&"duplicate": ["複製", "選んだコマを、強化ごと隣に 1 つ増やす（共鳴刻印は写らない）"],
		&"align": ["整列", "同じ絵柄を、選んだコマの隣へ最大 3 つまで集める。枚数は変わらない"],
		&"transplant": ["移植", "コマを 1 つ、別のリールの好きな場所へ移す"],
		&"engrave": ["共鳴刻印", "同じ絵柄が並ぶ 3 マスに刻む。その 3 マスの共鳴の効果 +%d%%" % br.seal_strength],
		&"gild": ["黄金化", "そのコマが揃うと、効果 +%d%% と戦闘後のゴールド +%d%%" % [br.golden_power, br.golden_gold]],
		&"convert": ["変換", "選んだコマを別の絵柄に変える"],
	}[kind]
	var label: String = text[0]
	if kind == &"convert":
		var d := (game.catalog if game != null else ReelCatalog.load_default()).get_symbol(arg)
		label = "%sに変換" % (d.display_name if d != null else String(arg))
	return {"op": kind, "arg": arg, "kind": kind, "label": label, "description": text[1], "rarity": &"rare", "rare": true}


## その改造を施せる場所が 1 つでもあるか（報酬や代金を無駄にさせない）。
func _rare_possible(op: StringName, arg: StringName) -> bool:
	if game == null:
		return op != &"engrave"
	var ed := ReelBuildEditor.new(game.build_rules, game.rules, game.base_config)
	ed.begin(game.build, &"debug", false)
	ed.ops_left = -1
	ed.rare = true
	for r in game.build.reel_count():
		for i in game.build.length(r):
			var target := {"reel": r, "index": i}
			if op == &"transplant":
				target = {"from_reel": r, "from_index": i, "reel": (r + 1) % game.build.reel_count(), "at": 0}
			if ReelEditSession.apply_op(ed, op, arg, target).ok:
				return true
	return false


# ---------------------------------------------------------------- ショップ

func _make_shop() -> void:
	_shop = []
	var picked: Array[StringName] = []
	var pct := 100 + (game.battle_mods.shop_price_percent if game != null else 0) + (rules.law_price_percent if has_law(&"price") else 0)
	for i in rules.shop_relics:
		var id := relic_catalog.pick(rng, rules.rarity_weights, _relics_out(), picked)
		if id == &"":
			break
		picked.append(id)
		var e := relic_catalog.get_entry(id)
		_shop.append({"kind": &"relic", "id": id, "label": e.label, "description": e.description, "rarity": e.rarity,
			"price": _price(int(rules.relic_price.get(e.rarity, 150)), pct), "sold": false})
	for kind in rules.shop_reel_kinds:
		var o := _reel_offer(kind)
		var base := int(rules.reel_offer_price.get(o.kind, 60))
		if o.kind == &"remove":
			base += rules.remove_price_step * _remove_bought
		o["price"] = _price(base, pct)
		o["sold"] = false
		o["kind_offer"] = o.kind
		o["kind"] = &"reel"
		_shop.append(o)
	var evolved := _evolve_offers(rules.evolve_shop_percent, "evolve_shop")
	if not evolved.is_empty():   # リール改造の最後の 1 枠と入れ替える
		var o := evolved[_side_rng("evolve_pick").randi_range(0, evolved.size() - 1)]
		o["price"] = maxi(rules.evolve_price[1 if o.rarity == &"rare" else 0] * pct / 100, 1)
		o["sold"] = false
		o["kind_offer"] = o.kind
		o["kind"] = &"reel"
		_shop[_shop.size() - 1] = o
	var rare := _rare_offers(1, "rare_shop", [&"convert"])   # 絵柄の交換は、ふつうの品で並ぶ
	if not rare.is_empty():
		var o := rare[0]
		o["price"] = maxi(int(rules.rare_reel_price.get(o.kind, 140)) * pct / 100, 1)
		o["sold"] = false
		o["kind_offer"] = o.kind
		o["kind"] = &"reel"
		_shop.append(o)
	var eq_picked: Array = []
	for i in equipment_rules.shop_count if equipment_rules.manual_forge else 0:
		var eid := loadout.catalog.pick(rng, equipment_rules.rarity_weights, &"", &"", eq_picked)
		if eid == &"":
			break
		eq_picked.append(eid)
		var d := loadout.catalog.describe(eid)
		d["kind"] = &"equipment"
		d["price"] = _price(int(equipment_rules.price.get(d.rarity, 150)), pct)
		d["sold"] = false
		_shop.append(d)
	_shop.append({"kind": &"heal", "label": "回復の霊薬", "description": "最大 HP の %d%% を回復" % rules.shop_heal_percent,
		"price": _price(rules.shop_heal_price, pct), "sold": false})


func _price(base: int, pct: int) -> int:
	var j := rules.price_jitter_percent
	var p := base * (100 + rng.randi_range(-j, j)) / 100
	return maxi(p * pct / 100, 1)


func shop_items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for it in _shop:
		var d := _public(it)
		d["affordable"] = gold >= int(it.price) and not it.sold
		out.append(d)
	return out


func buy(index: int) -> Dictionary:
	if screen != Screen.SHOP or index < 0 or index >= _shop.size():
		return {"ok": false, "error": "買えるものがない"}
	var it: Dictionary = _shop[index]
	if it.sold:
		return {"ok": false, "error": "売り切れ"}
	if gold < int(it.price):
		return {"ok": false, "error": "ゴールドが足りない"}
	if it.kind == &"reel" and it.get("rare", false) and not _rare_possible(it.op, it.arg):
		return {"ok": false, "error": "いまのリールには施せる場所がない"}
	if it.kind == &"reel" and it.op == &"add" and not _can_add(it.arg):
		return {"ok": false, "error": "どのリールも上限で、もう置けない"}
	var res := {"ok": true}
	match it.kind:
		&"relic":
			_gain_relic(it.id)
		&"heal":
			hp = mini(hp + max_hp * rules.shop_heal_percent / 100, max_hp)
		&"equipment":
			_gain_equipment(it.id)
			res["equipment"] = it.id
		&"reel":
			_pending_edit = {"op": it.op, "arg": it.arg, "kind": it.kind_offer, "label": it.label, "description": it.description, "source": &"shop", "rare": it.get("rare", false)}
			res["reel_edit"] = _pending_edit.duplicate()
			if it.kind_offer == &"remove":
				_remove_bought += 1
	gold -= int(it.price)
	it.sold = true
	changed.emit()
	return res


## SHOP / REST / EVENT / TRIAL / WORKSHOP を出てマップへ。
func leave() -> void:
	if screen in [Screen.SHOP, Screen.REST, Screen.EVENT, Screen.TRIAL, Screen.WORKSHOP]:
		screen = Screen.MAP
		changed.emit()


# ---------------------------------------------------------------- 休憩

func rest_options() -> Array[Dictionary]:
	var out: Array[Dictionary] = [
		{"kind": &"heal", "label": "休む", "description": "最大 HP の %d%% を回復（%d）" % [rules.rest_heal_percent, max_hp * rules.rest_heal_percent / 100], "enabled": not _rest_done},
		{"kind": &"upgrade", "label": "鍛える", "description": "同じ絵柄を 3 本のリールで 1 コマずつ強化（+25%）", "enabled": not _rest_done},
		{"kind": &"forge", "label": "部位を鍛える", "description": "装備のスロットを 1 つ選んで、部位強化 +%d（無料）" % equipment_rules.rest_upgrade_levels,
			"enabled": not _rest_done and equipment_rules.upgradable_slots.any(func(s: StringName) -> bool: return loadout.can_upgrade(s))},
		{"kind": &"arrange", "label": "リールを整える", "description": "コマを好きに入れ替える。自動の並べ替えもできる", "enabled": not _rest_done and game != null},
	]
	return out.filter(func(o: Dictionary) -> bool: return o.kind != &"forge" or equipment_rules.manual_forge)


## 整備所の並べ替えの代金: つながり（隣り合う同じ絵柄とシナジー）が増えたぶん × 1 つの値段。
static func arrange_cost(p_game: SlotGame, before: ReelBuild, after: ReelBuild) -> int:
	return maxi(AutoPlacer.bonds_of(p_game, after) - AutoPlacer.bonds_of(p_game, before), 0) * p_game.build_rules.workshop_bond_price


## kind が forge のときは slot（強化するスロット）が要る。
func rest(kind: StringName, slot: StringName = &"") -> Dictionary:
	if screen != Screen.REST or _rest_done:
		return {"ok": false, "error": "休憩はもう済んだ"}
	var res := {"ok": true}
	match kind:
		&"forge" when equipment_rules.manual_forge:
			if slot == &"":
				slot = _weakest_slot()
			if not loadout.can_upgrade(slot):
				return {"ok": false, "error": "そのスロットは鍛えられない"}
			for i in equipment_rules.rest_upgrade_levels:
				if loadout.can_upgrade(slot):
					loadout.upgrade(slot)
			_with_awakening(res, _apply_equipment())
			res["level"] = loadout.upgrades[slot]
		&"heal":
			hp = mini(hp + max_hp * rules.rest_heal_percent / 100, max_hp)
		&"upgrade":
			_pending_edit = {"op": &"upgrade", "arg": &"", "kind": &"upgrade", "label": "絵柄を強化（3 本とも）", "description": "", "source": &"smith"}
			res["reel_edit"] = _pending_edit.duplicate()
		&"arrange":
			_pending_edit = {"op": &"arrange", "arg": &"", "kind": &"arrange", "label": "リールを整える", "description": "", "source": &"workshop"}
			res["reel_edit"] = _pending_edit.duplicate()
		_:
			return {"ok": false, "error": "知らない休み方"}
	_rest_done = true
	screen = Screen.MAP
	changed.emit()
	return res


# ---------------------------------------------------------------- 工房

## リールの改造を 1 つ、代金なしで選ぶ。
func workshop_options() -> Array[Dictionary]:
	return [
		{"kind": &"upgrade", "label": "強化する", "description": "コマを %d つ選び、同じ絵柄を 3 本のリールで 1 段ずつ強化（1 段で +25%%）" % rules.workshop_upgrades, "enabled": true},
		{"kind": &"remove", "label": "削る", "description": "いらないコマを 1 つ取り除く", "enabled": _rare_possible(&"remove", &"")},
		{"kind": &"duplicate", "label": "複製する", "description": "選んだコマを、強化ごと隣に 1 つ増やす", "enabled": _rare_possible(&"duplicate", &"")},
	]


func workshop(kind: StringName) -> Dictionary:
	if screen != Screen.WORKSHOP:
		return {"ok": false, "error": "いまは工房にいない"}
	if not workshop_options().any(func(o: Dictionary) -> bool: return o.kind == kind and o.enabled):
		return {"ok": false, "error": "その改造は施せない"}
	_pending_edit = _rare_offer(kind, &"") if kind == &"duplicate" else _reel_offer(kind)
	_pending_edit["source"] = &"smith"
	if kind == &"upgrade" and rules.workshop_upgrades > 1:
		_pending_edit["repeat"] = rules.workshop_upgrades
		_pending_edit["label"] = "絵柄を強化（あと %d 回）" % rules.workshop_upgrades
	screen = Screen.MAP
	changed.emit()
	return {"ok": true, "reel_edit": _pending_edit.duplicate()}


# ---------------------------------------------------------------- 目押しの試練

## 狙う絵柄: 3 本のリールすべてにある、ふつうの役から。回転ごとに変える。
func _trial_symbols() -> Array:
	var pool: Array[String] = []
	if game != null:
		for role in rules.add_symbols:
			if role != &"wild" and range(game.build.reel_count()).all(func(r: int) -> bool: return int(game.build.role_counts(r).get(role, 0)) > 0):
				pool.append(String(role))
	if pool.is_empty():
		pool = ["sword"]
	var r := _side_rng("trial")
	var out := []
	var left: Array[String] = []
	for i in rules.trial_spins:
		if left.is_empty():
			left = pool.duplicate()
		out.append(left.pop_at(r.randi_range(0, left.size() - 1)))
	return out


## { spins, spin: 終えた回転の数, symbol: 次に狙う絵柄, grades, lined: 回転ごとに狙った絵柄がそろったか, points, perfects, done, result_text, tiers: [{ need, text, reached }] }
func trial_view() -> Dictionary:
	if _trial.is_empty():
		return {}
	var points := _trial_points()
	var tiers := []
	for t in rules.trial_tiers:
		tiers.append({"need": int(t.need), "text": trial_tier_text(t), "reached": points >= int(t.need)})
	var spin: int = _trial.grades.size()
	var symbols: Array = _trial.symbols
	return {"spins": symbols.size(), "spin": spin, "symbol": StringName(symbols[mini(spin, symbols.size() - 1)]), "grades": _trial.grades.duplicate(true), "lined": _trial_lined(),
		"points": points, "perfects": _trial_perfects(), "done": spin >= symbols.size(), "result_text": _trial.reward, "tiers": tiers}


static func trial_tier_text(t: Dictionary) -> String:
	var parts := PackedStringArray()
	if t.has("relic"):
		parts.append("珍しいレリック" if StringName(t.relic) == &"rare" else "レリック")
	if int(t.get("gold", 0)) > 0:
		parts.append("%d ゴールド" % int(t.gold))
	return " ＋ ".join(parts)


func _trial_perfects() -> int:
	var n := 0
	for spin: Array in _trial.grades:
		for g in spin:
			n += 1 if int(g) == 0 else 0
	return n


## 回転ごとに、狙った絵柄がそろったか。以前のセーブの途中の試練には記録が無いので、そろわなかった扱いにする。
func _trial_lined() -> Array:
	var out: Array = _trial.get("lined", []).duplicate()
	while out.size() < _trial.grades.size():
		out.append(false)
	return out


## 止めた評価の点数（RunRules.trial_points）と、そろえた回転の点数（trial_line_points）の合計。報酬はこれで決まる。
func _trial_points() -> int:
	var n: int = _trial_lined().count(true) * rules.trial_line_points
	for spin: Array in _trial.grades:
		for g in spin:
			n += rules.trial_points[clampi(int(g), 0, rules.trial_points.size() - 1)]
	return n


## 1 回転の結果（リールごとの評価。0 が PERFECT）と、狙った絵柄が有効ラインにそろったかを記録する。最後の回転なら、その場で報酬が入る。
func record_trial_spin(grades: Array, lined: bool = false) -> Dictionary:
	if screen != Screen.TRIAL or _trial.is_empty() or trial_view().done:
		return {"ok": false, "error": "試練は終わっている"}
	var before := _trial_lined()
	before.append(lined)
	_trial.lined = before
	_trial.grades.append(grades.duplicate())
	var res := {"ok": true, "done": false}
	if _trial.grades.size() >= _trial.symbols.size():
		var points := _trial_points()
		var best := {}
		for t in rules.trial_tiers:
			if points >= int(t.need):
				best = t
		var eff := best.duplicate()
		eff.erase("need")
		res = _apply_effects(eff, &"event")
		res["done"] = true
		var gains := PackedStringArray()
		if res.has("gain_label"):
			gains.append(res.gain_label)
		if int(best.get("gold", 0)) > 0:
			gains.append("%d ゴールド" % int(best.gold))
		_trial.reward = "%s を手に入れた。" % "と、".join(gains)
	changed.emit()
	return res


# ---------------------------------------------------------------- イベント

func _pick_event() -> EventData:
	var pool: Array[EventData] = []
	for e in _events:
		if not e.page and (e.acts.is_empty() or e.acts.has(act)) and not _seen_events.has(e.id):
			pool.append(e)
	if pool.is_empty():
		_seen_events.clear()
		for e in _events:
			if not e.page and (e.acts.is_empty() or e.acts.has(act)):
				pool.append(e)
	var ev: EventData = pool[_world_rng("event").randi_range(0, pool.size() - 1)]
	_seen_events.append(ev.id)
	return ev


func _event_by_id(id: StringName) -> EventData:
	for e in _events:
		if e.id == id:
			return e
	return null


func event_view() -> Dictionary:
	if _event == null:
		return {}
	var opts := []
	for o: Dictionary in _event.options:
		opts.append({"label": o.get("label", ""), "description": o.get("description", ""),
			"enabled": _event_result == "" and gold >= int(o.get("cost_gold", 0))})
	return {"id": _event.id, "title": _event.title, "text": _event.text, "options": opts, "result_text": _event_result}


func choose_event(index: int) -> Dictionary:
	if screen != Screen.EVENT or _event == null or _event_result != "":
		return {"ok": false, "error": "選べない"}
	if index < 0 or index >= _event.options.size():
		return {"ok": false, "error": "選択肢がない"}
	var o: Dictionary = _event.options[index]
	if gold < int(o.get("cost_gold", 0)):
		return {"ok": false, "error": "ゴールドが足りない"}
	var eff: Dictionary = o.get("effects", {})
	if o.has("chance") and rng.randi_range(0, 99) >= int(o.chance):
		eff = o.get("fail", {})
	var res := _apply_effects(eff, &"event")
	if eff.has("next"):   # 続きの場面へ。まだ選び終わっていない
		var page := _event_by_id(StringName(eff.next))
		if page != null:
			_event = page
			res["next"] = page.id
			res["result_text"] = ""
			changed.emit()
			return res
	_event_result = String(eff.get("text", ""))
	if res.has("gain_label"):
		_event_result += "\n%s を手に入れた。" % res.gain_label
	if _event_result == "":
		_event_result = "（何も起きなかった）"
	res["result_text"] = _event_result
	if hp <= 0:
		hp = 0
		screen = Screen.RUN_LOST
		_record_run_end()
	changed.emit()
	return res


func _apply_effects(eff: Dictionary, source: StringName) -> Dictionary:
	var res := {"ok": true}
	if eff.has("gold"):
		gold = maxi(gold + int(eff.gold), 0)
	if eff.has("max_hp"):
		var d := int(eff.max_hp)
		if game != null:
			game.run_max_hp_bonus += d
			max_hp = game.player_max_hp()
		else:
			max_hp += d
		hp = clampi(hp + maxi(d, 0), 0, max_hp)
	if eff.has("hp"):
		hp = clampi(hp + int(eff.hp), 0, max_hp)
	if eff.has("heal_percent"):
		hp = mini(hp + max_hp * int(eff.heal_percent) / 100, max_hp)
	if eff.has("relic"):
		var w: Dictionary = rules.rarity_weights if StringName(eff.relic) != &"rare" else {&"rare": 1}
		var id := relic_catalog.pick(rng, w, _relics_out())
		if id == &"":
			id = relic_catalog.pick(rng, rules.rarity_weights, _relics_out())
		if id != &"":
			_gain_relic(id)
			res["relic"] = id
			res["gain_label"] = "レリック「%s」" % relic_catalog.get_entry(id).label
	if eff.has("equipment"):
		var w := equipment_rules.rarity_weights.duplicate()
		if StringName(eff.equipment) == &"rare":
			w.erase(&"common")
		var eid := loadout.catalog.pick(rng, w)
		if eid != &"":
			_gain_equipment(eid)
			res["equipment"] = eid
			res["gain_label"] = "装備「%s」" % loadout.catalog.describe(eid).label
	if eff.has("forge"):
		for i in int(eff.forge):
			var slot := _weakest_slot()
			if slot != &"":
				loadout.upgrade(slot)
		_with_awakening(res, _apply_equipment())
	if eff.has("setting") and game != null:
		game.change_setting(int(eff.setting), source)
	if eff.has("reel_op"):
		_pending_edit = {}
		if eff.reel_op == "evolve":
			var evolved := _evolve_offers(100, "event_evolve")
			_pending_edit = evolved[0] if not evolved.is_empty() else _reel_offer(&"upgrade")
		else:
			_pending_edit = _reel_offer(StringName(eff.reel_op))
		_pending_edit["source"] = source
		res["reel_edit"] = _pending_edit.duplicate()
	if eff.has("rare_op"):
		var op := StringName(eff.rare_op)
		_pending_edit = _rare_offer(op, &"") if _rare_possible(op, &"") else _reel_offer(&"upgrade")
		_pending_edit["source"] = source
		res["reel_edit"] = _pending_edit.duplicate()
	return res


# ---------------------------------------------------------------- リール改造

func pending_reel_edit() -> Dictionary:
	return _pending_edit.duplicate()


## 改造待ちの操作を、プレイヤーが選んだ位置に施して確定する。target = { reel, index }（add は { reel, at }）。
func apply_reel_edit(p_game: SlotGame, target: Dictionary) -> Dictionary:
	if p_game != null:
		game = p_game
	if _pending_edit.is_empty() or game == null:
		return {"ok": false, "error": "改造待ちの操作がない"}
	game.outside_battle = true
	var ed := game.begin_reel_edit(StringName(_pending_edit.get("source", &"event")))
	if ed == null:
		return {"ok": false, "error": "いまは改造できない"}
	ed.rare = bool(_pending_edit.get("rare", false))
	var r := ReelEditSession.apply_op(ed, StringName(_pending_edit.op), StringName(_pending_edit.get("arg", &"")), target)
	if not r.ok:
		ed.cancel()
		return r
	return commit_reel_editor(game, ed)


## リール編集画面で組んだ下書きを確定する。改造待ちの操作と同じ種類・同じ品を 1 回だけ施したもの（整備所は、入れ替えだけを何回でも）しか受け付けない。
func commit_reel_editor(p_game: SlotGame, ed: ReelBuildEditor) -> Dictionary:
	if _pending_edit.is_empty() or p_game == null or not ed.is_open():
		return {"ok": false, "error": "改造待ちの操作がない"}
	var h: Dictionary = ed.history[0] if ed.history.size() == 1 else {}
	var cost := 0
	if _pending_edit.op == "arrange":   # 整備所: 入れ替えだけ
		if ed.history.is_empty() or not ed.history.all(func(x: Dictionary) -> bool: return x.op == &"swap"):
			return {"ok": false, "error": "整備所では、コマの入れ替えだけができる"}
		cost = arrange_cost(p_game, p_game.build, ed.draft)
		if cost > gold:
			return {"ok": false, "error": "ゴールドが足りない（つながりを増やす代金 %d）" % cost}
	elif h.is_empty() or h.op != StringName(_pending_edit.op) \
			or StringName(h.get("symbol", h.get("enchant", &""))) != StringName(_pending_edit.get("arg", &"")):
		return {"ok": false, "error": "改造の内容が、選んだ品と違う"}
	game = p_game
	var c := game.commit_reel_edit(ed)
	if not c.ok:
		return c
	gold -= cost
	var again := int(_pending_edit.get("repeat", 1)) - 1
	if again > 0:   # 工房の強化: 同じ改造をもう一度
		_pending_edit["repeat"] = again
		_pending_edit["label"] = "絵柄を強化（あと %d 回）" % again
		changed.emit()
		return {"ok": true}
	_pending_edit = {}
	if screen == Screen.REWARD and _rewards.all(func(x: Dictionary) -> bool: return x.taken):
		_after_rewards()
	changed.emit()
	return {"ok": true}


## 改造をやめる（報酬・代金は戻らない）。
func cancel_reel_edit() -> void:
	_pending_edit = {}
	if screen == Screen.REWARD and _rewards.all(func(x: Dictionary) -> bool: return x.taken):
		_after_rewards()
	changed.emit()


# ---------------------------------------------------------------- 装備

## 装備の画面用の状態（Loadout.view()）。
func equipment_view() -> Dictionary:
	var v := loadout.view()
	v["can_change"] = can_change_equipment()
	v["can_buy_upgrade"] = screen == Screen.SHOP and equipment_rules.manual_forge
	v["series_change_cost"] = equipment_rules.series_change_gold
	var series := []
	for sid in loadout.catalog.sets:
		series.append({"id": sid, "label": (loadout.catalog.sets[sid] as EquipmentSetData).display_name})
	v["series"] = series
	return v


## ランの中で付け替え・分解ができるか。永続装備の決まりでは、選ぶのは出発の前だけ。
func can_change_equipment() -> bool:
	return equipment_rules.manual_forge and screen != Screen.BATTLE and screen != Screen.RUN_WON and screen != Screen.RUN_LOST


func equip(index: int, slot: StringName) -> Dictionary:
	if not can_change_equipment():
		return {"ok": false, "error": "いまは付け替えられない"}
	var r := loadout.equip(index, slot)
	if r.ok:
		_with_awakening(r, _apply_equipment())
		changed.emit()
	return r


func _with_awakening(r: Dictionary, aw: Dictionary) -> Dictionary:
	if not aw.is_empty():
		r["awakening"] = aw
	return r


## 鍛冶屋のシリーズ変更（ショップで、ゴールド。ラン内だけ）。
func change_series(index: int, set_id: StringName) -> Dictionary:
	if screen != Screen.SHOP or not equipment_rules.manual_forge:
		return {"ok": false, "error": "シリーズの変更はショップで"}
	var cost := equipment_rules.series_change_gold
	if gold < cost:
		return {"ok": false, "error": "ゴールドが足りない"}
	var r := loadout.change_series(index, set_id)
	if not r.ok:
		return r
	gold -= cost
	r["cost"] = cost
	_with_awakening(r, _apply_equipment())
	changed.emit()
	return r


func unequip(slot: StringName) -> Dictionary:
	if not can_change_equipment():
		return {"ok": false, "error": "いまは外せない"}
	if slot == &"cabinet":
		return {"ok": false, "error": "筐体は外せない（付け替えはできる）"}
	loadout.unequip(slot)
	_awakening_type = loadout.awakening().type
	_apply_equipment()
	changed.emit()
	return {"ok": true}


func discard_equipment(index: int) -> Dictionary:
	if not can_change_equipment():
		return {"ok": false, "error": "いまは分解できない"}
	if index >= 0 and index < loadout.items.size() and loadout.items[index].origin == &"starter":
		return {"ok": false, "error": "初期の筐体は分解できない"}
	var r := loadout.discard(index)
	if r.ok:
		changed.emit()
	return r


## ショップで部位強化をゴールドで買う。
func buy_upgrade(slot: StringName) -> Dictionary:
	if screen != Screen.SHOP or not equipment_rules.manual_forge:
		return {"ok": false, "error": "強化はショップか休憩で"}
	var cost := loadout.upgrade_cost(slot)
	if cost < 0:
		return {"ok": false, "error": "これ以上強化できない"}
	if gold < cost:
		return {"ok": false, "error": "ゴールドが足りない"}
	gold -= cost
	loadout.upgrade(slot)
	var r := {"ok": true, "level": loadout.upgrades[slot], "cost": cost}
	_with_awakening(r, _apply_equipment())
	changed.emit()
	return r


## 装備を手持ちに入れる。空いている合うスロットがあれば付ける（筐体は付け替えない）。
func _gain_equipment(id: StringName) -> void:
	var e := loadout.catalog.get_item(id)
	if e == null:
		return
	var i := loadout.add_item(id, &"run")
	if collection != null:
		collection.see(id)
	var slot := _free_slot(e.slot_kind)
	if slot != &"" and loadout.equipped(slot) == null:
		loadout.equip(i, slot)
		_apply_equipment()


## その部位で空いているスロット（無ければ最初のスロット）。
func _free_slot(kind: StringName) -> StringName:
	var first: StringName = &""
	for s in equipment_rules.slots:
		if equipment_rules.slot_kind_of(s) != kind:
			continue
		if first == &"":
			first = s
		if loadout.equipped(s) == null:
			return s
	return first


## 効果を SlotGame へ入れる。覚醒の型が変わって新しく覚醒したら、その覚醒 { type, label, texts } を返す（演出の合図）。
func _apply_equipment() -> Dictionary:
	var aw := loadout.awakening()
	var changed_aw: Dictionary = {}
	if aw.type != _awakening_type:
		_awakening_type = aw.type
		if aw.type != &"none":
			changed_aw = {"type": aw.type, "label": aw.label, "texts": aw.texts}
	if game == null:
		return changed_aw
	game.awaken_styles = loadout.awaken_styles()
	game.set_equipment_effects(loadout.active_effects() + _vow_effects())
	var after := game.player_max_hp()
	if after > max_hp:
		hp += after - max_hp
	max_hp = after
	hp = clampi(hp, 1, max_hp)
	return changed_aw


## 「懸ける」で下がった効果の合計（%）。
func lean_cut(role: StringName) -> int:
	return leans.values().count(role) * rules.lean_cut_percent


## 「懸ける」の代償と作戦札を、レリックと同じ形の効果にする。
func _vow_effects() -> Array[Resource]:
	var out: Array[Resource] = []
	if leans.is_empty() and tactics.is_empty():
		return out
	var d := BattleRelicData.new()
	d.id = &"vows"
	for up: StringName in leans:
		d.role_power_bonus[leans[up]] = -lean_cut(leans[up])
	d.combo_strike_bonus = tactics.duplicate()
	out.append(d)
	return out


## セーブ用に、名前（StringName）をただの文字にする。
static func _plain(d: Dictionary) -> Dictionary:
	var out := {}
	for k: Variant in d:
		out[String(k)] = String(d[k]) if d[k] is StringName else d[k]
	return out


func _equipment_choice_reward(n: int, weights: Dictionary, prefer_set: StringName) -> Dictionary:
	var choices := []
	var picked: Array = []
	for i in n:
		var id := loadout.catalog.pick(rng, weights, &"", prefer_set, picked)
		if id == &"":
			id = loadout.catalog.pick(rng, equipment_rules.rarity_weights, &"", prefer_set, picked)
		if id == &"":
			break
		picked.append(id)
		choices.append(loadout.catalog.describe(id))
	var label := "装備を 1 つ選ぶ" if choices.size() > 1 else "装備"
	return {"kind": &"equipment", "label": label, "description": "", "choices": choices, "taken": false}


func _boss_set(enemy_id: StringName) -> StringName:
	for sid in loadout.catalog.sets:
		if (loadout.catalog.sets[sid] as EquipmentSetData).boss_ids.has(enemy_id):
			return sid
	return &""


func _gain_material(set_id: StringName) -> void:
	if collection == null:
		return
	var mat := equipment_rules.default_material
	if set_id != &"":
		mat = (loadout.catalog.sets[set_id] as EquipmentSetData).material_id
	var n := equipment_rules.staged_boss_material if equipment_rules.staged else equipment_rules.boss_material + (equipment_rules.no_bring_material_bonus if no_bring else 0)
	_add_material(mat, n)
	last_battle["material"] = mat
	last_battle["material_count"] = n
	last_battle["material_label"] = equipment_rules.material_names.get(mat, String(mat))
	_gain_blueprint(mat)


func _record_run_end() -> void:
	if collection == null or _run_end_recorded:
		return
	_run_end_recorded = true
	collection.runs += 1
	if screen == Screen.RUN_WON:
		collection.clears += 1
		opened_depth = collection.clear_depth(character_id, depth, rules.depth_max)
	for it in loadout.items:
		collection.see(it.id)


# ---------------------------------------------------------------- レリック・ゴールド

func relics() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in relic_ids:
		var e := relic_catalog.get_entry(id)
		out.append({"id": id, "label": e.get("label", String(id)), "description": e.get("description", ""), "kind": e.get("kind", &""), "rarity": e.get("rarity", &"common")})
	var board := loadout.equipped(&"core_board")
	if board != null:
		out.append({"id": board.id, "label": board.display_name, "description": board.description, "kind": &"board", "rarity": board.rarity})
	if game != null:
		for up: StringName in leans:
			out.append({"id": &"lean", "label": "%sに懸ける" % SpinAction.NAMES.get(up, ""), "description": "%sをまとめて強化した。代わりに%sの効果 −%d%%" % [SpinAction.NAMES.get(up, ""), SpinAction.NAMES.get(leans[up], ""), rules.lean_cut_percent], "kind": &"vow", "rarity": &"common"})
		for id: StringName in tactics:
			var c := game.stock.rules.combo(id)
			if c != null:
				out.append({"id": &"tactic", "label": "作戦「%s」" % c.label, "description": "%s。この一撃が %s" % [c.description, BattleBoost.power_text(int(tactics[id]))], "kind": &"vow", "rarity": &"common"})
	return out


func _gain_gold(n: int) -> void:
	gold += n
	stats.gold_earned = int(stats.get("gold_earned", 0)) + n


func _gain_relic(id: StringName) -> void:
	if relic_ids.has(id) or not relic_catalog.has(id):
		return
	relic_ids.append(id)
	_apply_relic(id)


func _apply_relic(id: StringName) -> void:
	if game == null:
		return
	var e := relic_catalog.get_entry(id)
	var before := game.player_max_hp()
	match e.kind:
		&"battle":
			game.add_battle_relic(e.res)
		&"rush":
			game.add_rush_relic(e.res)
		&"time":
			game.add_time_relic(e.res)
	var after := game.player_max_hp()
	max_hp = after
	hp = clampi(hp + maxi(after - before, 0), 1, max_hp)


# ---------------------------------------------------------------- セーブ

func to_dict() -> Dictionary:
	return {
		"version": 1, "seed": seed_value, "rng_state": rng.state, "screen": screen, "act": act, "hp": hp, "max_hp": max_hp, "gold": gold,
		"map": map.to_array(), "current_id": current_id, "visited": visited.duplicate(), "battles_this_act": battles_this_act,
		"relics": relic_ids.map(func(x: StringName) -> String: return String(x)),
		"enemy": String(enemy.id) if enemy != null else "", "enemy_max_hp": enemy.max_hp if enemy != null else 0,
		"enemies": enemies.map(func(e: EnemyData) -> Dictionary: return {"id": String(e.id), "scale": e.get_meta(&"scale", [100, 100]),
			"mutations": e.mutations.map(func(m: StringName) -> String: return String(m))}),
		"rare_encounter": rare_encounter, "rares_met": rares_met,
		"last_enemy": String(_last_enemy_id), "rewards": _rewards.duplicate(true), "shop": _shop.duplicate(true),
		"event": String(_event.id) if _event != null else "", "event_result": _event_result, "rest_done": _rest_done, "trial": _trial.duplicate(true),
		"pending_edit": _pending_edit.duplicate(true), "remove_bought": _remove_bought,
		"seen_events": _seen_events.map(func(x: StringName) -> String: return String(x)), "stats": stats.duplicate(),
		"slot": _slot_dict(), "party_size": party_size, "character": String(character_id), "gear": gear.duplicate(), "loadout": loadout.to_dict(), "no_bring": no_bring,
		"sketch": sketch.to_array(), "depth": depth, "wagers_left": wagers_left, "boss": String(boss_id), "leans": _plain(leans), "tactics": _plain(tactics),
	}


func _slot_dict() -> Dictionary:
	if game == null:
		return {}
	return {"build": game.build.to_dict(), "run_max_hp_bonus": game.run_max_hp_bonus, "bonus_flag": String(game.bonus_flag),
		"setting": game.setting.value()}


## セーブから戻す。p_game を渡すとスロット側（リール・レリック・設定・フラグ）も戻す。
## 戦闘の途中は保存しない（戦闘中のセーブは戦闘の最初からやり直し）。
static func from_dict(d: Dictionary, p_game: SlotGame = null, p_rules: RunRules = null) -> RunState:
	var r := RunState.new(p_rules)
	r.game = p_game
	r.seed_value = int(d.seed)
	r.rng.seed = hash([r.seed_value, "run"])
	r.rng.state = int(d.rng_state)
	r.act = int(d.act)
	r.gold = int(d.gold)
	r.map = RunMap.from_array(d.map)
	r.sketch.load_array(d.get("sketch"))   # 以前のセーブには無い
	r.current_id = int(d.current_id)
	r.visited.assign((d.visited as Array).map(func(x: Variant) -> int: return int(x)))
	r.battles_this_act = int(d.battles_this_act)
	r.depth = int(d.get("depth", 0))   # 以前のセーブには無い
	r.wagers_left = int(d.get("wagers_left", r.rules.wagers_per_act))
	r.boss_id = StringName(str(d.get("boss", "")))
	for k: Variant in d.get("leans", {}):
		r.leans[StringName(str(k))] = StringName(str(d.leans[k]))
	for k: Variant in d.get("tactics", {}):
		r.tactics[StringName(str(k))] = int(d.tactics[k])
	if r.boss_id == &"":
		r.boss_id = r._pick_boss()
	r._last_enemy_id = StringName(d.last_enemy)
	r.rare_encounter = bool(d.get("rare_encounter", false))
	r.rares_met = int(d.get("rares_met", 0))
	r._rewards.assign(d.rewards)
	r._shop.assign(d.shop)
	r._event_result = String(d.event_result)
	r._rest_done = bool(d.rest_done)
	r._trial = d.get("trial", {})   # 以前のセーブには無い
	r._pending_edit = d.pending_edit
	r._remove_bought = int(d.remove_bought)
	r._seen_events.assign((d.seen_events as Array).map(func(x: Variant) -> StringName: return StringName(x)))
	r.stats = d.stats
	for e in r._events:
		if String(e.id) == String(d.event):
			r._event = e
	if String(d.enemy) != "":
		for e in r._enemies:
			if String(e.id) == String(d.enemy):
				r.enemy = e.duplicate(true)
				r.enemy.max_hp = int(d.enemy_max_hp)
		# 以前のセーブには編成が無い（敵 1 体として続ける）
		for x: Dictionary in d.get("enemies", []):
			var base := r._enemy_by_id(StringName(x.id))
			if base != null:
				var e := _scaled(base, int(x.scale[0]), int(x.scale[1]))
				var ids: Array[StringName] = []
				for m in x.get("mutations", []):
					ids.append(StringName(m))
				if ids != base.mutations:
					EnemyMutations.apply(e, ids)
				r.enemies.append(e)
		if not r.enemies.is_empty() and r.enemy != null and r.enemies[0].id == r.enemy.id:
			r.enemy = r.enemies[0]
	r.party_size = int(d.get("party_size", 1))   # 以前のセーブは 1 人
	r.character_id = StringName(str(d.get("character", CharacterKit.DEFAULT)))   # 以前のセーブは少年。リールと HP はセーブの値のまま
	if p_game != null:
		p_game.party = null
		r.gear = d.get("gear", {})
		p_game.set_character(r.geared_kit())
		p_game.start_run()
		p_game.party = Party.create(p_game, r.party_size)
		p_game.outside_battle = true
		var slot: Dictionary = d.get("slot", {})
		for id in d.relics:
			r.relic_ids.append(StringName(id))
			r._apply_relic(StringName(id))
		if not slot.is_empty():
			p_game.run_max_hp_bonus = int(slot.run_max_hp_bonus)
			p_game.bonus_flag = StringName(slot.bonus_flag)
			var want := int(slot.setting)
			if p_game.setting.value() != want:
				p_game.setting.change(want - p_game.setting.value(), &"load")
			var b := ReelBuild.from_dict(slot.build, p_game.catalog)
			p_game.build.assign(b)
			var ed := ReelBuildEditor.new(p_game.build_rules, p_game.rules, p_game.base_config)
			p_game.machine.config = ed.config_of(p_game.build)
			p_game.machine.rebuild_reels()
			p_game.reel_build_changed.emit(p_game.build)
	else:
		for id in d.relics:
			r.relic_ids.append(StringName(id))
	if d.has("loadout"):
		r.loadout.load_dict(d.loadout)
		if not (d.loadout as Dictionary).has("stage"):   # 永続装備になる前のセーブ: 付けていた装備と強化はそのままに、いまの幕の段階から続ける
			r._grow()
	r.no_bring = bool(d.get("no_bring", true))
	r._awakening_type = r.loadout.awakening().type
	if p_game != null:
		p_game.awaken_styles = r.loadout.awaken_styles()
		p_game.set_equipment_effects(r.loadout.active_effects() + r._vow_effects())
	r.max_hp = int(d.max_hp)
	r.hp = int(d.hp)
	r.screen = int(d.screen) as Screen
	return r


## 表示用: 報酬・品物から画面に要らない内部の値（Resource など）を除いたもの。
func _public(x: Dictionary) -> Dictionary:
	var d := x.duplicate(true)
	d.erase("res")
	return d

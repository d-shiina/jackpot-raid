class_name RunState
extends RefCounted
## 1 回のラン（幕・マップ・HP・ゴールド・レリック・報酬・ショップ・休憩・イベント）。ロジック層、ノードなし。
## 画面は screen を見て切り替え、changed のたびに読み直す（docs/RUN_SYSTEM.md）。
## 乱数はランの専用系列（rng）だけを使う。スロットの内部抽選（RngService.game）とは混ぜない。

signal changed

enum Screen { MAP, BATTLE, REWARD, SHOP, REST, EVENT, RUN_WON, RUN_LOST }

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
var map: RunMap
var current_id: int = -1
var visited: Array[int] = []
## この幕で戦った回数（敵の HP の伸びに使う）。
var battles_this_act: int = 0
## 持っているレリックの ID（得た順）。
var relic_ids: Array[StringName] = []
## いま戦っている敵（HP の伸びを反映した複製）。
var enemy: EnemyData
var _last_enemy_id: StringName = &""
var _rewards: Array[Dictionary] = []
var _shop: Array[Dictionary] = []
var _event: EventData
var _event_result: String = ""
var _rest_done: bool = false
var _pending_edit: Dictionary = {}
var _remove_bought: int = 0
## 戦闘の結果（最後の 1 戦）。
var last_battle: Dictionary = {}
## ランの統計（リザルト用）。
var stats: Dictionary = {}

var _enemies: Array[EnemyData] = []
var _events: Array[EventData] = []
var _seen_events: Array[StringName] = []


func _init(p_rules: RunRules = null) -> void:
	rules = p_rules if p_rules != null else load("res://data/run_rules.tres")
	relic_catalog = RelicCatalog.load_default(rules)
	_enemies.assign(_load_all("res://data/enemies/"))
	_events.assign(_load_all("res://data/events/"))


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


# ---------------------------------------------------------------- ラン

## 新しいラン。p_game を渡すと、そのスロットのラン状態（設定・フラグ・RUSH・リール・レリック）も初期化する。
func start(p_seed: int = 0, p_game: SlotGame = null) -> void:
	if p_game != null:
		game = p_game
	seed_value = p_seed if p_seed != 0 else int(Time.get_unix_time_from_system() * 1000.0) % 2147483647
	rng.seed = hash([seed_value, "run"])
	if game != null:
		game.start_run()
		game.outside_battle = true
	act = 1
	gold = rules.start_gold
	relic_ids.clear()
	_remove_bought = 0
	_seen_events.clear()
	_pending_edit = {}
	stats = {"battles": 0, "elites": 0, "bosses": 0, "dealt": 0, "taken": 0, "gold_earned": 0, "max_chain": 0, "max_hit": 0, "spins": 0}
	max_hp = game.player_max_hp() if game != null else load("res://data/game_rules.tres").player_max_hp
	hp = max_hp
	_start_act()


func _start_act() -> void:
	map = RunMap.generate(rules, rng)
	current_id = -1
	visited.clear()
	battles_this_act = 0
	screen = Screen.MAP
	changed.emit()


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
			return "？"
		&"shop":
			return "ショップ"
		&"rest":
			return "休憩"
		&"treasure":
			return "宝箱"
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
		&"treasure":
			_rewards = [_relic_reward(rules.rarity_weights)]
			screen = Screen.REWARD
	changed.emit()
	return {"ok": true, "screen": screen}


# ---------------------------------------------------------------- 戦闘

func current_enemy() -> EnemyData:
	return enemy if screen == Screen.BATTLE else null


func _pick_enemy(type: StringName) -> EnemyData:
	var tier: StringName = &"normal" if type == &"battle" else type
	var pool: Array[EnemyData] = []
	for e in _enemies:
		if e.tier == tier and (e.acts.is_empty() or e.acts.has(act)):
			pool.append(e)
	if pool.is_empty():
		for e in _enemies:
			if e.tier == tier:
				pool.append(e)
	if pool.size() > 1:
		pool = pool.filter(func(e: EnemyData) -> bool: return e.id != _last_enemy_id)
	var base: EnemyData = pool[rng.randi_range(0, pool.size() - 1)]
	_last_enemy_id = base.id
	var e: EnemyData = base.duplicate(true)
	if tier != &"boss":
		e.max_hp = e.max_hp * (100 + rules.hp_growth_percent_per_battle * battles_this_act) / 100
	return e


## SlotGame.start_battle が呼ぶ。最初の行動を並びのどこから始めるか。
func enemy_start_index(e: EnemyData) -> int:
	if e == null or not e.start_random or e.actions.is_empty():
		return 0
	return rng.randi_range(0, e.actions.size() - 1)


func begin_battle(p_game: SlotGame = null) -> void:
	if p_game != null:
		game = p_game
	if screen != Screen.BATTLE or game == null:
		return
	game.start_battle(enemy, self)


## 戦闘の決着を取り込む。勝てば報酬へ、負ければ RUN_LOST。{ outcome, gold, hp }
func finish_battle(p_game: SlotGame = null) -> Dictionary:
	if p_game != null:
		game = p_game
	if screen != Screen.BATTLE or game == null or game.battle.outcome == Battle.Outcome.ONGOING:
		return {"ok": false}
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
	last_battle = {"outcome": b.outcome, "enemy": enemy.display_name, "turns": b.turn, "log": log.duplicate()}
	if b.outcome != Battle.Outcome.WIN:
		hp = 0
		screen = Screen.RUN_LOST
		changed.emit()
		return {"ok": true, "outcome": b.outcome}
	if game.battle_mods.heal_after_battle > 0:
		hp = mini(hp + game.battle_mods.heal_after_battle, max_hp)
	var tier := enemy.tier
	if tier == &"elite":
		stats.elites += 1
	if tier == &"boss":
		stats.bosses += 1
	var g := rng.randi_range(enemy.gold_min, maxi(enemy.gold_min, enemy.gold_max))
	g = g * (100 + game.battle_mods.gold_percent + int(log.get("gold_percent", 0))) / 100
	_rewards = []
	if g > 0:
		_rewards.append({"kind": &"gold", "amount": g, "label": "%d ゴールド" % g, "description": "", "taken": false})
	match tier:
		&"normal":
			if rng.randi_range(0, 99) < rules.normal_relic_percent:
				_rewards.append(_relic_reward(rules.rarity_weights))
			_rewards.append(_reel_reward())
		&"elite":
			_rewards.append(_relic_reward(rules.rarity_weights))
			_rewards.append(_reel_reward())
		&"boss":
			_rewards.append(_relic_choice_reward())
	last_battle["gold"] = g
	screen = Screen.REWARD
	changed.emit()
	return {"ok": true, "outcome": b.outcome, "gold": g, "hp": hp}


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
		&"relic_choice", &"reel":
			var choices: Array = r.choices
			if choice < 0 or choice >= choices.size():
				return {"ok": false, "error": "選択肢を選んでいない"}
			var c: Dictionary = choices[choice]
			if r.kind == &"relic_choice":
				_gain_relic(c.id)
			else:
				_pending_edit = c.duplicate(true)
				_pending_edit["source"] = &"battle_reward"
				res["reel_edit"] = _pending_edit.duplicate()
	r.taken = true
	if _rewards.all(func(x: Dictionary) -> bool: return x.taken) and _pending_edit.is_empty():
		_after_rewards()
	changed.emit()
	return res


func skip_rewards() -> void:
	if screen != Screen.REWARD:
		return
	_after_rewards()
	changed.emit()


func _after_rewards() -> void:
	var n := map.node(current_id)
	if n.get("type", &"") == &"boss":
		if act >= rules.acts:
			screen = Screen.RUN_WON
			return
		act += 1
		hp = mini(hp + (max_hp - hp) * rules.act_heal_percent / 100, max_hp)
		_start_act()
		return
	screen = Screen.MAP


func _relic_reward(weights: Dictionary) -> Dictionary:
	var id := relic_catalog.pick(rng, weights, relic_ids)
	if id == &"":
		return {"kind": &"gold", "amount": 50, "label": "50 ゴールド", "description": "（レリックが尽きた）", "taken": false}
	var e := relic_catalog.get_entry(id)
	return {"kind": &"relic", "id": id, "label": e.label, "description": e.description, "rarity": e.rarity, "taken": false}


func _relic_choice_reward() -> Dictionary:
	var choices := []
	var picked: Array[StringName] = []
	var w := {&"uncommon": 50, &"rare": 50}
	for i in rules.boss_relic_choices:
		var id := relic_catalog.pick(rng, w, relic_ids, picked)
		if id == &"":
			id = relic_catalog.pick(rng, rules.rarity_weights, relic_ids, picked)
		if id == &"":
			break
		picked.append(id)
		var e := relic_catalog.get_entry(id)
		choices.append({"id": id, "label": e.label, "description": e.description, "rarity": e.rarity})
	return {"kind": &"relic_choice", "label": "レリックを 1 つ選ぶ", "description": "", "choices": choices, "taken": false}


func _reel_reward() -> Dictionary:
	var choices := []
	var seen := {}
	for i in rules.reel_reward_choices:
		for tries in 8:
			var o := _reel_offer()
			var key := "%s:%s" % [o.op, o.get("arg", "")]
			if not seen.has(key):
				seen[key] = true
				choices.append(o)
				break
	return {"kind": &"reel", "label": "リールを改造する", "description": "1 つ選んで、リールのどこに施すかを決める", "choices": choices, "taken": false}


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
				if s.base_symbol != &"" and s.base_symbol != id:
					specials.append(id)
			specials.sort()
			if specials.is_empty():
				return _reel_offer(&"upgrade")
			var sid: StringName = specials[rng.randi_range(0, specials.size() - 1)]
			var sd: SymbolData = cat.symbols[sid]
			return {"op": &"add", "arg": sid, "kind": kind, "label": "%s を足す" % sd.display_name, "description": sd.description}
		&"add_symbol":
			var sym: StringName = rules.add_symbols[rng.randi_range(0, rules.add_symbols.size() - 1)]
			var nd: SymbolData = cat.get_symbol(sym)
			return {"op": &"add", "arg": sym, "kind": kind, "label": "%s を足す" % (nd.display_name if nd != null else String(sym)), "description": "リールにコマを 1 つ足す"}
		&"remove":
			return {"op": &"remove", "arg": &"", "kind": kind, "label": "コマを 1 つ削る", "description": "いらない絵柄を減らして、狙いやすくする"}
		&"upgrade":
			return {"op": &"upgrade", "arg": &"", "kind": kind, "label": "コマを 1 つ強化", "description": "そのコマの効果 +25%（3 段まで）"}
		&"enchant":
			var ens: Array = cat.enchants.keys()
			ens.sort()
			var en: StringName = ens[rng.randi_range(0, ens.size() - 1)]
			var ed: EnchantData = cat.enchants[en]
			return {"op": &"enchant", "arg": en, "kind": kind, "label": "%s を刻む" % ed.display_name, "description": ed.description}
	return {"op": &"upgrade", "arg": &"", "kind": &"upgrade", "label": "コマを 1 つ強化", "description": ""}


# ---------------------------------------------------------------- ショップ

func _make_shop() -> void:
	_shop = []
	var picked: Array[StringName] = []
	var pct := 100 + (game.battle_mods.shop_price_percent if game != null else 0)
	for i in rules.shop_relics:
		var id := relic_catalog.pick(rng, rules.rarity_weights, relic_ids, picked)
		if id == &"":
			break
		picked.append(id)
		var e := relic_catalog.get_entry(id)
		_shop.append({"kind": &"relic", "id": id, "label": e.label, "description": e.description, "rarity": e.rarity,
			"price": _price(int(rules.relic_price.get(e.rarity, 150)), pct), "sold": false})
	var kinds: Array = rules.reel_offer_weights.keys()
	kinds.sort()
	var used := {}
	for i in rules.shop_reel_offers:
		var o := _reel_offer()
		if used.has(o.kind) and used.size() < kinds.size():
			o = _reel_offer()
		used[o.kind] = true
		var base := int(rules.reel_offer_price.get(o.kind, 60))
		if o.kind == &"remove":
			base += rules.remove_price_step * _remove_bought
		o["price"] = _price(base, pct)
		o["sold"] = false
		o["kind_offer"] = o.kind
		o["kind"] = &"reel"
		_shop.append(o)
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
	var res := {"ok": true}
	match it.kind:
		&"relic":
			_gain_relic(it.id)
		&"heal":
			hp = mini(hp + max_hp * rules.shop_heal_percent / 100, max_hp)
		&"reel":
			_pending_edit = {"op": it.op, "arg": it.arg, "kind": it.kind_offer, "label": it.label, "description": it.description, "source": &"shop"}
			res["reel_edit"] = _pending_edit.duplicate()
			if it.kind_offer == &"remove":
				_remove_bought += 1
	gold -= int(it.price)
	it.sold = true
	changed.emit()
	return res


## SHOP / REST / EVENT を出てマップへ。
func leave() -> void:
	if screen in [Screen.SHOP, Screen.REST, Screen.EVENT]:
		screen = Screen.MAP
		changed.emit()


# ---------------------------------------------------------------- 休憩

func rest_options() -> Array[Dictionary]:
	return [
		{"kind": &"heal", "label": "休む", "description": "最大 HP の %d%% を回復（%d）" % [rules.rest_heal_percent, max_hp * rules.rest_heal_percent / 100], "enabled": not _rest_done},
		{"kind": &"upgrade", "label": "鍛える", "description": "コマを 1 つ強化（+25%）", "enabled": not _rest_done},
	]


func rest(kind: StringName) -> Dictionary:
	if screen != Screen.REST or _rest_done:
		return {"ok": false, "error": "休憩はもう済んだ"}
	var res := {"ok": true}
	match kind:
		&"heal":
			hp = mini(hp + max_hp * rules.rest_heal_percent / 100, max_hp)
		&"upgrade":
			_pending_edit = {"op": &"upgrade", "arg": &"", "kind": &"upgrade", "label": "コマを 1 つ強化", "description": "", "source": &"smith"}
			res["reel_edit"] = _pending_edit.duplicate()
		_:
			return {"ok": false, "error": "知らない休み方"}
	_rest_done = true
	screen = Screen.MAP
	changed.emit()
	return res


# ---------------------------------------------------------------- イベント

func _pick_event() -> EventData:
	var pool: Array[EventData] = []
	for e in _events:
		if (e.acts.is_empty() or e.acts.has(act)) and not _seen_events.has(e.id):
			pool.append(e)
	if pool.is_empty():
		_seen_events.clear()
		for e in _events:
			if e.acts.is_empty() or e.acts.has(act):
				pool.append(e)
	var ev: EventData = pool[rng.randi_range(0, pool.size() - 1)]
	_seen_events.append(ev.id)
	return ev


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
	_event_result = String(eff.get("text", ""))
	if _event_result == "":
		_event_result = "（何も起きなかった）"
	res["result_text"] = _event_result
	if hp <= 0:
		hp = 0
		screen = Screen.RUN_LOST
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
		var id := relic_catalog.pick(rng, w, relic_ids)
		if id == &"":
			id = relic_catalog.pick(rng, rules.rarity_weights, relic_ids)
		if id != &"":
			_gain_relic(id)
			res["relic"] = id
	if eff.has("setting") and game != null:
		game.change_setting(int(eff.setting), source)
	if eff.has("reel_op"):
		_pending_edit = _reel_offer(StringName(eff.reel_op))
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
	var reel := int(target.get("reel", 0))
	var r: Dictionary
	match StringName(_pending_edit.op):
		&"add":
			r = ed.add(reel, int(target.get("at", target.get("index", 0))), StringName(_pending_edit.arg))
		&"remove":
			r = ed.remove(reel, int(target.get("index", 0)))
		&"upgrade":
			r = ed.upgrade(reel, int(target.get("index", 0)))
		&"enchant":
			r = ed.enchant(reel, int(target.get("index", 0)), StringName(_pending_edit.arg))
		&"convert":
			r = ed.convert_cell(reel, int(target.get("index", 0)), StringName(_pending_edit.arg))
		&"duplicate":
			var i := int(target.get("index", 0))
			r = ed.duplicate_cell(reel, i, reel, i + 1)
		_:
			r = {"ok": false, "error": "知らない操作"}
	if not r.ok:
		ed.cancel()
		return r
	var c := game.commit_reel_edit(ed)
	if not c.ok:
		return c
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


# ---------------------------------------------------------------- レリック・ゴールド

func relics() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in relic_ids:
		var e := relic_catalog.get_entry(id)
		out.append({"id": id, "label": e.get("label", String(id)), "description": e.get("description", ""), "kind": e.get("kind", &""), "rarity": e.get("rarity", &"common")})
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
		"last_enemy": String(_last_enemy_id), "rewards": _rewards.duplicate(true), "shop": _shop.duplicate(true),
		"event": String(_event.id) if _event != null else "", "event_result": _event_result, "rest_done": _rest_done,
		"pending_edit": _pending_edit.duplicate(true), "remove_bought": _remove_bought,
		"seen_events": _seen_events.map(func(x: StringName) -> String: return String(x)), "stats": stats.duplicate(),
		"slot": _slot_dict(),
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
	r.current_id = int(d.current_id)
	r.visited.assign((d.visited as Array).map(func(x: Variant) -> int: return int(x)))
	r.battles_this_act = int(d.battles_this_act)
	r._last_enemy_id = StringName(d.last_enemy)
	r._rewards.assign(d.rewards)
	r._shop.assign(d.shop)
	r._event_result = String(d.event_result)
	r._rest_done = bool(d.rest_done)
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
	if p_game != null:
		p_game.start_run()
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
	r.max_hp = int(d.max_hp)
	r.hp = int(d.hp)
	r.screen = int(d.screen) as Screen
	return r


## 表示用: 報酬・品物から画面に要らない内部の値（Resource など）を除いたもの。
func _public(x: Dictionary) -> Dictionary:
	var d := x.duplicate(true)
	d.erase("res")
	return d

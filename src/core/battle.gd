class_name Battle
extends RefCounted
## ターン制戦闘の状態と解決。ノードにも乱数にも依存しない。計算はすべて整数。
## 各メソッドは起きた出来事を [{ "type": ..., ... }] で返し、表示側はそれを順に見せるだけ。

enum Outcome { ONGOING, WIN, LOSE }

var rules: GameRules
## 最大 HP（レリックで増減する。GameRules.player_max_hp × max_hp_percent / 100）。
var player_max_hp: int
var player_hp: int
var player_block: int = 0
var enemy_hp: int
var enemy_block: int = 0
var gem_stacks: int = 0
## いまのターン（1 始まり）。敵が行動し終えるたびに進む。
var turn: int = 1
## これまでに解決したスピンの数（通算）。
var spin_count: int = 0
## 特殊絵柄の蓄電: { 役: 次の成立の威力 +% }。成立したら消える。
var charge_percent: Dictionary = {}
## このターン、ブロックで防いだダメージの何 % を反撃するか（反射の盾など）。ターンの終わりに 0。
var reflect_percent: int = 0
## 常に効く反撃（%。シナジー「反撃の構え」など）。reflect_percent に足して使い、ターンの終わりにも消えない。
var counter_percent: int = 0
var outcome: Outcome = Outcome.ONGOING
## 敵の定義（EnemyData）。null で作ると GameRules の旧形式から作る。
var enemy: EnemyData
var enemy_name: String
var enemy_max_hp: int
## 敵の攻撃力の増加（%）。buff の行動で増える。
var enemy_strength_percent: int = 0
## プレイヤーの毒。敵のターンの終わりに、この量のダメージ（ブロック無視）を受けて 1 減る。
var player_poison: int = 0
## 次のターンの回転権の減少（jam）。SlotGame がターン開始時に読んで 0 に戻す。
var spin_penalty: int = 0
## レリック（BattleModifiers）から: 宝石 1 段の増加に足す %、ドクロの自傷に足す量、絵柄ごとの効果 +%。
var gem_bonus_add: int = 0
var skull_self_add: int = 0
var role_power_bonus: Dictionary = {}
## 運命解放中の通常役の効果。{} なら無し。{ attack, guard, heal（%）, add（真なら目押し倍率へ増加分を足す。偽なら掛ける） }
var release_effect: Dictionary = {}

var _intent_index: int = 0


## start_index: 行動の並びのどこから始めるか（EnemyData.start_random のとき、ランの乱数で決めて渡す）。
func _init(p_rules: GameRules, max_hp_percent: int = 100, p_enemy: EnemyData = null, start_index: int = 0) -> void:
	rules = p_rules
	player_max_hp = maxi(rules.player_max_hp * max_hp_percent / 100, 1)
	player_hp = player_max_hp
	enemy = p_enemy if p_enemy != null else EnemyData.from_rules(rules)
	enemy_name = enemy.display_name
	enemy_max_hp = maxi(enemy.max_hp, 1)
	enemy_hp = enemy_max_hp
	enemy_block = enemy.start_block
	_intent_index = maxi(start_index, 0)


## 状態の写し（予告の計算用）。敵の定義と規則は共有し、戦闘中に変わるものは独立させる。
func clone() -> Battle:
	var b := Battle.new(rules, 100, enemy)
	for p in (get_script() as Script).get_script_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var v: Variant = get(p.name)
			b.set(p.name, v.duplicate() if v is Dictionary else v)
	return b


## 最大 HP の割合を変える（戦闘中にレリックを得たとき）。今の HP は新しい最大値を超えないように切り詰める。
func set_max_hp_percent(max_hp_percent: int) -> void:
	player_max_hp = maxi(rules.player_max_hp * max_hp_percent / 100, 1)
	player_hp = mini(player_hp, player_max_hp)


## 敵が次に取る行動。{ kind, value, hits, label, damage（強化込みの 1 発）, next_label（charge のとき次の大技の名前） }
func enemy_intent() -> Dictionary:
	var a := _action(_intent_index)
	if a == null:
		return {"kind": &"attack", "value": 0, "hits": 1, "label": "攻撃", "damage": 0, "next_label": ""}
	var d := {"kind": a.kind, "value": a.value, "hits": maxi(a.hits, 1), "label": a.default_label(),
		"damage": _attack_damage(a.value) if a.is_attack() else 0, "next_label": ""}
	if a.kind == &"charge":
		var nx := _action(_intent_index + 1)
		if nx != null:
			d.next_label = nx.default_label()
	return d


## 次の敵の行動で受ける見込み（状態を変えない）。{ damage: ブロック後に受けるダメージ（毒を含む）, blocked, hp_after, poison }
func preview_incoming() -> Dictionary:
	var a := _action(_intent_index)
	var block := player_block
	var dealt := 0
	var blocked := 0
	if a != null and a.is_attack():
		var per := _attack_damage(a.value)
		for h in maxi(a.hits, 1):
			var b := mini(block, per)
			block -= b
			blocked += b
			dealt += per - b
	var poison := player_poison + (a.value if a != null and a.kind == &"poison" else 0)
	dealt += poison
	return {"damage": dealt, "blocked": blocked, "hp_after": maxi(player_hp - dealt, 0), "poison": poison}


func _action(i: int) -> EnemyActionData:
	var n := enemy.actions.size()
	if n == 0:
		return null
	return enemy.actions[posmod(i, n)]


func _attack_damage(value: int) -> int:
	return value * (100 + enemy_strength_percent) / 100


## 与ダメージの倍率（%）。宝石の段階で増える。
func damage_percent() -> int:
	var add := gem_stacks * (rules.gem_bonus_percent + gem_bonus_add)
	if rules.gem_bonus_cap_percent > 0:
		add = mini(add, rules.gem_bonus_cap_percent)
	return 100 + add


## 効果によらないブロックの獲得（防御回転・戦闘開始時のレリック）。
func add_block(amount: int, source: StringName) -> Dictionary:
	player_block += maxi(amount, 0)
	return {"type": &"block", "amount": maxi(amount, 0), "symbol": &"", "line": -1, "source": source}


## プレイヤーの 1 スピンを解決する（1 ターンに複数回。結果はすぐ反映し、ブロックは敵の行動まで積み上がる）。
## wins: LineJudge.evaluate の結果。grade_percent: 目押しの倍率（%）。line_bonus: 同時成立ボーナス（倍）。
## line_multipliers: ラインごとの倍率。bolt_count: 盤面に見えている雷の数（連鎖攻撃の威力）。
## attack_percent: 攻撃倍率（%）。RUSH のランク倍率など。敵へのダメージだけに掛かる。
## line_mods: wins と同じ並びの { power_percent, hits }（特殊絵柄・強化・エンチャント。SymbolEffects.line_mods）。
func resolve_player(wins: Array[Dictionary], grade_percent: int, line_bonus: int, line_multipliers: PackedInt32Array, bolt_count: int, attack_percent: int = 100, line_mods: Array = [], count_spin: bool = true) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if outcome != Outcome.ONGOING:
		return events
	if count_spin:
		spin_count += 1
	var used_charge := {}
	for wi in wins.size():
		var w: Dictionary = wins[wi]
		var sym: StringName = w.symbol
		var base: int = rules.role_power.get(sym, 0)
		var mult: int = line_multipliers[w.line] if w.line < line_multipliers.size() else 1
		# 整数のまま: 基本値 × ライン倍率 × 同時成立ボーナス × 目押し% ÷ 100
		# 目押しの効果は通常役だけ。ボーナス役の恩恵は RUSH 側（ストック・昇格）で与える。
		var aim := 100 if rules.is_bonus(sym) else grade_percent
		var rel := _release_percent(sym)
		if rel != 100 and release_effect.get("add", false):
			aim += rel - 100
			rel = 100
		var amount := base * mult * line_bonus * aim / 100
		if rel != 100:
			amount = amount * rel / 100
		if role_power_bonus.has(sym):
			amount = amount * (100 + int(role_power_bonus[sym])) / 100
		# 特殊絵柄・強化・エンチャントによるラインの威力（mod %）と攻撃回数。蓄電は同じ役の次の成立に足す。
		var mod := 100
		var hits := 1
		if wi < line_mods.size():
			var lm: Dictionary = line_mods[wi]
			mod = int(lm.get("power_percent", 100))
			hits = maxi(int(lm.get("hits", 1)), 1)
		if charge_percent.has(sym):
			mod = mod * (100 + int(charge_percent[sym])) / 100
			used_charge[sym] = true
		if mod != 100 and not (sym in [&"sword", &"seven", &"wild", &"bar", &"rainbow_seven", &"skull", &"bolt"]):
			amount = amount * mod / 100
		match sym:
			&"sword", &"seven", &"wild", &"bar", &"rainbow_seven":
				for h in hits:
					events.append(_hit_enemy(amount * mod / 100 * damage_percent() / 100 * attack_percent / 100, sym, w.line))
			&"bolt":
				for h in hits:
					events.append(_hit_enemy(amount * maxi(bolt_count, 3) * mod / 100 * damage_percent() / 100 * attack_percent / 100, sym, w.line))
			&"skull":
				for h in hits:
					events.append(_hit_enemy(amount * mod / 100 * damage_percent() / 100 * attack_percent / 100, sym, w.line))
				events.append(_hit_player(maxi(rules.skull_self_damage + skull_self_add, 0), true))
			&"shield":
				player_block += amount
				events.append({"type": &"block", "amount": amount, "symbol": sym, "line": w.line})
			&"heart":
				var before := player_hp
				player_hp = mini(player_hp + amount, player_max_hp)
				events.append({"type": &"heal", "amount": player_hp - before, "symbol": sym, "line": w.line})
			&"gem":
				var add := maxi(base * mult * line_bonus, 1)
				gem_stacks += add
				events.append({"type": &"gem", "amount": add, "symbol": sym, "line": w.line})
		if _check_outcome(events):
			break
	for sym in used_charge:
		charge_percent.erase(sym)
	return events


## 運命解放による通常役の効果（%）。ボーナス役と宝石（倍率の段階）には掛けない。
func _release_percent(sym: StringName) -> int:
	if release_effect.is_empty() or rules.is_bonus(sym):
		return 100
	match sym:
		&"shield":
			return int(release_effect.get("guard", 100))
		&"heart":
			return int(release_effect.get("heal", 100))
		&"gem":
			return 100
	return int(release_effect.get("attack", 100))


## 特殊絵柄の発動系の効果（コマごと 1 回）を解決する。triggers: [{ "cell": instance_id, "effect": {...}, "symbol": 役, "line_damage": そのコマを含むラインの与ダメージ }]
## 戻り値は出来事の配列。最大 HP の増加はラン中ずっと残すため、呼び出し側が記録する（type = max_hp_gain）。
func apply_triggers(triggers: Array) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if outcome != Outcome.ONGOING:
		return events
	for t: Dictionary in triggers:
		var e: Dictionary = t.effect
		var cell: int = t.get("cell", 0)
		if e.has(&"self_damage"):
			var ev := _hit_player(int(e[&"self_damage"]), true)
			ev["cell"] = cell
			events.append(ev)
		if e.has(&"lifesteal_percent"):
			var before := player_hp
			player_hp = mini(player_hp + int(t.get("line_damage", 0)) * int(e[&"lifesteal_percent"]) / 100, player_max_hp)
			events.append({"type": &"heal", "amount": player_hp - before, "cell": cell, "source": &"lifesteal"})
		if e.has(&"reflect_percent"):
			reflect_percent = maxi(reflect_percent, int(e[&"reflect_percent"]))
			events.append({"type": &"reflect_ready", "percent": reflect_percent, "cell": cell})
		if e.has(&"charge_next_percent"):
			var sym: StringName = t.get("symbol", &"")
			charge_percent[sym] = int(charge_percent.get(sym, 0)) + int(e[&"charge_next_percent"])
			events.append({"type": &"charge", "symbol": sym, "percent": charge_percent[sym], "cell": cell})
		if e.has(&"max_hp_gain"):
			var g := int(e[&"max_hp_gain"])
			player_max_hp += g
			player_hp += g
			events.append({"type": &"max_hp_gain", "amount": g, "cell": cell})
		if e.has(&"gold_percent"):
			events.append({"type": &"gold_bonus", "percent": int(e[&"gold_percent"]), "cell": cell})
		if _check_outcome(events):
			break
	return events


## 効果による直接の攻撃（因果の魔導基板の追加攻撃など）。出来事を返す。
func strike(amount: int, source: StringName) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if outcome != Outcome.ONGOING or amount <= 0:
		return events
	var e := _hit_enemy(amount, source, -1)
	e["source"] = source
	events.append(e)
	_check_outcome(events)
	return events


## 敵の行動を解決する。
func resolve_enemy() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if outcome != Outcome.ONGOING:
		return events
	enemy_block = 0
	var a := _action(_intent_index)
	_intent_index += 1
	if a != null:
		match a.kind:
			&"attack", &"multi_attack":
				for h in maxi(a.hits, 1):
					var hit := _hit_player(_attack_damage(a.value), false)
					hit["hit"] = h
					events.append(hit)
					var back := reflect_percent + counter_percent
					if back > 0 and int(hit.blocked) > 0:
						var counter := _hit_enemy(int(hit.blocked) * back / 100, &"reflect", -1)
						counter["type"] = &"reflect"
						events.append(counter)
					if _check_outcome(events):
						events.append({"type": &"enemy_action", "kind": a.kind, "label": a.default_label(), "value": a.value, "hits": maxi(a.hits, 1)})
						return events
			&"guard":
				enemy_block += a.value
				events.append({"type": &"enemy_block", "amount": a.value})
			&"buff":
				enemy_strength_percent += a.value
				events.append({"type": &"enemy_buff", "percent": enemy_strength_percent})
			&"poison":
				player_poison += a.value
				events.append({"type": &"poisoned", "amount": player_poison})
			&"jam":
				spin_penalty += a.value
				events.append({"type": &"jammed", "amount": spin_penalty})
			&"charge":
				events.append({"type": &"enemy_charge", "next_label": _action(_intent_index).default_label() if _action(_intent_index) != null else ""})
	# どの行動だったか（表示用。並びの最後に置く）
	if a != null:
		events.append({"type": &"enemy_action", "kind": a.kind, "label": a.default_label(), "value": a.value, "hits": maxi(a.hits, 1)})
	# 毒: ブロック無視で受けて 1 減る
	if player_poison > 0 and not _check_outcome(events):
		var p := _hit_player(player_poison, true)
		p["source"] = &"poison"
		events.append(p)
		player_poison -= 1
	# ブロックと反撃の準備はターンの終わりに消える
	player_block = 0
	reflect_percent = 0
	if not _check_outcome(events):
		turn += 1
	return events


func _hit_enemy(amount: int, sym: StringName, line: int) -> Dictionary:
	var blocked := mini(enemy_block, amount)
	enemy_block -= blocked
	var dealt := amount - blocked
	enemy_hp = maxi(enemy_hp - dealt, 0)
	return {"type": &"damage_enemy", "amount": dealt, "blocked": blocked, "symbol": sym, "line": line}


func _hit_player(amount: int, self_inflicted: bool) -> Dictionary:
	var blocked := 0 if self_inflicted else mini(player_block, amount)
	player_block -= blocked
	var dealt := amount - blocked
	player_hp = maxi(player_hp - dealt, 0)
	return {"type": &"damage_player", "amount": dealt, "blocked": blocked, "self": self_inflicted}


func _check_outcome(events: Array[Dictionary]) -> bool:
	if outcome != Outcome.ONGOING:
		return true
	if enemy_hp <= 0:
		outcome = Outcome.WIN
		events.append({"type": &"win"})
		return true
	if player_hp <= 0:
		outcome = Outcome.LOSE
		events.append({"type": &"lose"})
		return true
	return false

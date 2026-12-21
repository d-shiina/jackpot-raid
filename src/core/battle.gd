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
var turn: int = 0
var outcome: Outcome = Outcome.ONGOING

var _intent_index: int = 0


func _init(p_rules: GameRules, max_hp_percent: int = 100) -> void:
	rules = p_rules
	player_max_hp = maxi(rules.player_max_hp * max_hp_percent / 100, 1)
	player_hp = player_max_hp
	enemy_hp = rules.enemy_max_hp


## 最大 HP の割合を変える（戦闘中にレリックを得たとき）。今の HP は新しい最大値を超えないように切り詰める。
func set_max_hp_percent(max_hp_percent: int) -> void:
	player_max_hp = maxi(rules.player_max_hp * max_hp_percent / 100, 1)
	player_hp = mini(player_hp, player_max_hp)


## 敵が次に取る行動。{ "kind": attack / guard, "value": 数値 }
func enemy_intent() -> Dictionary:
	var n := rules.enemy_intent_kinds.size()
	if n == 0:
		return {"kind": &"attack", "value": 0}
	return {"kind": rules.enemy_intent_kinds[_intent_index % n], "value": rules.enemy_intent_values[_intent_index % n]}


## 与ダメージの倍率（%）。宝石の段階で増える。
func damage_percent() -> int:
	return 100 + gem_stacks * rules.gem_bonus_percent


## プレイヤーの1ターンを解決する。
## wins: LineJudge.evaluate の結果。grade_percent: 目押しの倍率（%）。line_bonus: 同時成立ボーナス（倍）。
## line_multipliers: ラインごとの倍率。bolt_count: 盤面に見えている雷の数（連鎖攻撃の威力）。
## attack_percent: 攻撃倍率（%）。RUSH のランク倍率など。敵へのダメージだけに掛かる。
func resolve_player(wins: Array[Dictionary], grade_percent: int, line_bonus: int, line_multipliers: PackedInt32Array, bolt_count: int, attack_percent: int = 100) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if outcome != Outcome.ONGOING:
		return events
	turn += 1
	for w in wins:
		var sym: StringName = w.symbol
		var base: int = rules.role_power.get(sym, 0)
		var mult: int = line_multipliers[w.line] if w.line < line_multipliers.size() else 1
		# 整数のまま: 基本値 × ライン倍率 × 同時成立ボーナス × 目押し% ÷ 100
		# 目押しの効果は通常役だけ。ボーナス役の恩恵は RUSH 側（ストック・昇格）で与える。
		var aim := 100 if rules.is_bonus(sym) else grade_percent
		var amount := base * mult * line_bonus * aim / 100
		match sym:
			&"sword", &"seven", &"wild", &"bar", &"rainbow_seven":
				events.append(_hit_enemy(amount * damage_percent() / 100 * attack_percent / 100, sym, w.line))
			&"bolt":
				events.append(_hit_enemy(amount * maxi(bolt_count, 3) * damage_percent() / 100 * attack_percent / 100, sym, w.line))
			&"skull":
				events.append(_hit_enemy(amount * damage_percent() / 100 * attack_percent / 100, sym, w.line))
				events.append(_hit_player(rules.skull_self_damage, true))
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
			return events
	return events


## 敵の行動を解決する。
func resolve_enemy() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if outcome != Outcome.ONGOING:
		return events
	enemy_block = 0
	var intent := enemy_intent()
	_intent_index += 1
	match intent.kind:
		&"attack":
			events.append(_hit_player(intent.value, false))
		&"guard":
			enemy_block += intent.value
			events.append({"type": &"enemy_block", "amount": intent.value})
	# ブロックはターンの終わりに消える
	player_block = 0
	_check_outcome(events)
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

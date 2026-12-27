class_name BattleFinishers
extends RefCounted
## 1 人の攻撃のあとに出る「締めの一撃」: 電力の放電・ブロックでの殴り・あふれた回復・3 スピンの組み合わせの必殺・真覚醒の一撃。
## 乱数も時刻も使わない。起きる順番は固定。出来事には finisher（見出し）と fx（見せ方の名前）を付ける。
## 通常のターンは settle_turn、RUSH の回転は settle_spin から呼ぶ。

## 締めの一撃の spin の番号（回転の番号と重ならない。表示側が 1 つずつ分けて見せるため）。
const SPIN_BASE := 100


## ターンの終わり。combos: 成立した組み合わせ（TurnRules.active_combos）。dealt: このターンに与えたダメージ。
static func settle_turn(b: Battle, combos: Array[Dictionary], events: Array[Dictionary], actions: Array = []) -> void:
	var n := [SPIN_BASE]
	b.art_bank += Battle.plain_damage(events)
	for a: SpinAction in actions:
		_arts(b, a, events, n)
	for c in combos:
		_combo(b, c.data, events, n)
	if b.banked_strike > 0:
		_blow(b, b.banked_strike * b.damage_percent() / 100, &"heart", "血の牙" if b.play.has("heart_strike") else "奔流", &"blood_fang" if b.play.has("heart_strike") else &"overflow", events, n)
		b.banked_strike = 0
	if b.bash_percent > 0 and b.player_block > 0:
		_blow(b, b.player_block * b.bash_percent / 100 * b.damage_percent() / 100, &"shield", "城塞の一撃", &"bash", events, n)
		b.bash_percent = 0
	_volts(b, events, n)
	_awaken(b, events, n, false)


## RUSH の 1 回転のあと: たまりきった電力と覚醒ゲージだけを放つ。
static func settle_spin(b: Battle, events: Array[Dictionary], action: SpinAction = null) -> void:
	var n := [SPIN_BASE]
	if action != null:
		_arts(b, action, events, n)
	_volts(b, events, n)
	_awaken(b, events, n, true)


## 回し方の大きい技（一閃・大魔法・斉射）。
static func _arts(b: Battle, a: SpinAction, events: Array[Dictionary], n: Array) -> void:
	for s: Dictionary in a.skills:
		if s.big and _on(b):
			var from := events.size()
			var whole: bool = s.get("bank", false)
			events.append_array(b.cast_skill(s, b.art_bank if whole else Battle.plain_damage(events)))
			if whole:
				b.art_bank = 0
			_tag(from, str(s.label), s.fx, events, n)


static func _on(b: Battle) -> bool:
	return b.outcome == Battle.Outcome.ONGOING and not b.fallen


## 出来事に見出しを付けて足す。
static func _tag(from: int, label: String, fx: StringName, events: Array[Dictionary], n: Array) -> void:
	for i in range(from, events.size()):
		var e := events[i]
		e["finisher"] = label
		e["fx"] = fx
		e["spin"] = n[0]
		e["step"] = &"attack"
		if not e.has("source"):
			e["source"] = &"finisher"
	n[0] += 1


## 狙った敵への一撃。
static func _blow(b: Battle, amount: int, sym: StringName, label: String, fx: StringName, events: Array[Dictionary], n: Array) -> void:
	if amount <= 0 or not _on(b):
		return
	var from := events.size()
	b._attack_enemies(amount, sym, -1, events)
	_tag(from, label, fx, events, n)
	b._check_outcome(events)


## 敵全体への一撃。
static func _wave(b: Battle, amount: int, sym: StringName, events: Array[Dictionary]) -> void:
	for u in b.units:
		if u.alive():
			b._attack_unit(u, amount, sym, -1, events)
	b._retarget(events)


static func _volts(b: Battle, events: Array[Dictionary], n: Array) -> void:
	if b.volt >= b.rules.volt_cap:
		discharge(b, 0, "放電", events, n)


## 放電: たまっている電力をすべて使い、敵全体へ。extra は電力に足して数える量。
static func discharge(b: Battle, extra: int, label: String, events: Array[Dictionary], n: Array) -> void:
	var v := b.volt + extra
	if v <= 0 or not _on(b):
		return
	var from := events.size()
	b.volt = 0
	if b.play.has("discharge_spin") and not b.play_spin:
		b.play_spin = true
		b.bonus_spins += 1
	events.append({"type": &"volt", "value": 0, "max": b.rules.volt_cap, "used": v})
	_wave(b, b._role_scaled(v * b.rules.volt_power, &"bolt") * b.damage_percent() / 100, &"bolt", events)
	_tag(from, label, &"discharge", events, n)
	b._check_outcome(events)


# ---------------------------------------------------------------- 3 スピンの組み合わせ

static func _combo(b: Battle, c: TurnComboData, events: Array[Dictionary], n: Array) -> void:
	if not c.is_finisher() or not _on(b):
		return
	var k := 100 + int(b.combo_strike_bonus.get(c.id, 0))   # 作戦札
	if c.block_strike > 0:
		_blow(b, b.player_block * c.block_strike / 100 * k / 100 * b.damage_percent() / 100, &"shield", c.label, c.id, events, n)
	if c.volt_strike > 0:
		discharge(b, c.volt_strike + (b.volt + c.volt_strike) * (k - 100) / 100, c.label, events, n)
	if c.paid_strike > 0:
		var from := events.size()
		_blow(b, b.turn_paid * c.paid_strike / 100 * k / 100 * b.damage_percent() / 100, &"skull", c.label, c.id, events, n)
		if c.strike_heal > 0 and not b.fallen:
			var dealt := 0
			for i in range(from, events.size()):
				if events[i].type == &"damage_enemy":
					dealt += int(events[i].amount)
			_heal(b, mini(dealt * c.strike_heal / 100, b.player_max_hp * c.strike_heal_cap / 100), c.label, c.id, events, n[0] - 1)
	if c.echo_all > 0:
		var sum := 0
		for e in events:
			if e.type == &"damage_enemy" and not e.has("finisher"):
				sum += int(e.amount)
		if sum > 0 and _on(b):
			var from := events.size()
			_wave(b, sum * c.echo_all / 100 * k / 100, c.echo_symbol, events)
			if c.shock > 0 and _on(b) and b.units[b.target].alive():
				b.add_enemy_status(b.units[b.target], &"vulnerable", c.shock, b.rules.shock_turns, events)
			_tag(from, c.label, c.id, events, n)
			b._check_outcome(events)
	if c.end_block > 0 and _on(b):
		var ev := b.add_block(c.end_block, &"combo")
		ev.merge({"finisher": c.label, "fx": c.id, "spin": 0, "step": &"support"})
		events.append(ev)


static func _heal(b: Battle, amount: int, label: String, fx: StringName, events: Array[Dictionary], spin: int) -> void:
	var before := b.player_hp
	b.player_hp = mini(b.player_hp + maxi(amount, 0), b.player_max_hp)
	if b.player_hp > before:
		events.append({"type": &"heal", "amount": b.player_hp - before, "symbol": &"heart", "line": -1, "source": &"finisher", "finisher": label, "fx": fx, "spin": spin, "step": &"attack"})


# ---------------------------------------------------------------- 真覚醒・融合覚醒

## 満ちていれば放つ。rush: RUSH の回転か。
static func _awaken(b: Battle, events: Array[Dictionary], n: Array, rush: bool) -> void:
	if not b.awaken.is_empty() and int((b.awaken.gain as Dictionary).get("paid", 0)) > 0 and b.turn_paid > 0:
		events.append({"type": &"awaken_gauge", "id": StringName(b.awaken.id), "amount": 0, "value": b.awaken_gauge, "max": int(b.awaken.cap)})
	while not b.awaken.is_empty() and b.awaken_gauge >= int(b.awaken.cap) and _on(b):
		b.awaken_gauge -= int(b.awaken.cap)
		b.awaken_lit.clear()
		b.awaken_bursts += 1
		_burst(b, events, n, rush)


static func _burst(b: Battle, events: Array[Dictionary], n: Array, rush: bool) -> void:
	var h: Dictionary = b.awaken.burst
	var label := str(b.awaken.name)
	var fx := StringName("awaken_" + str(b.awaken.id))
	var pct := b.damage_percent() * (int((b.awaken.passive as Dictionary).get("rush_burst_percent", 100)) if rush else 100) / 100
	var sym: StringName = {"thunder_legacy": &"bolt", "blood_pact": &"skull"}.get(b.awaken.id, &"wild")
	var from := events.size()
	events.append({"type": &"awaken_burst", "id": StringName(b.awaken.id), "sub": StringName(b.awaken.sub), "text": label, "count": b.awaken_bursts})
	if int(h.get("shock", 0)) > 0 and b.units[b.target].alive():
		b.add_enemy_status(b.units[b.target], &"vulnerable", int(h.shock), b.rules.shock_turns, events)
	var all := int(h.get("power_all", 0))
	if all > 0:
		_wave(b, b._role_scaled(all, sym) * pct / 100, sym, events)
	var one := int(h.get("power_one", 0))
	if int(h.get("hp_percent", 0)) > 0:
		one += mini(b.units[b.target].max_hp * int(h.hp_percent) / 100, int(h.get("hp_cap", 1 << 30)))
	if one > 0 and b.units[b.target].alive():
		b._attack_enemies(b._role_scaled(one, sym) * pct / 100, sym, -1, events)
	var dealt := 0
	for i in range(from, events.size()):
		if events[i].type == &"damage_enemy":
			dealt += int(events[i].amount)
	_tag(from, label, fx, events, n)
	_heal(b, int(h.get("heal", 0)) + mini(dealt * int(h.get("lifesteal", 0)) / 100, int(h.get("lifesteal_cap", 12))), label, fx, events, n[0] - 1)
	if int(h.get("max_hp", 0)) > 0:
		b.player_max_hp += int(h.max_hp)
		b.player_hp += int(h.max_hp)
		events.append({"type": &"max_hp_gain", "amount": int(h.max_hp), "source": &"awaken", "finisher": label, "fx": fx, "spin": n[0] - 1, "step": &"attack"})
	if int(h.get("block", 0)) > 0:
		var ev := b.add_block(int(h.block), &"awaken")
		ev.merge({"finisher": label, "fx": fx, "spin": 0, "step": &"support"})
		events.append(ev)
	b.volt = mini(b.volt + int(h.get("volt", 0)), b.rules.volt_cap)
	b.bonus_spins += int(h.get("spins", 0))
	b._check_outcome(events)

class_name BattleSync
extends RefCounted
## 協力の戦闘の状態を、送受信できる値にする。ターンの始めの一致の確認（sum）と、ずれたときの合わせ直し（apply）に使う。
## 人は席の番号で並べるので、どの端末で作っても同じ中身になる。

const PLAYER: Array[String] = ["player_max_hp", "player_hp", "player_block", "gem_stacks", "turn", "charge_percent", "reflect_percent",
	"counter_percent", "gem_bonus_add", "skull_self_add", "role_power_bonus", "combo_strike_bonus", "fallen", "absent", "last_down", "last_role", "reel_haste", "sealed", "role_boost", "player_poison", "_fresh_status",
	"resonance_healed", "resonance_gold", "resonance_rage",
	"volt", "art_bank", "turn_roles", "turn_paid", "bash_percent", "keep_block_percent", "banked_strike", "turn_splash", "awaken", "awaken_gauge", "turn_start_gauge", "awaken_lit", "awaken_bursts", "awaken_prev"]


static func snapshot(battle: Battle) -> Dictionary:
	var players := {}
	var seats := {}
	for b in battle.everyone():
		seats[b.member] = b.order()
		var d := {}
		for k in PLAYER:
			var v: Variant = b.get(k)
			d[k] = v.duplicate(true) if v is Dictionary else v
		d["status"] = b.player_status.active.duplicate(true)
		players[b.order()] = d
	var units := []
	for u in battle.units:
		var d := {}
		for p in _unit_props(u):
			var v: Variant = u.get(p)
			d[p] = v.duplicate(true) if v is Dictionary else v
		d["status"] = u.statuses.active.duplicate(true)
		d["plan"] = _plan_of(u)
		var aims := []
		for m in u.aims:
			aims.append(int(seats.get(m, -1)))
		aims.sort()
		d["aims"] = aims
		units.append(d)
	return {"players": players, "units": units}


static func sum(battle: Battle) -> int:
	return hash(str(snapshot(battle)))


static func apply(s: Dictionary, battle: Battle) -> void:
	var members := {}
	for b in battle.everyone():
		members[b.order()] = b.member
		var d: Dictionary = (s.players as Dictionary).get(b.order(), {})
		for k in PLAYER:
			if d.has(k):
				b.set(k, d[k].duplicate(true) if d[k] is Dictionary else d[k])
		if d.has("status"):
			b.player_status.active = (d.status as Dictionary).duplicate(true)
	for i in mini(battle.units.size(), (s.units as Array).size()):
		var u := battle.units[i]
		var d: Dictionary = s.units[i]
		for p in _unit_props(u):
			if d.has(p):
				u.set(p, d[p].duplicate(true) if d[p] is Dictionary else d[p])
		u.statuses.active = (d.status as Dictionary).duplicate(true)
		var plan: Array = d.plan
		var list := u.data.phase_actions if int(plan[0]) == 1 else u.data.actions
		u.plan = list[int(plan[1])] if int(plan[1]) >= 0 and int(plan[1]) < list.size() else null
		u.aims = PackedInt32Array()
		for seat: int in d.aims:
			if members.has(seat):
				u.aims.append(int(members[seat]))


## そのまま送れる値だけ（敵の定義・状態異常・予告・狙いは別に扱う）。
static func _unit_props(u: EnemyUnit) -> Array[String]:
	var out: Array[String] = []
	for p in (u.get_script() as Script).get_script_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and not p.name in ["data", "statuses", "plan", "aims"]:
			out.append(p.name)
	return out


static func _plan_of(u: EnemyUnit) -> Array:
	var i := u.data.actions.find(u.plan)
	return [0, i] if i >= 0 else [1, u.data.phase_actions.find(u.plan)]

class_name EnemyTraits
extends RefCounted
## 敵の固有能力（docs/ENEMIES.md）。種類は EnemyData.trait_id、数値は trait_params、記憶は EnemyUnit.memo。
## Battle が決まった場面で呼ぶ。乱数もノードも使わない。起きたことは events へ足し、画面はそれを見せるだけ。

## 「違う種類の役」を覚えるときの並び（memo には番号で入れる）。
const ROLES: Array[StringName] = [&"sword", &"shield", &"heart", &"bolt", &"gem", &"skull", &"bar", &"seven"]
const ROLE_WORTH := {&"attack": 1, &"guard": 1, &"heal": 1, &"boost": 2, &"bonus": 4}


static func _tell(events: Array[Dictionary], u: EnemyUnit, key: StringName, text: String, good: bool) -> void:
	# good: プレイヤーにとって良いことか（表示の色）
	events.append({"type": &"trait", "unit": u.index, "key": key, "text": text, "good": good})


# ---------------------------------------------------------------- 行動の決定

## 固有能力が行動を決めるとき、その行動。null なら並びどおり。
static func plan(b: Battle, u: EnemyUnit) -> EnemyActionData:
	match u.data.trait_id:
		&"gaze":
			var a := u.action_at(u.intent_index)
			if a != null and a.kind == &"gaze":
				u.memo[&"reel"] = posmod(hash([b.ai_seed, b.turn, u.index, "reel"]), 3)
			return a
		&"life":
			if u.note(&"rest") <= 0 and weakest_ally(b, u) != null:
				return _find(u, &"heal_ally")
			return _nth_other(u, &"heal_ally")
		&"countdown":
			if u.note(&"left") <= 0:
				return _find(u, &"attack")
			return _find(u, &"count")
		&"gluttony":
			if u.note(&"digest") > 0:
				return _find(u, &"rest")
			if u.note(&"satiety") >= 100:
				return _find(u, &"devour")
			return _nth_other(u, &"rest", &"devour")
	return null


static func _find(u: EnemyUnit, kind: StringName) -> EnemyActionData:
	for a in u.actions():
		if a.kind == kind:
			return a
	return u.action_at(u.intent_index)


## 決まった種類を除いた並びの、いまの番の行動。
static func _nth_other(u: EnemyUnit, skip: StringName, skip2: StringName = &"") -> EnemyActionData:
	var list := u.actions().filter(func(a: EnemyActionData) -> bool: return a.kind != skip and a.kind != skip2)
	return list[posmod(u.intent_index, list.size())] if not list.is_empty() else null


## 傷ついた仲間のうち、HP の割合がいちばん低いもの。
static func weakest_ally(b: Battle, u: EnemyUnit) -> EnemyUnit:
	var best: EnemyUnit = null
	for o in b.units:
		if o != u and o.alive() and o.hp < o.max_hp and (best == null or o.hp * best.max_hp < best.hp * o.max_hp):
			best = o
	return best


## 戦闘の始まり。
static func setup(u: EnemyUnit) -> void:
	if u.data.trait_id == &"countdown":
		u.memo[&"left"] = u.param(&"count", 3)


# ---------------------------------------------------------------- 数値

## 受けるダメージの割合（%）。sym は当てた役（役によって変わる敵のため）。
static func damage_percent(b: Battle, u: EnemyUnit, sym: StringName = &"") -> int:
	match u.data.trait_id:
		&"locks":
			return u.param(&"open_percent", 150) if u.note(&"open") > 0 else 100 - u.param(&"guard_percent", 30)
		&"scales":
			if u.note(&"bare") > 0:
				return u.param(&"bare_percent", 150)
		&"masks":
			if u.broken == 0 and sym != &"" and u.note(&"mask") == ROLES.find(sym) + 1:
				return 100 - u.param(&"mask_percent", 60)
		&"shell":
			if u.note(&"shell") > 0:
				return 100 - u.param(&"guard_percent", 80)
			if u.note(&"open") > 0:
				return u.param(&"open_percent", 150)
		&"warden":
			if u.parts_left() > 0:
				return 100 - u.param(&"shield_percent", 40)
		&"gluttony":
			if u.note(&"digest") > 0:
				return u.param(&"digest_percent", 200)
		&"cores":
			if u.note(&"bare") > 0:
				return u.param(&"bare_percent", 200)
			if u.broken == 0 and active_cores(b, u).has(1):
				return 100 - u.param(&"blue_percent", 40)
	return 100


## 攻撃力に足す割合（%）。
static func attack_add(b: Battle, u: EnemyUnit) -> int:
	match u.data.trait_id:
		&"odds":
			return u.note(&"energy") * u.param(&"per_energy", 8)
		&"scales":
			return absi(u.note(&"tilt")) * u.param(&"per_tilt", 12)
		&"cores":
			return u.param(&"red_percent", 40) if active_cores(b, u).has(0) else 0
	return 0


static func hits(u: EnemyUnit, a: EnemyActionData) -> int:
	if u.data.trait_id == &"accel" and a.is_attack():
		return mini(maxi(a.hits, 1) + u.note(&"speed"), u.param(&"max_hits", 5))
	return maxi(a.hits, 1)


## いま有効な核の番号（0 赤 / 1 青 / 2 緑）。HP が減ると 2 つ同時に動く。
static func active_cores(b: Battle, u: EnemyUnit) -> PackedInt32Array:
	# 順番は固定（赤 → 青 → 緑）。壊れた核は飛ばす
	var want := 2 if u.hp * 100 <= u.max_hp * u.param(&"fast_hp_percent", 40) else 1
	var out := PackedInt32Array()
	for k in u.part_hp.size():
		var i := posmod(b.turn - 1 + k, u.part_hp.size())
		if u.part_hp[i] > 0 and out.size() < want:
			out.append(i)
	return out


# ---------------------------------------------------------------- プレイヤーの行動への反応

## 成立した 1 スピンが戦闘に反映されるとき（攻撃が当たる前）に、生きている敵ごとに呼ぶ。
static func on_action(b: Battle, u: EnemyUnit, action: SpinAction, rush: bool, events: Array[Dictionary]) -> void:
	match u.data.trait_id:
		&"gaze":
			if int(b.reel_haste.get("unit", -1)) == u.index:
				var r := int(b.reel_haste.reel)
				if r < action.grades.size() and int(action.grades[r]) <= 1:
					b.reel_haste = {}
					_tell(events, u, &"gaze_off", "視線を跳ね返した", true)
					b.hurt_unit(u, u.max_hp * u.param(&"backfire_percent", 12) / 100, &"gaze", events)
		&"locks":
			if u.note(&"open") > 0:
				return
			for role in action.roles():
				var bit := 1 << maxi(ROLES.find(role), 0)
				if not ROLES.has(role) or u.note(&"keys") & bit:
					continue
				u.memo[&"keys"] = u.note(&"keys") | bit
				var n := keys_open(u)
				events.append({"type": &"trait_gauge", "unit": u.index, "key": &"keys", "value": n, "max": locks(b, u), "text": "錠が開いた"})
				if n >= locks(b, u):
					_open_vault(u, events)
					return
		&"scales":
			var swing := 0
			for role in action.roles():
				swing += 1 if SpinAction.category(role) in [&"attack", &"bonus"] else -1
			if swing != 0:
				u.memo[&"moved"] = 1
				u.memo[&"tilt"] = clampi(u.note(&"tilt") + swing, -u.param(&"max_tilt", 4), u.param(&"max_tilt", 4))
				events.append({"type": &"trait_gauge", "unit": u.index, "key": &"tilt", "value": absi(u.note(&"tilt")), "max": u.param(&"max_tilt", 4), "text": "天秤が%sへ動いた" % ("攻め" if swing > 0 else "守り")})
		&"odds":
			var gain := 0
			for role in action.roles():
				gain += int(ROLE_WORTH[SpinAction.category(role)])
			_fill(events, u, &"energy", _share(b, u, &"energy", gain), u.param(&"max_energy", 10), "運を喰らった")
		&"countdown":
			if u.plan == null or u.plan.kind == &"rest":
				return
			u.memo[&"marks"] = u.note(&"marks") + _share(b, u, &"marks", action.grades.count(0))
			if u.note(&"marks") >= u.param(&"cancel_marks", 15):
				u.memo[&"marks"] = 0
				u.memo[&"late"] = 0
				u.memo[&"left"] = u.param(&"count", 3)
				u.memo[&"halt"] = 1
				b.bonus_spins += 1
				_tell(events, u, &"count_broken", "刻限を止めた　次のターン 追加スピン +1", true)
			elif u.note(&"late") == 0 and u.note(&"marks") >= u.param(&"delay_marks", 7):
				u.memo[&"late"] = 1
				u.memo[&"left"] = u.note(&"left") + 1
				if u.plan.is_attack():
					u.plan = _find(u, &"count")   # 大技の直前でも間に合う
				_tell(events, u, &"count_late", "刻限が 1 ターン延びた", true)
		&"gluttony":
			if u.note(&"digest") > 0:
				return
			var eat := 0
			for role in action.roles():
				match SpinAction.category(role):
					&"bonus": eat += u.param(&"eat_bonus", 24)
					&"boost": eat += u.param(&"eat_boost", 9)
					_: eat += u.param(&"eat_role", 6)
			_fill(events, u, &"satiety", _share(b, u, &"satiety", eat * (2 if rush else 1)), 100, "成立役を喰らった")
			if not b.sealed.is_empty() and int(b.sealed.unit) == u.index:
				for role in action.roles():
					if u.data.weak_roles.has(role):
						_return_symbol(b, u, events)
						break


## 開いた錠の数と、開けるのに要る数（協力では役が増えるので、人数に合わせて少し増やす）。
static func keys_open(u: EnemyUnit) -> int:
	var n := 0
	for i in ROLES.size():
		n += (u.note(&"keys") >> i) & 1
	return n


static func locks(b: Battle, u: EnemyUnit) -> int:
	return mini(u.param(&"locks", 3) + maxi(b.head_count, 1) - 1, 5)


static func _open_vault(u: EnemyUnit, events: Array[Dictionary]) -> void:
	u.memo[&"keys"] = 0
	u.memo[&"open"] = u.param(&"open_turns", 2)
	_tell(events, u, &"vault_open", "錠がすべて開いた　被ダメージ %d%%" % u.param(&"open_percent", 150), true)


## 協力では、成立役も目押しも人数ぶん増える。ゲージのたまる速さが 1 人のときと同じになるよう、人数で割る（余りは持ち越す）。
static func _share(b: Battle, u: EnemyUnit, key: StringName, gain: int) -> int:
	var n := b.head_count
	if n <= 1:
		return gain
	var rest := StringName("%s_rest" % key)
	var sum := u.note(rest) + gain
	u.memo[rest] = sum % n
	return sum / n


static func _fill(events: Array[Dictionary], u: EnemyUnit, key: StringName, gain: int, top: int, text: String) -> void:
	var was := u.note(key)
	u.memo[key] = mini(was + gain, top)
	if u.note(key) > was:
		events.append({"type": &"trait_gauge", "unit": u.index, "key": key, "value": u.note(key), "max": top, "text": text})


## 奪われた図柄を取り返す。その役はしばらく強くなる。
static func _return_symbol(b: Battle, u: EnemyUnit, events: Array[Dictionary]) -> void:
	b.role_boost = {"role": b.sealed.role, "percent": u.param(&"return_percent", 50), "turns": 2}
	_tell(events, u, &"unseal", "%sを取り返した　効果 +%d%%" % [SpinAction.NAMES.get(b.sealed.role, ""), u.param(&"return_percent", 50)], true)
	b.sealed = {}


## 攻撃が当たったあと。dealt は実際に減った HP。
static func after_hit(b: Battle, u: EnemyUnit, dealt: int, role: StringName, events: Array[Dictionary]) -> void:
	if u.alive() and u.phase == 0 and u.data.phase_hp_percent > 0 and u.hp * 100 <= u.max_hp * u.data.phase_hp_percent:
		_enter_phase(u, events)
	match u.data.trait_id:
		&"overcharge":
			if u.plan != null and u.note(&"halt") == 0 and (u.plan.kind == &"charge" or u.note(&"charging") > 0):
				u.memo[&"hurt"] = u.note(&"hurt") + dealt
				if u.note(&"hurt") * 100 >= u.max_hp * u.param(&"stop_percent", 22):
					_stop_charge(u)
					_tell(events, u, &"charge_stop", "過充電を止めた", true)
		&"warden":
			if u.note(&"counter") > 0:
				u.memo[&"taken"] = u.note(&"taken") + dealt
			_hit_part(b, u, 0, dealt, role, events)
		&"masks":
			var r := ROLES.find(role)
			if r >= 0 and dealt > 0:
				var key := StringName("hurt_%d" % r)
				u.memo[key] = u.note(key) + dealt
		&"cores":
			if u.note(&"bare") == 0:
				for i in active_cores(b, u):
					_hit_part(b, u, i, dealt, role, events)


static func _stop_charge(u: EnemyUnit) -> void:
	u.memo[&"halt"] = 1
	u.memo[&"hurt"] = 0
	u.memo[&"charging"] = 0
	u.intent_index = -1   # 次は並びの始めから


static func _enter_phase(u: EnemyUnit, events: Array[Dictionary]) -> void:
	u.phase = 1
	u.intent_index = -1
	events.append({"type": &"enemy_phase", "unit": u.index, "phase": 1})


static func _hit_part(b: Battle, u: EnemyUnit, i: int, dealt: int, role: StringName, events: Array[Dictionary]) -> void:
	if i >= u.part_hp.size() or u.part_hp[i] <= 0 or dealt <= 0:
		return
	var p: Dictionary = u.data.parts[i]
	u.part_hp[i] = maxi(u.part_hp[i] - dealt * (2 if role == p.get("weak", &"") else 1), 0)
	if u.part_hp[i] > 0:
		return
	events.append({"type": &"part_break", "unit": u.index, "part": i, "name": p.name})
	u.parts_broken[p.id] = true
	if u.data.trait_id == &"warden" and u.phase == 0:
		_enter_phase(u, events)
	elif u.data.trait_id == &"cores" and u.parts_left() == 0:
		u.memo[&"bare"] = u.param(&"bare_turns", 3)
		_tell(events, u, &"core_bare", "中央の核が露出した", true)


static func on_break(b: Battle, u: EnemyUnit, events: Array[Dictionary]) -> void:
	match u.data.trait_id:
		&"locks":
			if u.note(&"open") == 0:
				_open_vault(u, events)
		&"scales":
			u.memo[&"tilt"] = 0
			_tell(events, u, &"scale_reset", "天秤が水平に戻った", true)
		&"masks":
			u.memo[&"mask"] = 0
			_forget_hurt(u)
			_tell(events, u, &"mask_off", "仮面が外れた", true)
		&"accel":
			u.memo[&"speed"] = 0
		&"shell":
			u.memo[&"shell"] = 0
		&"overcharge":
			_stop_charge(u)
			u.memo[&"halt"] = 0   # ブレイクだけで 1 回休む
		&"thief":
			if u.plan != null and (u.plan.kind == &"steal" or u.plan.kind == &"charge"):
				b.bonus_spins += 1
				_tell(events, u, &"steal_stop", "時間を守った　次のターン 追加スピン +1", true)
				u.intent_index = -1
		&"odds":
			var e := u.note(&"energy")
			u.memo[&"energy"] = 0
			if e > 0:
				_tell(events, u, &"energy_back", "喰らった運が逆流した", true)
				b.hurt_unit(u, u.max_hp * e * u.param(&"backflow_percent", 2) / 100, &"backflow", events)
		&"warden":
			u.memo[&"counter"] = 0
			_hit_part(b, u, 0, maxi(u.max_hp * int(u.data.parts[0].hp_percent) / 200, 1), &"", events)
		&"gluttony":
			u.memo[&"satiety"] = u.note(&"satiety") / 2
			if not b.sealed.is_empty():
				_return_symbol(b, u, events)


# ---------------------------------------------------------------- 敵の番

## 固有の理由で動けないなら、その説明。動けるなら空。
static func halted(u: EnemyUnit) -> String:
	if u.note(&"halt") > 0:
		u.memo[&"halt"] = 0
		return "動きが止まっている"
	return ""


## 固有の行動。処理したら true（ふつうの攻撃・防御などは Battle が処理する）。
static func execute(b: Battle, u: EnemyUnit, a: EnemyActionData, events: Array[Dictionary]) -> bool:
	match a.kind:
		&"gaze":
			b.reel_haste = {"reel": u.note(&"reel"), "percent": a.value, "unit": u.index}
			_tell(events, u, &"gaze", "%sリールが %d%% 速くなる" % [["左", "中", "右"][u.note(&"reel")], a.value], false)
		&"shell":
			u.memo[&"shell"] = 1
			_tell(events, u, &"shell", "殻にこもった", false)
		&"heal_ally":
			var o := weakest_ally(b, u)
			if o == null:
				o = u
			var n := mini(o.max_hp * a.value / 100, o.max_hp - o.hp)
			o.hp += n
			events.append({"type": &"enemy_heal", "unit": o.index, "amount": n, "from": u.index})
		&"steal":
			b.spin_penalty = maxi(b.spin_penalty, a.value)
			b.time_stolen = true
			events.append({"type": &"jammed", "amount": b.spin_penalty, "unit": u.index})
		&"mimic":
			_mimic(b, u, a, events)
		&"counter":
			u.memo[&"counter"] = a.value
			u.memo[&"taken"] = 0
			_tell(events, u, &"counter", "反撃の構え　次に受けたダメージの %d%% を返す" % a.value, false)
		&"rest":
			_tell(events, u, &"rest", "消化している" if u.data.trait_id == &"gluttony" else "動けない", true)
		_:
			return false
	return true


## 最後に成立した役の性質をまねる。強さは行動の value が上限。
static func _mimic(b: Battle, u: EnemyUnit, a: EnemyActionData, events: Array[Dictionary]) -> void:
	match mimic_kind(b):
		&"guard":
			u.block += a.value
			events.append({"type": &"enemy_block", "amount": a.value, "unit": u.index})
		&"heal":
			var n := mini(a.value, u.max_hp - u.hp)
			u.hp += n
			events.append({"type": &"enemy_heal", "unit": u.index, "amount": n, "from": u.index})
		&"boost":
			u.strength_percent = mini(u.strength_percent + 10, u.param(&"max_boost", 30))
			events.append({"type": &"enemy_buff", "percent": u.strength_percent, "unit": u.index})
		&"bonus":
			b.enemy_attack(u, a.value * 160 / 100, 1, events)
		_:
			b.enemy_attack(u, a.value, 1, events)


static func mimic_kind(b: Battle) -> StringName:
	return SpinAction.category(b.last_role) if b.last_role != &"" else &"attack"


## 行動の直前。前のターンの構えを片付ける。
static func before_act(b: Battle, u: EnemyUnit, events: Array[Dictionary]) -> void:
	if u.data.trait_id == &"shell":
		u.memo[&"shell"] = 0
		u.memo[&"open"] = 0
	if u.note(&"counter") > 0:
		var back := mini(u.note(&"taken") * u.note(&"counter") / 100, b.player_max_hp * u.param(&"counter_cap_percent", 30) / 100)
		u.memo[&"counter"] = 0
		if back > 0:
			_tell(events, u, &"counter_hit", "受けた力を返した", false)
			b.enemy_attack(u, back, 1, events, true)


## 行動したあと。
static func after_act(b: Battle, u: EnemyUnit, a: EnemyActionData, events: Array[Dictionary]) -> void:
	match u.data.trait_id:
		&"accel":
			u.memo[&"speed"] = mini(u.note(&"speed") + 1, u.param(&"max_hits", 5))
		&"shell":
			if a.is_attack():
				u.memo[&"open"] = 1
		&"life":
			u.memo[&"rest"] = u.param(&"cooldown", 2) if a.kind == &"heal_ally" else u.note(&"rest") - 1
		&"overcharge":
			u.memo[&"charging"] = 1 if a.kind == &"charge" else 0
			if a.is_attack():
				u.memo[&"hurt"] = 0
		&"countdown":
			if a.kind == &"count":
				u.memo[&"left"] = u.note(&"left") - 1
			elif a.is_attack():
				u.memo[&"left"] = u.param(&"count", 3)
				u.memo[&"marks"] = 0
				u.memo[&"late"] = 0
		&"gluttony":
			if a.kind == &"devour":
				u.memo[&"satiety"] = 0
				u.memo[&"digest"] = 1
			elif a.kind == &"rest":
				u.memo[&"digest"] = 0
			elif u.phase > 0 and b.sealed.is_empty() and u.note(&"seal_rest") <= 0 and b.last_role != &"" and SpinAction.category(b.last_role) != &"bonus":
				# 第 2 段階: 最後に成立した役の図柄を奪う（大当たりの図柄は奪わない。数ターンで必ず戻る）
				b.sealed = {"role": b.last_role, "turns": u.param(&"seal_turns", 2), "unit": u.index}
				u.memo[&"seal_rest"] = u.param(&"seal_rest", 4)
				_tell(events, u, &"seal", "%sの図柄を奪った" % SpinAction.NAMES.get(b.last_role, ""), false)
			u.memo[&"seal_rest"] = u.note(&"seal_rest") - 1
		&"locks":
			if u.note(&"open") > 0:
				u.memo[&"open"] = u.note(&"open") - 1
				if u.note(&"open") == 0:
					_tell(events, u, &"vault_close", "金庫が閉じた　%d つの錠が掛かる" % locks(b, u), false)
		&"scales":
			var level := u.note(&"tilt") == 0 and u.note(&"moved") > 0
			u.memo[&"bare"] = 1 if level else 0
			u.memo[&"moved"] = 0
			if level:
				_tell(events, u, &"scale_level", "天秤が釣り合った　次のターン 被ダメージ %d%%" % u.param(&"bare_percent", 150), true)
		&"masks":
			_choose_mask(u, events)
		&"cores":
			if active_cores(b, u).has(2):
				var n := mini(u.max_hp * u.param(&"green_percent", 3) / 100, u.max_hp - u.hp)
				u.hp += n
				if n > 0:
					events.append({"type": &"enemy_heal", "unit": u.index, "amount": n, "from": u.index})
			if u.note(&"bare") > 0:
				u.memo[&"bare"] = u.note(&"bare") - 1
				if u.note(&"bare") == 0:
					for i in u.part_hp.size():
						u.part_hp[i] = maxi(u.max_hp * int(u.data.parts[i].hp_percent) / 100, 1)
					_tell(events, u, &"core_close", "3 つの核が再び灯った", false)


## このターンにいちばん痛かった役の仮面をかぶる。
static func _choose_mask(u: EnemyUnit, events: Array[Dictionary]) -> void:
	var best := -1
	for i in ROLES.size():
		if u.note(StringName("hurt_%d" % i)) > (u.note(StringName("hurt_%d" % best)) if best >= 0 else 0):
			best = i
	_forget_hurt(u)
	if best < 0 or best + 1 == u.note(&"mask"):
		return
	u.memo[&"mask"] = best + 1
	_tell(events, u, &"mask", "%sの仮面をかぶった　%sのダメージ −%d%%" % [SpinAction.NAMES.get(ROLES[best], ""), SpinAction.NAMES.get(ROLES[best], ""), u.param(&"mask_percent", 60)], false)


static func _forget_hurt(u: EnemyUnit) -> void:
	for i in ROLES.size():
		u.memo.erase(StringName("hurt_%d" % i))


# ---------------------------------------------------------------- 画面に出す値

## 固有ゲージ。{} なら無し。{ name, value, max, text }
static func gauge(b: Battle, u: EnemyUnit) -> Dictionary:
	match u.data.trait_id:
		&"locks":
			if u.note(&"open") == 0:
				return {"name": "開いた錠", "value": keys_open(u), "max": locks(b, u)}
		&"scales":
			var t := u.note(&"tilt")
			return {"name": "天秤　%s" % ("水平" if t == 0 else "攻めへ" if t > 0 else "守りへ"), "value": absi(t), "max": u.param(&"max_tilt", 4)}
		&"accel":
			return {"name": "加速", "value": u.note(&"speed"), "max": u.param(&"max_hits", 5) - 1}
		&"odds":
			return {"name": "喰らった運", "value": u.note(&"energy"), "max": u.param(&"max_energy", 10)}
		&"countdown":
			return {"name": "刻限を止める PERFECT", "value": u.note(&"marks"), "max": u.param(&"cancel_marks", 15)}
		&"gluttony":
			return {"name": "満腹度", "value": u.note(&"satiety"), "max": 100}
		&"overcharge":
			if u.note(&"charging") > 0 or (u.plan != null and u.plan.kind == &"charge"):
				return {"name": "中断まで", "value": u.note(&"hurt"), "max": maxi(u.max_hp * u.param(&"stop_percent", 22) / 100, 1)}
		&"warden":
			if u.parts_left() > 0:
				return {"name": "盾", "value": u.part_hp[0], "max": maxi(u.max_hp * int(u.data.parts[0].hp_percent) / 100, 1)}
	return {}


## いまの構え（短い言葉）。
static func stance(b: Battle, u: EnemyUnit) -> String:
	if u.broken > 0:
		return "ブレイク中　被ダメージ %d%%" % b.break_rules.broken_damage_percent
	match u.data.trait_id:
		&"locks":
			if u.note(&"open") > 0:
				return "金庫が開いている　被ダメージ %d%%" % u.param(&"open_percent", 150)
			return "施錠　被ダメージ −%d%%" % u.param(&"guard_percent", 30)
		&"scales":
			if u.note(&"bare") > 0:
				return "天秤が釣り合った　被ダメージ %d%%" % u.param(&"bare_percent", 150)
		&"masks":
			if u.note(&"mask") > 0:
				return "%sの仮面　%sのダメージ −%d%%" % [SpinAction.NAMES.get(ROLES[u.note(&"mask") - 1], ""), SpinAction.NAMES.get(ROLES[u.note(&"mask") - 1], ""), u.param(&"mask_percent", 60)]
			return "素顔"
		&"shell":
			if u.note(&"shell") > 0:
				return "石殻　被ダメージ −%d%%" % u.param(&"guard_percent", 80)
			if u.note(&"open") > 0:
				return "殻が開いている　被ダメージ %d%%" % u.param(&"open_percent", 150)
		&"warden":
			if u.note(&"counter") > 0:
				return "反撃の構え"
		&"countdown":
			return "大技まで %d" % maxi(u.note(&"left"), 0)
		&"gluttony":
			if u.note(&"digest") > 0:
				return "消化中　被ダメージ %d%%" % u.param(&"digest_percent", 200)
		&"cores":
			if u.note(&"bare") > 0:
				return "中央核 露出　あと %d ターン" % u.note(&"bare")
			var names := PackedStringArray()
			for i in active_cores(b, u):
				names.append(str(u.data.parts[i].name))
			return "・".join(names)
	return ""

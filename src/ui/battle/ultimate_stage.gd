class_name UltimateStage
extends RefCounted
## 必殺技の見せ方（表示層）。BattlePresenter が、必殺技の行動の番で呼ぶ。計算は済んでいて、ここでは出来事を順に見せるだけ。
## 演出速度が最小のときや、設定で専用演出を切っているときは、短い版を出す。

## 空中で見せる斬撃の上限（多すぎるぶんは最後の 1 振りにまとめる）。
const MAX_CUTS := 8

var p: BattlePresenter


func _init(presenter: BattlePresenter) -> void:
	p = presenter


## u: SpinAction.ultimate。戻り値は続けてよいか。終わったとき、剣士は敵の手前、魔法使いと銃の人は元の位置にいる。
func play(u: Dictionary, events: Array, token: int) -> bool:
	var hits: Array[Dictionary] = []   # 1 発ごとの { unit, amount, rest: ほかに見せる出来事 }
	var loud: Array[Dictionary] = []
	var total := 0
	for e: Dictionary in events:
		var direct: bool = e.type == &"damage_enemy" and e.get("source", &"") == &"ultimate"
		if direct:
			total += int(e.amount)
		if direct and (hits.is_empty() or int(e.hit) != int(hits[-1].hit)):
			hits.append({"hit": e.hit, "unit": int(e.unit), "amount": int(e.amount), "rest": []})
			if int(e.get("shield", 0)) > 0:
				hits[-1].rest.append({"type": &"shield", "unit": e.unit, "amount": e.shield})
		elif e.type == &"damage_enemy" or e.type == &"break_gain" or e.type == &"trait_gauge":
			if not hits.is_empty():
				hits[-1].rest.append(e)
		elif e.type != &"overkill" or not p.party.on():
			loud.append(e)
	if hits.is_empty():
		return await p._play_loud(loud, token)
	var id := StringName(str(u.id))
	var full := p._want_special(id)
	_aim(hits[0].unit)
	var ok := false
	match [StringName(str(u.style)), full]:
		[&"meteor", true]: ok = await _meteor(u, hits, token)
		[&"meteor", false]: ok = await _meteor_brief(u, hits, token)
		[&"gun", true]: ok = await _gun(u, hits, token)
		[&"gun", false]: ok = await _gun_brief(u, hits, token)
		[_, true]: ok = await _blade(u, hits, token)
		_: ok = await _blade_brief(u, hits, token)
	if not ok:
		return false
	if hits.size() > 1:
		p._show_title("合計 %d" % total, 0.7, p.stage.field.ally.data.color.lerp(Color.WHITE, 0.5))
	p._flush_pending()
	return await p._play_loud(loud, token)


func _aim(unit: int) -> void:
	if unit != p.stage.field.focus:
		p._focus(unit)


func _land(h: Dictionary, symbol: StringName, power: float, heavy: bool, shake: float, twist: float, big: bool = false) -> void:
	p._pending.append_array(h.rest)
	p._land(symbol, int(h.amount), power, heavy, shake, twist, big)


## 主人公を飛ばす。いつも敵のほうを向く。
func _fly(to: Vector3, seconds: float, token: int) -> bool:
	var ally := p.stage.field.ally
	var from := ally.position
	var goal := p.stage.field.enemy_markers[p.stage.field.focus].position
	var t := 0.0
	while t < 1.0:
		await p.get_tree().process_frame
		if token != p._token:
			return false
		t = minf(t + p._real_delta() * p.director.rate * p.stage.BATTLE_CONFIG.speed / seconds, 1.0)
		ally.position = from.lerp(to, t)
		var d := goal - ally.position
		ally.rotation.y = atan2(d.x, d.z)
	return true


func _begin(dim: float) -> void:
	p._set_special(true)
	p._hush = true
	AudioManager.pause_bgm(0.05)
	p.stage.field.set_dim(dim, 0.2)


func _end() -> void:
	p.stage.field.set_dim(0.0, 0.15)
	p._end_hush(0.4)


# ---------------------------------------------------------------- 天翔斬

func _blade(u: Dictionary, hits: Array[Dictionary], token: int) -> bool:
	var field := p.stage.field
	var ally := field.ally
	var color := ally.data.color
	var layer := field.fx_layer
	var symbol := StringName(str(u.role))
	_begin(0.45)
	p.director.shot(&"SIDE", 0.0)
	ally.play_battle(&"iai_ready")
	p.fx.charge(color, 3, 0.7)
	AudioManager.play(&"battle_charge", -1.0)
	p._show_title(str(u.name), 1.0, color.lerp(Color.WHITE, 0.45))
	if not await p._wait(0.55, token):
		return false
	# 跳躍
	p.director.shot(&"LEAP", 0.0)
	UltimateFx.leap(layer, p.fx.ally_foot(), color)
	AudioManager.play(&"ult_leap")
	ally.play_battle(&"rise", 0.0)
	p.fx.trail.follow(field.weapon)
	p._trail(color)
	p.stage.camera.shake(0.5, 0.25)
	if not await _fly(p._near_point().lerp(field.ally_markers[0].position, 0.45) + Vector3(0, 4.4, 0), 0.34, token):
		return false
	if not await p._wait(0.10, token):
		return false
	# 空中の連続斬り（最後の 1 発は急降下に残す）
	var cuts := hits.slice(0, mini(hits.size() - 1, MAX_CUTS))
	var last: Dictionary = hits[-1].duplicate()
	last.rest = (hits[-1].rest as Array).duplicate()
	for h in hits.slice(cuts.size(), hits.size() - 1):
		if h.unit == last.unit:
			last.amount += h.amount
		last.rest.append_array(h.rest)
	p.director.shot(&"AIR", 0.0)
	for i in cuts.size():
		var h: Dictionary = cuts[i]
		_aim(h.unit)
		var c := field.to_local(field.enemy_center())
		var side := 1.0 if i % 2 == 0 else -1.0
		var back := (field.ally_markers[0].position - c) * Vector3(1, 0, 1)
		var right := back.normalized().cross(Vector3.UP)
		if not await _fly(c + back.normalized() * 1.9 + right * side * 1.7 + Vector3(0, 0.5 + 0.35 * (i % 3), 0), 0.075, token):
			return false
		ally.play_battle(&"air_a" if i % 2 == 0 else &"air_b", 0.0)
		if not await p._wait(0.05, token):
			return false
		UltimateFx.air_cut(layer, field.enemy_center() + Vector3(0, 0.25 * (i % 3) - 0.2, 0), p.fx.forward(), p.stage.camera.global_basis.x, color.lerp(Color(1.0, 0.86, 0.5), 0.35 * (i % 2)), i)
		AudioManager.play(&"ult_slash", -4.0 + 0.6 * i, 1.0 + 0.05 * i)
		_land(h, symbol, minf(0.35 + 0.07 * i, 0.8), false, 0.7, side)
		if not await p._wait(0.10, token):
			return false
	# 敵の真上へ → 一瞬の静止 → 急降下
	_aim(last.unit)
	p.director.shot(&"HEAVY_LOW", 0.0)
	ally.play_battle(&"dive", 0.05)
	var near := p._near_point()
	if not await _fly(near + Vector3(0, 6.0, 0), 0.16, token):
		return false
	BattleVfx.star(layer, p.fx.weapon_tip(), 2.6, color, 0.3)
	AudioManager.play(&"battle_swing_heavy", -2.0)
	if not await p._wait(0.20, token):
		return false
	if not await _fly(near, 0.085, token):
		return false
	ally.play_battle(&"land", 0.0)
	_end()
	UltimateFx.sky_split(layer, p.fx.enemy_foot(), p.fx.contact_point(), p.fx.forward(), color)
	AudioManager.play(&"ult_dive")
	_land(last, symbol, 1.0, true, 1.5, 0.0, true)
	p.stage.flash.flash(color.lerp(Color.WHITE, 0.3), FxSettings.flash_amount(0.22), 0.3)
	if not await p._wait(0.55, token):
		return false
	p.fx.trail.on = false
	p.director.shot(&"WIDE", 0.40)
	if not await p._wait(0.45, token):
		return false
	p._set_special(false)
	return true


func _blade_brief(u: Dictionary, hits: Array[Dictionary], token: int) -> bool:
	var field := p.stage.field
	var color := field.ally.data.color
	p._show_title(str(u.name), 0.6, color.lerp(Color.WHITE, 0.45))
	p.director.shot(&"IMPACT", 0.0)
	p.fx.dash(color)
	if not await _fly(p._near_point(), 0.14, token):
		return false
	field.ally.play_battle(&"slash_c")
	if not await p._wait(BattleMoves.hit_time(&"slash_c"), token):
		return false
	UltimateFx.sky_split(field.fx_layer, p.fx.enemy_foot(), p.fx.contact_point(), p.fx.forward(), color)
	AudioManager.play(&"ult_dive", -2.0)
	return await _land_all(hits, StringName(str(u.role)), token)


## 全部の当たりを 1 度に見せる（短い版）。
func _land_all(hits: Array[Dictionary], symbol: StringName, token: int) -> bool:
	var sum := hits[0].duplicate()
	sum.rest = (hits[0].rest as Array).duplicate()
	for h in hits.slice(1):
		sum.rest.append_array(h.rest)
		if h.unit == sum.unit:
			sum.amount += h.amount
		else:
			sum.rest.append({"type": &"damage_enemy", "unit": h.unit, "amount": h.amount, "symbol": symbol})
	_land(sum, symbol, 1.0, true, 1.2, 0.0, true)
	return await p._wait(0.40, token)


# ---------------------------------------------------------------- メテオ

func _meteor(u: Dictionary, hits: Array[Dictionary], token: int) -> bool:
	var field := p.stage.field
	var ally := field.ally
	var color := ally.data.color
	var layer := field.fx_layer
	var foot := p.fx.ally_foot()
	_begin(0.60)
	# 詠唱: 足元に陣が開き、星の光が杖へ集まる
	p.director.shot(&"CHANT", 0.0)
	ally.play_battle(&"chant")
	AudioManager.play(&"meteor_chant")
	UltimateFx.sigil(layer, foot + Vector3(0, 0.07, 0), 2.5, color, 2.6, Vector3.UP, 0.32)
	BattleVfx.motes(layer, foot, 2.2, 70, color, 2.0, 2.6)
	BattleVfx.light(layer, foot + Vector3(0, 1.2, 1.0), color, 4.0, 7.0, 2.4)
	p._show_title("星よ、天より墜ちよ", 0.75, Color(0.80, 0.90, 1.0))
	if not await p._wait(0.50, token):
		return false
	BattleVfx.gather(layer, p.fx.weapon_tip(), 2.4, 90, color, 0.6)
	BattleVfx.column(layer, foot, 1.0, 5.0, color, 1.2, 0.7)
	p.director.shot(&"FACE", 0.55)
	if not await p._wait(0.60, token):
		return false
	# 空に大きな陣が開く
	var goal := p.fx.enemy_foot()
	var sky := goal + Vector3(2.6, 11.5, -3.4)
	var fall := (goal - sky).normalized()
	p.director.shot(&"METEOR", 0.0)
	UltimateFx.sigil(layer, sky, 6.4, color, 2.3, -fall, 0.30)
	UltimateFx.sigil(layer, sky - fall * 1.4, 4.0, Color(1.0, 0.66, 0.30), 2.0, -fall, 0.35)
	BattleVfx.arcs(layer, sky, 3.6, 10, color, 0.7)
	p._show_title(str(u.name), 1.0, Color(1.0, 0.80, 0.52))
	AudioManager.play(&"battle_summon", -3.0)
	if not await p._wait(0.72, token):
		return false
	# 振り下ろすと、隕石が陣を破って落ちる
	ally.play_battle(&"call_star", 0.0)
	AudioManager.play(&"meteor_fall")
	var time := 0.80
	var at := field.enemy_center()
	var k := maxf(p.director.rate * p.stage.BATTLE_CONFIG.speed, 0.01)
	UltimateFx.meteor(layer, sky - fall * 5.0, at, 4.6, time / k)
	UltimateFx.shards(layer, goal, 7, 5.0, time / k)
	p.stage.camera.shake(0.35, 0.8)
	if not await p._wait(time * 0.52, token):
		return false
	p.director.shot(&"ENEMY_LOW", 0.0)
	p.stage.camera.shake(0.7, 0.4)
	if not await p._wait(time * 0.48, token):
		return false
	_hit(u, hits[0], at, goal)
	if not await p._wait(0.18, token):
		return false
	p.director.shot(&"WIDE", 0.55)
	p.stage.camera.shake(0.8, 0.7)
	if not await p._wait(0.85, token):
		return false
	p._set_special(false)
	field.reset_ally()
	return true


func _hit(u: Dictionary, h: Dictionary, at: Vector3, goal: Vector3) -> void:
	var field := p.stage.field
	_end()
	UltimateFx.impact(field.fx_layer, goal, field.enemy_size())
	AudioManager.play(&"meteor_impact")
	p.fx._punch(at, 1.6, 1.0, UltimateFx.FIRE, 0.55)
	p.stage.flash.flash(Color(1.0, 0.72, 0.45), FxSettings.flash_amount(0.22), 0.40)
	_land(h, StringName(str(u.role)), 1.0, true, 1.6, 0.0, true)
	for e: Dictionary in h.rest:   # 衝撃波が届いたほかの敵
		if e.type == &"damage_enemy":
			var i := int(e.unit)
			field.enemies[i].play_hit(0.8, 1.0)
			field.enemies[i].jolt(0.12, 0.35)
			BattleVfx.star(field.fx_layer, field.enemy_center(i), 3.6, UltimateFx.FIRE, 0.3)
			BattleVfx.sparks(field.fx_layer, field.enemy_center(i), Vector3.UP, 40, 10.0, UltimateFx.FIRE, 80.0, 0.6)


func _meteor_brief(u: Dictionary, hits: Array[Dictionary], token: int) -> bool:
	var field := p.stage.field
	p._show_title(str(u.name), 0.7, Color(1.0, 0.80, 0.52))
	p.director.shot(&"SKY", 0.0)
	field.ally.play_battle(&"spell_b")
	var goal := p.fx.enemy_foot()
	UltimateFx.sigil(field.fx_layer, goal + Vector3(0, 0.07, 0), 3.4, field.ally.data.color, 0.9, Vector3.UP, 0.25)
	AudioManager.play(&"meteor_fall", -3.0, 1.6)
	var k := maxf(p.director.rate * p.stage.BATTLE_CONFIG.speed, 0.01)
	UltimateFx.meteor(field.fx_layer, goal + Vector3(3.0, 13.0, -3.0), field.enemy_center(), 3.2, 0.42 / k)
	if not await p._wait(0.42, token):
		return false
	_hit(u, hits[0], field.enemy_center(), goal)
	if not await p._wait(0.45, token):
		return false
	field.reset_ally()
	return true


# ---------------------------------------------------------------- フルオート

## 弾を込めて構え、弾倉が空になるまで撃ちつづける。最後の 1 発で吹き飛ばす。
func _gun(u: Dictionary, hits: Array[Dictionary], token: int) -> bool:
	var field := p.stage.field
	var ally := field.ally
	var color := ally.data.color
	var layer := field.fx_layer
	var symbol := StringName(str(u.role))
	_begin(0.50)
	p.director.shot(&"FACE", 0.0)
	ally.play_battle(&"gun_up")
	AudioManager.play(&"gun_load")
	if not await p._wait(0.52, token):
		return false
	ally.kick(0.7)
	BattleVfx.star(layer, p.fx.weapon_tip(), 1.4, color, 0.25)
	if not await p._wait(0.22, token):
		return false
	p.director.shot(&"SIDE", 0.0)
	ally.play_battle(&"gun_aim")
	p.fx.charge(color, 2, 0.4)
	p._show_title(str(u.name), 1.1, color.lerp(Color.WHITE, 0.45))
	if not await p._wait(0.40, token):
		return false
	# 連射。当たり 1 つにつき 3 発の弾を見せ、途中で構図を替える
	var cuts := hits.slice(0, hits.size() - 1)
	var shots: Array[StringName] = [&"GUN", &"SLASH_L", &"BEHIND", &"SLASH_LOW"]
	for i in cuts.size():
		var h: Dictionary = cuts[i]
		_aim(h.unit)
		ally.rotation.y = field.ally_yaw()
		if i % 3 == 0:
			p.director.shot(shots[i / 3 % shots.size()], 0.0)
		for s in 3:
			var at := p.fx.contact_point(FxSettings.rng.randf_range(-0.6, 0.7)) + p.stage.camera.global_basis.x * FxSettings.rng.randf_range(-0.7, 0.7)
			p.gun_shot(color, 0.8, at)
			if not await p._wait(0.034, token):
				return false
			GunFx.hit(layer, at, -p.fx.forward(), color, 0.35 + 0.05 * i)
		_land(h, symbol, minf(0.30 + 0.05 * i, 0.7), false, 0.6, 1.0 if i % 2 == 0 else -1.0)
	# 一瞬の間 → 最後の 1 発
	var last: Dictionary = hits[-1]
	_aim(last.unit)
	ally.rotation.y = field.ally_yaw()
	p.director.shot(&"FINISH", 0.0)
	AudioManager.play(&"gun_shells", -4.0)
	if not await p._wait(0.30, token):
		return false
	p.gun_shot(color, 2.0, p.fx.contact_point())
	_end()
	if not await p._wait(0.05, token):
		return false
	_blast(last, symbol, color)
	if not await p._wait(0.60, token):
		return false
	p.director.shot(&"WIDE", 0.40)
	if not await p._wait(0.45, token):
		return false
	p._set_special(false)
	field.reset_ally()
	return true


func _blast(h: Dictionary, symbol: StringName, color: Color) -> void:
	var field := p.stage.field
	UltimateFx.impact(field.fx_layer, p.fx.enemy_foot(), field.enemy_size(), true)
	GunFx.hit(field.fx_layer, p.fx.contact_point(), -p.fx.forward(), color, 1.0)
	AudioManager.play(&"gun_blast")
	_land(h, symbol, 1.0, true, 1.5, 0.0, true)
	p.stage.flash.flash(color.lerp(Color.WHITE, 0.3), FxSettings.flash_amount(0.20), 0.3)


func _gun_brief(u: Dictionary, hits: Array[Dictionary], token: int) -> bool:
	var field := p.stage.field
	var color := field.ally.data.color
	p._show_title(str(u.name), 0.6, color.lerp(Color.WHITE, 0.45))
	p.director.shot(&"BEHIND", 0.0)
	field.ally.play_battle(&"gun_aim")
	if not await p._wait(0.14, token):
		return false
	for i in 8:
		var at := p.fx.contact_point(0.5 * sin(i * 2.4)) + p.stage.camera.global_basis.x * (0.5 * cos(i * 1.7))
		p.gun_shot(color, 0.8, at)
		if not await p._wait(0.035, token):
			return false
		GunFx.hit(field.fx_layer, at, -p.fx.forward(), color, 0.4)
	p.director.shot(&"IMPACT", 0.0)
	AudioManager.play(&"gun_blast", -3.0)
	if not await _land_all(hits, StringName(str(u.role)), token):
		return false
	field.reset_ally()
	return true

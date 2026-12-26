class_name PartyStage
extends Node
## 協力の戦闘の見せ方: 仲間の並び・支援・同時攻撃・連携・被弾・倒れと復帰。BattlePresenter が進行の拍に合わせて呼ぶ。
## 計算はしない。仲間のダメージは仲間ごとにまとめて、全員が重なるように見せる（人数ぶん順番に待たせない）。

const LINK_COLOR := {&"ultimate": Color(1.0, 0.42, 0.80), &"double_jackpot": Color(1.0, 0.36, 0.18), &"resonance": Color(0.36, 0.92, 1.0),
	&"linked_bolt": Color(1.0, 0.78, 0.18), &"joint_guard": Color(0.36, 0.66, 1.0),
	&"spellblade": Color(0.55, 1.0, 0.62), &"sanctified_guard": Color(0.62, 1.0, 0.80), &"star_offering": Color(0.80, 0.46, 1.0)}
const RESCUE_COLOR := Color(0.52, 1.0, 0.72)
const WARD_COLOR := Color(0.64, 0.86, 1.0)
## 仲間が動き始める間隔（秒）。
const STAGGER := 0.20

var p: BattlePresenter
var panel: PartyPanel
var board: ContributionBoard
var _running := 0


func setup(presenter: BattlePresenter) -> void:
	p = presenter
	panel = PartyPanel.new()
	panel.atlas = p.stage.cabinet.symbol_atlas
	panel.symbol_set = p.stage.cabinet.symbol_set
	panel.visible = false
	p.hud.add_child(panel)
	board = ContributionBoard.new()
	p._layer.add_child(board)
	p.game.party_turn_ready.connect(func() -> void:
		if panel.party != p.game.party:
			line_up()
		panel.begin_turn())


func on() -> bool:
	return p.game.party != null


## 戦闘の始まり: 仲間を並べる。1 人のときは片付ける。
func line_up() -> void:
	var list: Array[AllyData] = []
	if on():
		for a in p.game.party.allies:
			list.append(a.data)
	p.stage.field.set_mates(list)
	panel.bind(p.game.party)
	board.close()
	reset()


## 全員を立ち位置へ戻す。倒れている人は横たわる。
func reset() -> void:
	_running = 0
	p.stage.field.show_all_mates = false
	panel.sync()
	for i in p.stage.field.mates.size():
		p.stage.field.reset_mate(i)
		if panel.hp[i] <= 0:
			lie(p.stage.field.mates[i], 0.0)


func _process(_delta: float) -> void:
	if not on():
		return
	var game := p.game
	panel.running = not p.active and game.phase != SlotGame.Phase.TURN_START
	panel.waiting = game.phase == SlotGame.Phase.PARTY_WAIT and not p.active
	var field := p.stage.field
	if p.director.in_field():
		field.clear_view(p.stage.camera, field.enemy_center())
	else:
		field.clear_view(p.stage.lcd.camera(), field.enemy_center())


func _mate(member: int) -> PlayerCharacter3D:
	return p.stage.field.mates[member - 1]


## 横たわる（倒れた）。
func lie(who: PlayerCharacter3D, seconds: float) -> void:
	var tw := who.create_tween()
	tw.tween_property(who, "rotation:x", -PI * 0.47, maxf(seconds, 0.01)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(who, "position:y", 0.22, maxf(seconds, 0.01))


# ---------------------------------------------------------------- 支援

## 仲間の支援を、全員同時に見せる。
func support(events: Array) -> void:
	for i in panel.hp.size():
		var mine := events.filter(func(e: Dictionary) -> bool: return e.get("step", &"") == &"support" and int(e.get("member", 0)) == i + 1)
		var s := TurnActionBuffer.summarize(mine)
		if s.block + s.heal + s.gem <= 0:
			continue
		_mate(i + 1).play_battle(&"cast")
		var words := PackedStringArray()
		var color := Color(0.35, 1.0, 0.88)
		if s.gem > 0:
			words.append("攻撃力アップ")
		if s.heal > 0:
			words.append("回復 +%d" % s.heal)
			color = Color(0.48, 1.0, 0.58)
			panel.hp[i] = mini(panel.hp[i] + int(s.heal), p.game.party.allies[i].game.battle.player_max_hp)
		if s.block > 0:
			words.append("盾 +%d" % s.block)
			color = Color(0.45, 0.76, 1.0)
			panel.block[i] += int(s.block)
		_glow(i + 1, color)
		p._number(p.stage.field.member_center(i + 1) + Vector3(0, 0.6, 0), "　".join(words), -0.35, color.lightened(0.4), 0.5)


## 支援を渡した人から、受け取った人へ光が飛ぶ。
func lend(events: Array) -> void:
	var seen := {}
	for e: Dictionary in events:
		if e.get("step", &"") != &"support" or not e.has("from") or seen.has([e.from, e.member]):
			continue
		seen[[e.from, e.member]] = true
		var color: Color = {&"block": Color(0.36, 0.66, 1.0), &"heal": Color(0.36, 1.0, 0.52), &"gem": Color(0.30, 1.0, 0.86)}.get(e.type, RESCUE_COLOR)
		var k := maxf(p.director.rate * p.stage.BATTLE_CONFIG.speed, 0.01)
		(_mate(int(e.from)) if int(e.from) > 0 else p.stage.field.ally).play_battle(&"cast")
		for s in 3:
			UltimateFx.shot(p.stage.field.fx_layer, p.stage.field.member_center(int(e.from)) + Vector3(0, 0.3 * (s - 1), 0), p.stage.field.member_center(int(e.member)), color, 0.24 / k, 1.0)


## 仲間を救った: 助けた人と助けられた人の間が光り、名前を出す。at_enemy: 敵の番か（渡した盾で踏みとどまった）。
func rescue(e: Dictionary, at_enemy: bool) -> void:
	var saved := int(e.member)
	var by := int(e.by)
	var field := p.stage.field
	field.show_all_mates = true
	p.director.shot(&"PARTY", 0.12)
	p._show_title("%s が %s を救った" % [name_of(by), name_of(saved)], 1.1, RESCUE_COLOR.lerp(Color.WHITE, 0.35))
	_glow(saved, RESCUE_COLOR)
	var at := field.member_center(saved)
	BattleVfx.column(field.fx_layer, at - Vector3(0, p.stage.BATTLE_CONFIG.ally_height * 0.6, 0), 1.0, 5.0, RESCUE_COLOR, 0.9)
	BattleVfx.star(field.fx_layer, at, 3.6, RESCUE_COLOR, 0.36)
	p._number(at + Vector3(0, 1.0, 0), "踏みとどまった" if at_enemy else "救援", 0.6, RESCUE_COLOR.lightened(0.4), 0.9)
	AudioManager.play(&"battle_guard_up" if at_enemy else &"rest_heal", -2.0)
	AudioManager.play(&"synergy_on", -4.0)
	p.reactions.say(&"rescued", saved, 0.2)


func name_of(member: int) -> String:
	if member <= 0:
		return "あなた"
	return p.game.party.allies[member - 1].data.display_name


## 必殺技のあとの守り。武器「祈りの杖」は味方全員に光が降り、「星の障壁」は使った人だけを包む。
func prayer(events: Array, token: int) -> bool:
	var list := events.filter(func(e: Dictionary) -> bool: return e.get("source", &"") in [&"prayer", &"ward"])
	if list.is_empty():
		return true
	p.stage.field.show_all_mates = on()
	p.director.shot(&"PARTY" if on() else &"ALLY", 0.2)
	if not await p._wait(0.24, token):   # 数字の場所は出した瞬間の構図で決まるので、カメラが着くのを待つ
		return false
	var pray := list.any(func(e: Dictionary) -> bool: return e.source == &"prayer")
	p._show_title("祈り" if pray else "星の障壁", 0.7, (RESCUE_COLOR if pray else WARD_COLOR).lerp(Color.WHITE, 0.4))
	AudioManager.play(&"rest_heal" if pray else &"battle_guard_up", -2.0)
	for e: Dictionary in list:
		var m := int(e.member)
		var heal: bool = e.type == &"heal"
		p._number(p.stage.field.member_center(m) + Vector3(0, 0.9 if heal else (0.0 if e.source == &"ward" and pray else 0.45), 0), ("回復 +%d" if heal else "盾 +%d") % e.amount, 0.1, RESCUE_COLOR.lightened(0.4) if heal else WARD_COLOR, 0.7)
		_glow(m, RESCUE_COLOR if e.source == &"prayer" else WARD_COLOR)
		if m == 0 and heal:
			p._player_hp += int(e.amount)
		elif m == 0:
			p._block += int(e.amount)
			if e.source == &"ward":
				p.stage.field.ally.play_battle(&"cast")
				p._barrier(&"guard")
		elif heal:
			panel.hp[m - 1] += int(e.amount)
		else:
			panel.block[m - 1] += int(e.amount)
	p.hud.show_player(p._player_hp, p._block)
	if not await p._wait(0.6, token):
		return false
	p.stage.field.show_all_mates = false
	return true


## 勝ったとき、この戦いの貢献を見せる。
func show_board() -> void:
	if not on() or p.game.party.contribution.by_member.is_empty():
		return
	var names: Array[String] = ["あなた"]
	for a in p.game.party.allies:
		names.append(a.data.display_name)
	board.open(p.game.party.contribution, names)


func _glow(member: int, color: Color) -> void:
	var layer := p.stage.field.fx_layer
	var at := p.stage.field.member_center(member)
	var foot := at - Vector3(0, p.stage.BATTLE_CONFIG.ally_height * 0.6, 0)
	BattleRing3D.circle(layer, foot, 1.3, color, 0.9)
	BattleVfx.motes(layer, foot, 1.0, 20, color, 1.0, 2.0)
	BattleVfx.ring(layer, at, 2.2, color, 0.36)


# ---------------------------------------------------------------- 同時攻撃

## 仲間全員の攻撃を、少しずつずらして同時に見せ、そのあとの出来事（ブレイク・撃破など）をまとめて見せる。
func attacks(plan: Dictionary, token: int) -> bool:
	var jobs: Array[Dictionary] = []
	var loud: Array[Dictionary] = []
	for i in panel.hp.size():
		var job := {"member": i + 1, "hits": {}, "roles": {}, "pending": [] as Array[Dictionary], "self": 0, "n": 0, "ult": false, "fx": &"", "finisher": ""}
		for e: Dictionary in plan.events:
			if int(e.get("member", 0)) != i + 1 or e.get("step", &"attack") != &"attack" or e.has("link"):
				continue
			match e.type:
				&"damage_enemy":
					var u := int(e.get("unit", 0))
					job.hits[u] = int(job.hits.get(u, 0)) + int(e.amount)
					var role: StringName = e.symbol if e.symbol != &"" else &"basic"
					job.roles[role] = int(job.roles.get(role, 0)) + int(e.amount)
					job.n += 1
					job.ult = job.ult or e.get("source", &"") == &"ultimate"
					if e.has("finisher") and (job.fx == &"" or String(e.fx).begins_with("awaken_")):   # 締めの一撃は、着弾の形と見出しを足す
						job.fx = e.fx
						job.finisher = e.finisher
					if int(e.get("shield", 0)) > 0:
						job.pending.append({"type": &"shield", "unit": u, "amount": e.shield})
				&"damage_player": job.self += int(e.amount)
				&"break_gain", &"trait_gauge": job.pending.append(e)
				_:
					if BattlePresenter.EXTRAS.has(e.type) and e.type != &"overkill":
						loud.append(e)
		if not job.hits.is_empty():
			jobs.append(job)
	if jobs.is_empty():
		return await p._play_loud(loud, token) and await fell(plan.events, false, token)
	var field := p.stage.field
	field.show_all_mates = true
	p.director.shot(&"PARTY", 0.22)
	p._show_title("仲間の一斉攻撃", 0.7)
	if not await p._wait(0.16, token):
		return false
	_running = jobs.size()
	for k in jobs.size():
		_strike(jobs[k], k, token)
	while _running > 0:
		await get_tree().process_frame
		if token != p._token:
			return false
	if not await p._wait(0.18, token):
		return false
	for j in jobs:
		field.reset_mate(int(j.member) - 1)
	if not await fell(plan.events, false, token):
		return false
	if not await p._play_loud(loud, token):
		return false
	field.show_all_mates = false
	return true


## 仲間 1 人の攻撃。唱える技はその場から、ほかは駆け寄って斬る。
func _strike(job: Dictionary, k: int, token: int) -> void:
	if await _strike_run(job, k, token):
		_running -= 1


func _strike_run(job: Dictionary, k: int, token: int) -> bool:
	var field := p.stage.field
	var who := _mate(job.member)
	var role: StringName = &"basic"
	for r: StringName in job.roles:   # いちばん効いた役の技で見せる
		if role == &"basic" or int(job.roles[r]) > int(job.roles[role]):
			role = r
	var total := 0
	var unit := -1
	for u: int in job.hits:
		total += int(job.hits[u])
		if unit < 0 or int(job.hits[u]) > int(job.hits[unit]):
			unit = u
	var color: Color = BattlePresenter.FX_COLOR.get(role, Color.WHITE)
	var big := SpinAction.category(role) == &"bonus"
	var kit := CharacterKit.load_id(who.data.id) if job.ult else null
	if kit != null and kit.ultimate != null:
		return await _ultimate(job, who, kit.ultimate, unit, total, k, token)
	var layer := field.fx_layer
	if not await p._wait(STAGGER * k, token):
		return false
	p._number(field.member_center(job.member) + Vector3(0, 0.9, 0), str(SpinAction.NAMES.get(role, "攻撃")), -0.3 if not big else 0.2, color.lerp(Color.WHITE, 0.5), 0.5)
	var home := field.ally_markers[job.member].position
	var goal := field.enemy_markers[unit].position
	var at := field.enemy_center(unit)
	if big:
		BattleVfx.column(layer, field.to_global(home), 0.9, 5.0, color, 0.8)
		AudioManager.play(&"battle_charge", -4.0)
	if BattlePresenter.PRESENTATIONS.pick(role).style == AttackPresentation.Style.CAST:
		who.play_battle(&"cast")
		AudioManager.play(&"battle_charge", -10.0)
		if not await p._wait(BattleMoves.hit_time(&"cast"), token):
			return false
		var foot := Vector3(at.x, field.global_position.y, at.z)
		var side := (k - 1) * 0.9
		BattleVfx.bolt(layer, foot + Vector3(side - 0.8, 12.0, 0.5), foot + Vector3(side, 0, 0.6), 0.42, color, 0.40, 4)
		BattleVfx.arcs(layer, at, 1.5, 6, color, 0.6)
		AudioManager.play(&"battle_thunder", -8.0)
		_land(job, unit, at + Vector3(side * 0.6, 0, 0.8), color, total, big, k)
		return await p._wait(0.35, token)
	if who.is_gunner():
		return await _volley(job, who, unit, at + Vector3((k - 1) * 0.7, 0, 0.8), color, total, big, k, 1, token)
	# 敵の手前で、横に広がって斬る（重ならないように）
	var dir := (goal - home).normalized()
	var near := home.lerp(goal, 0.70) + Vector3(-dir.z, 0, dir.x) * ((k - 1) * 0.8)
	near.y = 0.0
	who.play_move(12.0)
	AudioManager.play(&"battle_dash", -10.0)
	if not await p._slide(who, home, near, 0.24, token):
		return false
	var move: StringName = &"smash" if BattlePresenter.PRESENTATIONS.pick(role).style == AttackPresentation.Style.HEAVY else &"slash_c" if big or total >= 40 else [&"slash_a", &"slash_b"][k % 2]
	who.play_battle(move)
	if not await p._wait(BattleMoves.hit_time(move), token):
		return false
	var facing := (at - field.to_global(near)) * Vector3(1, 0, 1)
	BattleVfx.slash(layer, at - facing.normalized() * 1.8 + Vector3(0, 0.1, 0), facing.normalized(), 2.2 + (0.8 if big else 0.0), BattleHitFx.ROLL.get(move, 60.0), color, 0.38)
	AudioManager.play(&"battle_slash_heavy" if big else &"battle_slash", -6.0)
	_land(job, unit, at + Vector3((k - 1) * 0.7, 0, 0.8), color, total, big, k)
	return await p._wait(0.35, token)


## 銃の仲間: その場から 3 発ずつ、rounds 回撃つ。
func _volley(job: Dictionary, who: PlayerCharacter3D, unit: int, at: Vector3, color: Color, total: int, big: bool, k: int, rounds: int, token: int) -> bool:
	var layer := p.stage.field.fx_layer
	var speed := maxf(p.director.rate * p.stage.BATTLE_CONFIG.speed, 0.01)
	who.play_battle(&"gun_aim")
	if not await p._wait(0.18, token):
		return false
	for i in 3 * rounds:
		var gun := who.socket(&"hand_r").get_child(0) as Node3D
		var tip: Vector3 = gun.global_transform * (gun.get_meta(&"tip") as Vector3)
		var to := at + Vector3(0.3 * sin(i * 2.1), 0.3 * cos(i * 1.7), 0)
		var way := (to - tip).normalized()
		who.kick(0.7)
		GunFx.muzzle(layer, tip, way, way.cross(Vector3.UP), 0.6)
		GunFx.tracer(layer, tip, to, color, 0.05 / speed, 0.8)
		AudioManager.play(&"gun_shot", -9.0, 0.96 + 0.03 * (i % 3))
		if not await p._wait(0.045, token):
			return false
		GunFx.hit(layer, to, -way, color, 0.4)
	_land(job, unit, at, color, total, big, k)
	return await p._wait(0.35, token)


## 仲間の必殺技（同時攻撃の中で見せる短い版）。
func _ultimate(job: Dictionary, who: PlayerCharacter3D, u: UltimateData, unit: int, total: int, k: int, token: int) -> bool:
	var field := p.stage.field
	var layer := field.fx_layer
	var color := who.data.color
	if not await p._wait(STAGGER * k, token):
		return false
	p._number(field.member_center(job.member) + Vector3(0, 1.0, 0), u.display_name, 0.6, color.lerp(Color.WHITE, 0.5), 0.8)
	var home := field.ally_markers[job.member].position
	var at := field.enemy_center(unit)
	var foot := Vector3(at.x, field.global_position.y, at.z)
	var speed := maxf(p.director.rate * p.stage.BATTLE_CONFIG.speed, 0.01)
	if u.style == &"meteor":
		who.play_battle(&"spell_b")
		UltimateFx.sigil(layer, field.to_global(home) + Vector3(0, 0.07, 0), 1.7, color, 1.0, Vector3.UP, 0.3)
		AudioManager.play(&"meteor_fall", -8.0, 1.6)
		UltimateFx.meteor(layer, at + Vector3(2.4 - k, 13.0, -3.0), at, 2.6, 0.46 / speed)
		if not await p._wait(0.46, token):
			return false
		UltimateFx.impact(layer, foot, field.enemy_size(unit), true)
		AudioManager.play(&"meteor_impact", -6.0)
		_land(job, unit, at + Vector3(0, 0, 0.8), UltimateFx.FIRE, total, true, k)
		return await p._wait(0.45, token)
	if u.style == &"gun":
		return await _volley(job, who, unit, at + Vector3(0, 0, 0.8), color, total, true, k, 5, token)
	var goal := field.enemy_markers[unit].position
	var near := home.lerp(goal, 0.72)
	near.y = 0.0
	AudioManager.play(&"ult_leap", -6.0)
	who.play_battle(&"rise", 0.0)
	if not await p._slide(who, home, near + Vector3(0, 3.2, 0), 0.24, token):
		return false
	var facing := ((at - field.to_global(near)) * Vector3(1, 0, 1)).normalized()
	for i in 3:
		who.play_battle(&"air_a" if i % 2 == 0 else &"air_b", 0.0)
		UltimateFx.air_cut(layer, at, facing, p.stage.camera.global_basis.x, color, i)
		AudioManager.play(&"ult_slash", -9.0, 1.0 + 0.06 * i)
		if not await p._wait(0.09, token):
			return false
	who.play_battle(&"land", 0.0)
	if not await p._slide(who, near + Vector3(0, 3.2, 0), near, 0.08, token):
		return false
	UltimateFx.sky_split(layer, foot, at, facing, color)
	AudioManager.play(&"ult_dive", -6.0)
	_land(job, unit, at + Vector3(0, 0, 0.8), color, total, true, k)
	return await p._wait(0.45, token)


## 着弾。数字は仲間ごとに 1 つ（敵が違えば敵ごと）。
func _land(job: Dictionary, unit: int, at: Vector3, color: Color, total: int, big: bool, k: int) -> void:
	var field := p.stage.field
	var power := clampf(total / 60.0, 0.25, 1.0)
	if job.fx != &"":
		var look: Dictionary = FinisherStage.LOOKS.get(job.fx, FinisherStage.DEFAULT)
		p.finishers._impact(look.shape, unit, look.color, 0.6)
		p._number(field.member_center(job.member) + Vector3(0, 0.9, 0), job.finisher, 0.2, (look.color as Color).lerp(Color.WHITE, 0.5), 0.7)
		AudioManager.play(look.hit, -8.0)
	BattleVfx.star(field.fx_layer, at, 2.6 + 2.0 * power + (1.5 if big else 0.0), color, 0.28)
	BattleVfx.sparks(field.fx_layer, at, Vector3(0, 0.5, 1), 24 + int(30 * power), 10.0, color, 60.0, 0.45)
	if big:
		BattleVfx.column(field.fx_layer, Vector3(at.x, field.global_position.y, at.z), 1.6, 8.0, color, 0.8)
		p.stage.flash.flash(color.lerp(Color.WHITE, 0.3), FxSettings.flash_amount(0.12), 0.3)
	for u: int in job.hits:
		var amount := int(job.hits[u])
		var enemy := field.enemies[u]
		p._hp[u] = maxi(p._hp[u] - amount, 0)
		p.hud.show_enemy_hp(p._hp[u], u)
		enemy.play_hit(power if u == unit else 0.35, 1.0 if k % 2 == 0 else -1.0)
		enemy.flash(color, 0.7, 0.18)
		if amount > 0:
			p._number(field.enemy_center(u) + Vector3((k - 1) * 1.3, 0.9 - 0.45 * (k % 2), 0), str(amount), 0.4 + power + (0.6 if big else 0.0), color.lerp(Color.WHITE, 0.45), 0.5)
	p._pending.append_array(job.pending)
	p._flush_pending()
	if int(job.self) > 0:
		_hurt(job.member, int(job.self))
	p.stage.camera.shake(0.25 + 0.4 * power, 0.22)
	AudioManager.play(&"impact", -10.0 + 5.0 * power)


# ---------------------------------------------------------------- 連携

func links(plan: Dictionary, token: int) -> bool:
	for l: Dictionary in plan.links:
		if not await _link(l, plan.events.filter(func(e: Dictionary) -> bool: return e.get("link", &"") == l.id), token):
			return false
	return true


## 連携 1 つ: 参加した人から光が集まり、1 本になって敵へ走る。守りの連携は全員を包む。
func _link(l: Dictionary, events: Array, token: int) -> bool:
	var field := p.stage.field
	var layer := field.fx_layer
	var color: Color = LINK_COLOR.get(l.id, Color(0.36, 0.92, 1.0))
	var strike := {}
	var loud: Array[Dictionary] = []
	for e: Dictionary in events:
		match e.type:
			&"damage_enemy": strike[int(e.unit)] = int(strike.get(int(e.unit), 0)) + int(e.amount)
			&"break_gain", &"trait_gauge": p._pending.append(e)
			&"block": pass
			_:
				if BattlePresenter.EXTRAS.has(e.type) and e.type != &"overkill":
					loud.append(e)
	field.show_all_mates = true
	p.director.shot(&"PARTY", 0.18)
	p._show_title(str(l.label) + ("・" + str(SpinAction.NAMES.get(l.role, "")) if l.id == &"resonance" else ""), 1.0, color.lerp(Color.WHITE, 0.45))
	AudioManager.play(&"battle_summon", -2.0)
	for m: int in l.members:
		var at := field.member_center(m)
		BattleRing3D.circle(layer, at - Vector3(0, p.stage.BATTLE_CONFIG.ally_height * 0.6, 0), 1.5, color, 1.0)
		BattleVfx.column(layer, at - Vector3(0, 1.0, 0), 0.6, 4.5, color, 0.8, 0.8)
		if m > 0:
			if panel.hp[m - 1] > 0:
				_mate(m).play_battle(&"cast")
		elif p._player_hp > 0:
			field.ally.play_battle(&"cast")
	if not await p._wait(0.46, token):
		return false
	var guard := events.filter(func(e: Dictionary) -> bool: return e.type == &"block")
	for e: Dictionary in guard:
		var m := int(e.member)
		BattleVfx.ring(layer, field.member_center(m), 3.0, color, 0.5)
		p._number(field.member_center(m) + Vector3(0, 0.5, 0), "盾 +%d" % e.amount, -0.3, color.lightened(0.45), 0.5)
		if m == 0:
			p._block += int(e.amount)
			p.hud.show_player(p._player_hp, p._block)
		else:
			panel.block[m - 1] += int(e.amount)
	for e: Dictionary in events:
		if e.type != &"heal":
			continue
		var m := int(e.member)
		p._number(field.member_center(m) + Vector3(0, 0.95, 0), "回復 +%d" % e.amount, -0.3, RESCUE_COLOR.lightened(0.4), 0.5)
		if m == 0:
			p._player_hp += int(e.amount)
			p.hud.show_player(p._player_hp, p._block)
		else:
			panel.hp[m - 1] += int(e.amount)
	if not guard.is_empty():
		AudioManager.play(&"battle_guard_up", -2.0)
	if not strike.is_empty():
		var focus: int = strike.keys()[0]
		var goal := field.enemy_center(focus)
		for m: int in l.members:
			BattleVfx.bolt(layer, field.member_center(m) + Vector3(0, 0.6, 0), goal, 0.34, color, 0.42, 3)
		if not await p._wait(0.10, token):
			return false
		var amount := 0
		for u: int in strike:
			amount += int(strike[u])
			p._hp[u] = maxi(p._hp[u] - int(strike[u]), 0)
			p.hud.show_enemy_hp(p._hp[u], u)
			field.enemies[u].play_hit(1.0)
			field.enemies[u].flash(color, 1.0, 0.3)
			p._number(field.enemy_center(u) + Vector3(0, 0.9, 0), str(strike[u]), 1.9, color.lerp(Color.WHITE, 0.4), 0.6)
		BattleVfx.star(layer, goal, 7.0, color, 0.4)
		BattleVfx.column(layer, Vector3(goal.x, field.global_position.y, goal.z), 2.2, 10.0, color, 0.9)
		BattleRing3D.shockwave(layer, Vector3(goal.x, field.global_position.y, goal.z), 6.0, color, 0.6)
		BattleVfx.sparks(layer, goal, Vector3.UP, 90, 12.0, color, 85.0, 0.7)
		p.stage.camera.shake(1.0, 0.4)
		p.stage.flash.flash(color.lerp(Color.WHITE, 0.3), FxSettings.flash_amount(0.14), 0.3)
		AudioManager.play(&"battle_finale", -5.0)
		p._freeze(0.10)
	p._flush_pending()
	if not await p._wait(0.55, token):
		return false
	field.show_all_mates = false
	return await p._play_loud(loud, token)


# ---------------------------------------------------------------- 被弾・倒れ・復帰

## 仲間が受けた一撃。
func take_hit(e: Dictionary, heavy: bool) -> void:
	var m := int(e.member)
	var i := m - 1
	var field := p.stage.field
	var at := field.member_center(m)
	var amount := int(e.amount)
	var blocked := int(e.get("blocked", 0))
	panel.block[i] = maxi(panel.block[i] - blocked, 0)
	if blocked > 0:
		BattleVfx.ring(field.fx_layer, at, 2.8, Color(0.50, 0.82, 1.0), 0.36)
		p._number(at + Vector3(0.6, 0.0, 0), "%d 防いだ" % blocked if amount > 0 else "ガード成功", -0.3, Color(0.66, 0.86, 1.0))
		AudioManager.play(&"battle_block", -7.0)
	if amount > 0:
		var red := Color(1.0, 0.40, 0.28)
		BattleVfx.star(field.fx_layer, at, 2.6 if heavy else 2.0, red, 0.26)
		BattleVfx.sparks(field.fx_layer, at, Vector3(0, 0.6, 1), 22, 8.0, red, 50.0, 0.45)
		_mate(m).play_battle(&"blown" if heavy else &"guard")
		_hurt(m, amount)
		AudioManager.play(&"battle_hurt", -7.0)
	else:
		_mate(m).play_battle(&"guard")
	p.reactions.on_hit(m, amount, blocked, panel.hp[i], p.game.party.allies[i].game.battle.player_max_hp, heavy)


func _hurt(m: int, amount: int) -> void:
	panel.hp[m - 1] = maxi(panel.hp[m - 1] - amount, 0)
	p._number(p.stage.field.member_center(m) + Vector3(0, 0.6, 0), "-%d" % amount, 0.1, Color(1.0, 0.46, 0.38))


## 回復や状態異常など、ターンの終わりの仲間の出来事。
func turn_end(e: Dictionary) -> void:
	var m := int(e.member)
	match e.type:
		&"heal":
			panel.hp[m - 1] = mini(panel.hp[m - 1] + int(e.amount), p.game.party.allies[m - 1].game.battle.player_max_hp)
			p._number(p.stage.field.member_center(m) + Vector3(0, 0.6, 0), "+%d" % e.amount, -0.1, Color(0.62, 1.0, 0.70))
		&"damage_player": _hurt(m, int(e.amount))


## 自分たちの番に、ドクロなどの反動で倒れた人（leader: 主人公だけ / 仲間だけ）。
func fell(events: Array, leader: bool, token: int) -> bool:
	for e: Dictionary in events:
		if e.type == &"member_down" and (int(e.member) == 0) == leader:
			down(int(e.member))
			if not await p._wait(0.5, token):
				return false
	return true


## 誰かが倒れた（0 は主人公）。
func down(m: int) -> void:
	var field := p.stage.field
	var who := field.ally if m == 0 else _mate(m)
	who.play_battle(&"blown")
	lie(who, 0.35)
	var name := "主人公" if m == 0 else p.game.party.allies[m - 1].data.display_name
	p._show_title("%sが倒れた" % name, 0.9, Color(1.0, 0.55, 0.48))
	BattleVfx.dust(field.fx_layer, field.member_center(m) - Vector3(0, 0.9, 0), 1.6, 18)
	AudioManager.play(&"battle_smash", -9.0)
	p.reactions.on_down(m)


## 勝った: 倒れていた人が起き上がる。
func revive(e: Dictionary) -> void:
	var m := int(e.member)
	var who := p.stage.field.ally if m == 0 else _mate(m)
	who.rotation.x = 0.0
	who.position.y = 0.0
	who.play_stance()
	_glow(m, Color(0.5, 1.0, 0.7))
	if m == 0:
		p._player_hp = int(e.amount)
		p.hud.show_player(p._player_hp, 0)
	else:
		panel.hp[m - 1] = int(e.amount)


func victory() -> void:
	for i in p.stage.field.mates.size():
		p.stage.field.reset_mate(i)
		p.stage.field.mates[i].play_victory()

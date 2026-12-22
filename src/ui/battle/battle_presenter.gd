class_name BattlePresenter
extends Node
## 全画面の 3D 戦闘の進行役（表示層）。SlotGame が確定させた結果（player_battle_resolved / enemy_turn_resolved）を順に見せ、
## 見せ終わったら finish_player_battle() / finish_enemy_turn() で知らせる。計算はしない。飛ばしても結果は変わらない。
##
## 流れ: 札が光る → エネルギーが液晶へ → 液晶へ飛び込む → 支援 → 攻撃（スピン順）→ 敵の行動 → 液晶を抜けて筐体へ（docs/BATTLE_PHASE.md）。

## 早送りの倍率。
const SKIP_RATE := 8.0
const ROLE_COLOR := {&"sword": Color(0.70, 1.0, 0.82), &"bolt": Color(1.0, 0.92, 0.40), &"skull": Color(0.84, 0.64, 1.0), &"wild": Color(1.0, 0.86, 0.52),
	&"bar": Color(1.0, 0.80, 0.40), &"seven": Color(1.0, 0.50, 0.34), &"rainbow_seven": Color(1.0, 0.70, 0.95), &"reflect": Color(0.60, 0.84, 1.0), &"basic": Color(0.92, 0.92, 0.88)}

var game: SlotGame
var stage: SlotStage3D
var director: BattleCameraDirector
var hud: BattleHud
var barrier: Barrier3D
var attack_fx: AttackFx3D
var energy: StockEnergyFx
## 系統（装備）を返す関数。攻撃の見た目に使う。
var element_source: Callable
## 戦闘を見せている最中か。
var active := false
var fast := false

var _token := 0
var _layer: CanvasLayer
var _title: Label
var _title_tween: Tween
var _skip_hint: Label
var _enemy_hp := 0
var _player_hp := 0
var _block := 0


func setup(p_game: SlotGame, p_stage: SlotStage3D, p_hud: BattleHud, p_barrier: Barrier3D, p_attack: AttackFx3D) -> void:
	game = p_game
	stage = p_stage
	hud = p_hud
	barrier = p_barrier
	attack_fx = p_attack
	director = BattleCameraDirector.new()
	add_child(director)
	director.setup(stage)
	director.view_changed.connect(_on_view_changed)
	energy = StockEnergyFx.new()
	stage.add_child(energy)
	_layer = CanvasLayer.new()
	_layer.layer = 9
	add_child(_layer)
	_title = GameTheme.label("", &"title", GameTheme.HILITE)
	_title.add_theme_font_size_override("font_size", 52)
	_title.add_theme_color_override("font_outline_color", Color(0.05, 0.09, 0.10))
	_title.add_theme_constant_override("outline_size", 14)
	_title.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_title.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_title.position.y = 176
	_title.visible = false
	_layer.add_child(_title)
	_skip_hint = GameTheme.label("Enter：早送り", &"note", GameTheme.TEXT)
	_skip_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_skip_hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_skip_hint.position += Vector2(-28, -24)
	_skip_hint.visible = false
	_layer.add_child(_skip_hint)
	attack_fx.target = Vector3.ZERO
	attack_fx.global_position = stage.field.enemy_center()
	game.player_battle_resolved.connect(_play_player)
	game.enemy_turn_resolved.connect(_play_enemy)
	game.stock_changed.connect(_on_stock_changed)
	sync()


## 液晶・石板・HP の表示を、いまの戦闘の状態へ合わせる。
func sync(hold_player: bool = false) -> void:
	_enemy_hp = game.battle.enemy_hp
	if not hold_player:
		_player_hp = game.battle.player_hp
		_block = game.battle.player_block
	stage.lcd.overlay.sync(game.battle, hold_player)
	stage.forecast_panel.sync(game.stock_preview(), game.battle)


## 筐体の画面へ戻し、途中の演出を捨てる（やり直し・次の戦闘）。
func reset() -> void:
	_token += 1
	active = false
	_set_fast(false)
	energy.clear()
	barrier.clear()
	stage.boss.reset_pose()
	stage.field.reset_ally()
	_title.visible = false
	director.jump_to_slot()
	stage.stock_panel.clear(game.spins_left)
	sync()


## 早送り（Enter・右クリック）。レバーとは別の操作。
func skip() -> void:
	if active:
		_set_fast(true)


## 1 スピンの札を増やす。リールの中段から札へ光を飛ばす。
func on_spin_stocked(result: Dictionary) -> void:
	var action: SpinAction = result.action
	stage.stock_panel.push(action, result.player_events)
	sync()
	if action.is_miss():
		return
	var i := stage.stock_panel.entries.size() - 1
	var to := stage.wing_left.uv_position(stage.stock_panel.slot_uv(i))
	var color: Color = ROLE_COLOR.get(action.wins[0].symbol, Color(0.6, 1.0, 0.9))
	for r in 3:
		var row: int = stage.cabinet.config.paylines[action.wins[0].line].rows[r]
		energy.launch(stage.cabinet.cell_position(r, row) + Vector3(0, 0, 0.1), to, color, r * 0.03, 0.22)


func _on_stock_changed() -> void:
	if game.phase == SlotGame.Phase.TURN_START:
		stage.stock_panel.clear(game.spins_left)
		sync()


func _on_view_changed(v: BattleCameraDirector.View) -> void:
	hud.set_battle_view(v == BattleCameraDirector.View.FIELD, v != BattleCameraDirector.View.SLOT)
	_skip_hint.visible = v == BattleCameraDirector.View.FIELD


# ---------------------------------------------------------------- 自分の攻撃

func _play_player(plan: Dictionary) -> void:
	_token += 1
	var token := _token
	active = true
	_set_fast(false)
	var stock_n := stage.stock_panel.entries.size()
	stage.cabinet.controls_dim = 1.0
	if stock_n > 0:
		await _gather(token)
	if token != _token:
		return
	AudioManager.play(&"fate_enter", -6.0)
	director.dive(func() -> void:
		if token == _token:
			game.begin_player_battle())
	while token == _token and not director.in_field():
		await get_tree().process_frame
	if not await _wait(0.12, token):
		return
	for c: Dictionary in plan.combos:
		_show_title(str(c.label) + ("・" + str(SpinAction.NAMES.get(c.role, "")) if c.role != &"" else ""), 0.7)
		AudioManager.play(&"glow", -3.0)
		if not await _wait(0.34, token):
			return
	if not await _play_support(plan.events, token):
		return
	if not await _play_attacks(plan, token):
		return
	if game.battle.outcome == Battle.Outcome.WIN:
		if not await _play_down(token):
			return
	elif game.battle.outcome == Battle.Outcome.LOSE:
		if not await _play_defeat(token):
			return
	hud.sync(game.battle)
	sync()
	game.finish_player_battle()
	if game.battle.outcome != Battle.Outcome.ONGOING:
		active = false


## 札が光り、3 つのエネルギーが液晶へ集まる。筐体の宝石と液晶の縁が応える。
func _gather(token: int) -> bool:
	var time := stage.BATTLE_CONFIG.gather_time
	stage.stock_panel.flash(time)
	stage.cabinet.flash_gems(1.4)
	AudioManager.play(&"glow", -4.0)
	var to := stage.lcd.screen_center() + Vector3(0, 0, 0.06)
	var fly := time * 0.55
	for i in stage.stock_panel.entries.size():
		var e: Dictionary = stage.stock_panel.entries[i]
		var color: Color = e.color if not (e.action as SpinAction).is_miss() else Color(0.35, 0.55, 0.55)
		energy.launch(stage.wing_left.uv_position(stage.stock_panel.slot_uv(i)), to, color, time * 0.18 + i * time * 0.11, fly, func() -> void:
			stage.lcd.pulse(0.7))
	return await _wait(time, token)


func _play_support(events: Array, token: int) -> bool:
	var s := TurnActionBuffer.summarize(events.filter(func(e: Dictionary) -> bool: return e.get("step", &"") == &"support"))
	if s.block + s.heal + s.gem <= 0:
		return true
	director.shot(&"ALLY", 0.22)
	stage.field.ally.play_action(&"rush")
	var at := stage.field.ally_center()
	if s.gem > 0:
		_number(at + Vector3(0, 0.9, 0), "攻撃力アップ", 0.5, Color(0.45, 1.0, 0.90))
		SparkBurst3D.spawn(stage.field.fx_layer, at, 1.6, 0.6, Color(0.45, 1.0, 0.90))
	if s.heal > 0:
		_player_hp = mini(_player_hp + s.heal, game.battle.player_max_hp)
		_number(at + Vector3(0, 0.45, 0), "回復 +%d" % s.heal, 0.5, Color(0.62, 1.0, 0.70))
		SparkBurst3D.spawn(stage.field.fx_layer, at, 1.4, 0.7, Color(0.60, 1.0, 0.66))
		AudioManager.play(&"rest_heal", -4.0)
	if s.block > 0:
		_block += s.block
		_number(at, "ブロック +%d" % s.block, 0.5, Color(0.64, 0.86, 1.0))
		_barrier(&"guard")
		AudioManager.play(&"glow", -2.0)
	hud.show_player(_player_hp, _block)
	if not await _wait(0.42, token):
		return false
	stage.field.ally.play_idle()
	return true


## 攻撃をスピン順に。踏み込んで斬る。大当たりの一撃は間を置いて大きく。
func _play_attacks(plan: Dictionary, token: int) -> bool:
	var groups := {}
	var order: Array[int] = []
	for e: Dictionary in plan.events:
		if e.get("step", &"") != &"attack":
			continue
		if e.type == &"damage_enemy" or e.type == &"damage_player":
			var k: int = e.spin
			if not groups.has(k):
				groups[k] = []
				order.append(k)
			(groups[k] as Array).append(e)
	if order.is_empty():
		return await _wait(0.2, token)
	var field := stage.field
	var ally := field.ally
	var home := field.ally_markers[0].position
	var foe := field.enemy_markers[0].position
	var near := home.lerp(foe, 0.62)
	near.y = 0.0
	director.shot(&"ALLY", 0.22)
	ally.play_move(9.0)
	if not await _slide(ally, home, near, 0.30, token):
		return false
	director.shot(&"IMPACT", 0.0)
	for n in order.size():
		var hits: Array = groups[order[n]]
		var total := 0
		var self_damage := 0
		var symbol: StringName = &"basic"
		for e: Dictionary in hits:
			if e.type == &"damage_enemy":
				total += int(e.amount)
				if symbol == &"basic":
					symbol = e.symbol
			else:
				self_damage += int(e.amount)
		var jackpot := SpinAction.category(symbol) == &"bonus" and symbol != &"basic"
		var power := clampf(total / 45.0, 0.15, 1.0)
		if symbol == &"basic" or symbol == &"":
			symbol = &"sword"
		_show_title(str(SpinAction.NAMES.get(symbol if not plan.basic else &"basic", "追撃")), 0.6)
		ally.play_attack()
		if not await _wait(0.30 if jackpot else 0.17, token):
			return false
		_strike(symbol, total, power, jackpot)
		if self_damage > 0:
			_player_hp = maxi(_player_hp - self_damage, 0)
			_number(field.to_global(near) + Vector3(0, 1.8, 0), "-%d" % self_damage, 0.4, Color(1.0, 0.5, 0.45))
			hud.show_player(_player_hp, _block)
		if not await _wait(0.85 if jackpot else (0.42 if n < order.size() - 1 else 0.40), token):
			return false
	if game.battle.outcome == Battle.Outcome.WIN:
		return true
	ally.play_move(9.0)
	if not await _slide(ally, near, home, 0.18, token):
		return false
	field.reset_ally()
	return true


func _strike(symbol: StringName, total: int, power: float, jackpot: bool) -> void:
	var at := stage.field.enemy_center()
	var to_cam := stage.camera.global_position - at
	attack_fx.global_position = at
	attack_fx.rotation.y = atan2(to_cam.x, to_cam.z)
	attack_fx.play(symbol, element_source.call() if element_source.is_valid() else &"none", power)
	var color: Color = ROLE_COLOR.get(symbol, Color.WHITE)
	SparkBurst3D.spawn(stage.field.fx_layer, at + to_cam.normalized() * 1.2, 1.6 + 2.4 * power, 0.7, color)
	stage.boss.play_hit(power)
	_enemy_hp = maxi(_enemy_hp - total, 0)
	hud.show_enemy_hp(_enemy_hp)
	_number(at + Vector3(0, 0.8, 0), str(total), 0.6 + power, color.lerp(Color.WHITE, 0.35))
	stage.camera.shake(0.35 + 0.65 * power, 0.28)
	stage.camera.slow_motion(0.05, 0.05 + 0.07 * power, 0.0)
	AudioManager.play(&"impact", -6.0 + 5.0 * power)
	AudioManager.play(&"hit", -2.0)
	if jackpot:
		stage.flash.flash(color.lerp(Color.WHITE, 0.5), FxSettings.flash_amount(0.45), 0.4)
		AudioManager.play(&"win_big", -3.0)


## 敵が崩れ落ちる。
func _play_down(token: int) -> bool:
	AudioManager.stop_bgm(0.4)
	AudioManager.play(&"boss_defeat")
	stage.boss.play_down()
	director.shot(&"IMPACT", 0.5)
	SparkBurst3D.spawn(stage.field.fx_layer, stage.field.enemy_center(), 5.0, 1.2, Color(0.5, 1.0, 0.9))
	if not await _wait(0.9, token):
		return false
	stage.field.reset_ally()
	director.shot(&"VICTORY", 0.0)
	stage.field.ally.play_victory()
	return await _wait(0.5, token)


func _play_defeat(token: int) -> bool:
	AudioManager.stop_bgm(1.2)
	director.shot(&"DEFEAT", 0.8)
	return await _wait(0.9, token)


## RUSH の回転で敵を倒した: 筐体の画面から飛び込んで、崩れるところを全画面で見せる（ダメージは反映済み）。
func play_finish(done: Callable) -> void:
	_token += 1
	var token := _token
	active = true
	_set_fast(false)
	director.dive()
	while token == _token and not director.in_field():
		await get_tree().process_frame
	if token != _token:
		return
	_strike(&"seven", 0, 1.0, true)
	if not await _wait(0.3, token) or not await _play_down(token):
		return
	active = false
	done.call()


# ---------------------------------------------------------------- 敵の行動

func _play_enemy(events: Array) -> void:
	_token += 1
	var token := _token
	active = true
	hud.show_player(_player_hp, _block)
	hud.show_enemy_hp(_enemy_hp)
	var attacks: Array[Dictionary] = []
	var poison := 0
	var reflect := 0
	var label := ""
	var note := ""
	for e: Dictionary in events:
		match e.type:
			&"enemy_action": label = str(e.get("label", ""))
			&"reflect": reflect += int(e.amount)
			&"enemy_block": note = "守りを固めた"
			&"enemy_buff": note = "攻撃力が上がった"
			&"poisoned": note = "毒を受けた"
			&"jammed": note = "次のターンの回転 −%d" % int(e.get("amount", 0))
			&"enemy_charge": note = "力をためている…"
			&"damage_player":
				if e.get("source", &"") == &"poison":
					poison += int(e.amount)
				else:
					attacks.append(e)
	stage.field.reset_ally()
	director.shot(&"ENEMY", 0.24)
	_show_title(label, 1.0, Color(1.0, 0.66, 0.54))
	if not await _wait(0.34, token):
		return
	game.begin_enemy_attack()
	if attacks.is_empty():
		stage.boss.play_guard()
		AudioManager.play(&"glow", -4.0)
		if note != "":
			_number(stage.field.enemy_center() + Vector3(0, 1.6, 0), note, 0.3, Color(1.0, 0.86, 0.60))
		game.begin_enemy_resolving()
		if not await _wait(0.62, token):
			return
	else:
		var total := 0
		for a in attacks:
			total += int(a.amount) + int(a.blocked)
		var heavy := total >= 14
		stage.boss.play_attack(&"heavy" if heavy else &"attack")
		# 腕を振り上げきったら味方側の構図へ切り替え、当たる瞬間を見せる（間は Boss3D.play_attack の動きに合わせる）
		if not await _wait(0.52 if heavy else 0.26, token):
			return
		director.shot(&"HIT", 0.0)
		if not await _wait(0.29 if heavy else 0.23, token):
			return
		game.begin_enemy_resolving()
		for i in attacks.size():
			_take_hit(attacks[i])
			if not await _wait(0.16 if i < attacks.size() - 1 else 0.42, token):
				return
	if reflect > 0:
		director.shot(&"IMPACT", 0.0)
		_show_title("反撃", 0.6)
		_strike(&"reflect", reflect, clampf(reflect / 30.0, 0.2, 1.0), false)
		if not await _wait(0.5, token):
			return
	if poison > 0:
		_player_hp = maxi(_player_hp - poison, 0)
		stage.flash.flash(Color(0.55, 0.35, 0.80), FxSettings.flash_amount(0.22), 0.4)
		_number(stage.field.ally_center() + Vector3(0, 0.5, 0), "毒 -%d" % poison, 0.4, Color(0.82, 0.62, 1.0))
		hud.show_player(_player_hp, _block)
		if not await _wait(0.35, token):
			return
	hud.sync(game.battle)
	sync()
	if game.battle.outcome == Battle.Outcome.WIN:
		if not await _play_down(token):
			return
	elif game.battle.outcome == Battle.Outcome.LOSE:
		if not await _play_defeat(token):
			return
	else:
		game.begin_return_to_slot()
		stage.stock_panel.end_flash()
		barrier.clear()
		director.leave()
		while token == _token and director.view != BattleCameraDirector.View.SLOT:
			await get_tree().process_frame
		if token != _token:
			return
		stage.field.reset_ally()
	active = false
	_set_fast(false)
	game.finish_enemy_turn()


## 味方の前に障壁を立てる。
func _barrier(kind: StringName) -> void:
	barrier.place(stage.field.ally_center(), stage.field.enemy_center())
	barrier.play(kind)


func _take_hit(e: Dictionary) -> void:
	var at := stage.field.ally_center()
	var amount := int(e.amount)
	var blocked := int(e.get("blocked", 0))
	_block = maxi(_block - blocked, 0)
	_player_hp = maxi(_player_hp - amount, 0)
	hud.show_player(_player_hp, _block)
	SparkBurst3D.spawn(stage.field.fx_layer, at + Vector3(0, 0, -0.4), 1.8, 0.5, Color(0.6, 0.85, 1.0) if amount == 0 else Color(1.0, 0.55, 0.40))
	stage.camera.shake(clampf(0.35 + amount / 28.0, 0.35, 1.0), 0.3)
	if amount > 0:
		stage.field.ally.play_hit()
		stage.flash.flash(Color(0.9, 0.25, 0.2), FxSettings.flash_amount(0.28), 0.3)
		AudioManager.play(&"impact")
		_number(at + Vector3(0, 0.5, 0), "-%d" % amount, 0.7, Color(1.0, 0.46, 0.38))
		if blocked > 0:
			_barrier(&"partial")
			_number(at + Vector3(0.9, 0.1, 0), "%d 防いだ" % blocked, 0.2, Color(0.66, 0.86, 1.0))
	elif blocked > 0:
		_barrier(&"perfect")
		AudioManager.play(&"glow")
		AudioManager.play(&"perfect")
		_number(at + Vector3(0, 0.5, 0), "ガード成功", 0.5, Color(0.70, 0.90, 1.0))


# ---------------------------------------------------------------- 登場

## 戦闘の始まり: 戦場で敵が降りてきてから、液晶を抜けて筐体の画面へ引く。
func play_intro(done: Callable) -> void:
	_token += 1
	var token := _token
	active = true
	_set_fast(false)
	director.jump_to_field(&"ENEMY")
	stage.boss.play_intro(1.1)
	_show_title(game.battle.enemy_name, 1.3)
	director.shot(&"WIDE", 1.5)
	if not await _wait(1.6, token):
		return
	director.leave()
	while token == _token and director.view != BattleCameraDirector.View.SLOT:
		await get_tree().process_frame
	if token != _token:
		return
	active = false
	_set_fast(false)
	done.call()


# ---------------------------------------------------------------- 道具

func _set_fast(on: bool) -> void:
	fast = on
	director.rate = SKIP_RATE if on else (1.6 if FxSettings.skip_long_fx else 1.0)


## 実時間で待つ。早送りの間は速く進む。途中で打ち切られたら false。
func _wait(seconds: float, token: int) -> bool:
	var left := seconds
	while left > 0.0:
		await get_tree().process_frame
		if token != _token:
			return false
		left -= _real_delta() * director.rate * stage.BATTLE_CONFIG.speed
	return token == _token


func _slide(node: Node3D, from: Vector3, to: Vector3, seconds: float, token: int) -> bool:
	var dir := to - from
	node.rotation.y = atan2(dir.x, dir.z)
	var t := 0.0
	while t < 1.0:
		await get_tree().process_frame
		if token != _token:
			return false
		t = minf(t + _real_delta() * director.rate * stage.BATTLE_CONFIG.speed / seconds, 1.0)
		node.position = from.lerp(to, t)
	return true


func _real_delta() -> float:
	return get_process_delta_time() / maxf(Engine.time_scale, 0.01)


func _show_title(text: String, hold: float, color: Color = GameTheme.HILITE) -> void:
	if text == "":
		return
	if _title_tween:
		_title_tween.kill()
	_title.text = text
	_title.add_theme_color_override("font_color", color)
	_title.visible = true
	_title.modulate.a = 0.0
	_title_tween = create_tween().set_ignore_time_scale(true)
	_title_tween.tween_property(_title, "modulate:a", 1.0, 0.06)
	_title_tween.tween_interval(hold)
	_title_tween.tween_property(_title, "modulate:a", 0.0, 0.2)
	_title_tween.tween_callback(func() -> void: _title.visible = false)


## 戦場の位置に数字や短い文字を出す。
func _number(world: Vector3, text: String, power: float, color: Color) -> void:
	if stage.camera.is_position_behind(world):
		return
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", GameTheme.sans(true))
	l.add_theme_font_size_override("font_size", int(60.0 + 50.0 * clampf(power, 0.0, 1.6)))
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.07, 0.05, 0.05))
	l.add_theme_constant_override("outline_size", 14)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(l)
	var s := l.get_minimum_size()
	l.pivot_offset = s * 0.5
	l.position = stage.camera.unproject_position(world) - s * 0.5
	l.scale = Vector2.ONE * 1.7
	var tw := l.create_tween().set_ignore_time_scale(true)
	tw.tween_property(l, "scale", Vector2.ONE, 0.13).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.32)
	tw.tween_property(l, "position:y", l.position.y - 70.0, 0.30)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.30)
	tw.tween_callback(l.queue_free)

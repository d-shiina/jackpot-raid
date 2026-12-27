class_name BattlePresenter
extends Node
## 全画面の 3D 戦闘の進行役（表示層）。SlotGame が確定させた結果（player_battle_resolved / enemy_turn_resolved）を順に見せ、
## 見せ終わったら finish_player_battle() / finish_enemy_turn() で知らせる。計算はしない。飛ばしても結果は変わらない。
##
## 流れ: 札が光る → 力が起動核へ集まり、核から主人公へ渡る（PowerTransfer）→ 液晶へ飛び込む → 武器に力が宿る → 支援 → 攻撃（スピン順）→ 敵の行動 → 液晶を抜けて筐体へ（docs/BATTLE_PHASE.md）。

## 早送りの倍率。
const SKIP_RATE := 8.0
const PRESENTATIONS: AttackPresentationTable = preload("res://data/attack_presentations.tres")
const ROLE_COLOR := {&"sword": Color(0.70, 1.0, 0.82), &"bolt": Color(1.0, 0.92, 0.40), &"skull": Color(0.84, 0.64, 1.0), &"wild": Color(1.0, 0.86, 0.52),
	&"bar": Color(1.0, 0.80, 0.40), &"seven": Color(1.0, 0.50, 0.34), &"rainbow_seven": Color(1.0, 0.70, 0.95), &"reflect": Color(0.60, 0.84, 1.0), &"basic": Color(0.92, 0.92, 0.88)}
## VFX の色。暗い遺跡で白く飛ばないよう、文字の色より濃くする。
const FX_COLOR := {&"sword": Color(0.12, 0.92, 0.74), &"bolt": Color(1.0, 0.78, 0.18), &"skull": Color(0.62, 0.26, 1.0), &"wild": Color(1.0, 0.66, 0.20),
	&"bar": Color(1.0, 0.62, 0.16), &"seven": Color(1.0, 0.30, 0.14), &"rainbow_seven": Color(1.0, 0.42, 0.80), &"reflect": Color(0.28, 0.62, 1.0), &"basic": Color(0.42, 0.78, 0.86)}

## 攻撃と一緒に見せる、敵の側の出来事。
const EXTRAS: Array[StringName] = [&"break_gain", &"trait_gauge", &"enemy_break", &"trait", &"enemy_down", &"enemy_phase", &"part_break", &"enemy_status", &"enemy_heal",
	&"enemy_buff", &"enemy_flee", &"overkill"]
## 攻撃の振りではなく、敵の能力の跳ね返りで入るダメージ。
const SIDE_SOURCES: Array[StringName] = [&"gaze", &"backflow", &"poison", &"burn", &"bleed", &"rampage"]
const BREAK_COLOR := Color(1.0, 0.66, 0.20)
## オーバーキルの格付けごとの色（docs/ENEMIES.md 11 章）。
const OVERKILL_COLOR: Array[Color] = [Color(1.0, 0.62, 0.24), Color(1.0, 0.36, 0.30), Color(1.0, 0.82, 0.26)]
const BARRIER_COLOR := Color(0.55, 0.78, 1.0)

var game: SlotGame
var stage: SlotStage3D
var director: BattleCameraDirector
var hud: BattleHud
var barrier: Barrier3D
var attack_fx: AttackFx3D
var energy: StockEnergyFx
## 技ごとの VFX。
var fx: BattleHitFx
## 系統（装備）を返す関数。攻撃の見た目に使う。
var element_source: Callable
## 戦闘を見せている最中か。
var active := false
var fast := false
## 確認用: 演出が着いた値を計算の値で上書きする直前に呼ぶ（引数は場面の名前）。
var before_sync: Callable

var _token := 0
var _special := false          # 必殺技・決着の速さで流しているか
var _hush := false             # 必殺技のために BGM を止めているか
var _seen_special := {}        # このゲームで見た必殺技（設定「初回だけ」用）
var _grand: Tween              # 大当たりの突入で祭壇を目覚めさせる動き
var _seals: Control            # 突入で浮かぶ 3 つの図柄
var _layer: CanvasLayer
var _title: Label
var _title_tween: Tween
var _cut_in: RareCutIn
var _frozen := 0               # 当たった瞬間に敵と味方の動きを止めている数
var _swing := 0                # このターンで何振り目か（動きを変える）
var _skip_hint: Label
var _hp: Array[int] = []       # 敵ごとの、見せている HP
var _downed: Array[bool] = []  # 崩れるところを見せ終えた敵
var _pending: Array[Dictionary] = []   # 次の着弾と一緒に見せる出来事（ほかの敵への波及・ブレイク値）
var _walls := {}               # 敵ごとの、見せているバリア
## 協力の仲間の見せ方（1 人のときは何もしない）。
var party: PartyStage
var ultimate: UltimateStage
var finishers: FinisherStage
## 筐体の力が主人公へ渡るところ。
var power: PowerTransfer
## キャラクターの吹き出し。
var reactions: ReactionBubbles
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
	fx = BattleHitFx.new()
	add_child(fx)
	fx.setup(stage.field, stage.camera)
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
	hud.plate_point = _plate_point
	party = PartyStage.new()
	ultimate = UltimateStage.new(self)
	finishers = FinisherStage.new(self)
	power = PowerTransfer.new()
	add_child(power)
	power.setup(self)
	reactions = ReactionBubbles.new()
	add_child(reactions)
	reactions.setup(self)
	add_child(party)
	party.setup(self)
	attack_fx.target = Vector3.ZERO
	attack_fx.global_position = stage.field.enemy_center()
	game.player_battle_resolved.connect(_play_player)
	game.enemy_turn_resolved.connect(_play_enemy)
	game.stock_changed.connect(_on_stock_changed)
	BattleWarmup.start(self)
	sync()


## 液晶・石板・HP の表示を、いまの戦闘の状態へ合わせる。
func sync(hold_player: bool = false) -> void:
	var units := game.battle.units
	var fresh := _hp.size() != units.size()
	_hp.clear()
	_downed.resize(units.size())
	for u in units:
		_hp.append(u.hp)
		_shell(u.index, u.barrier)
		if fresh:
			_downed[u.index] = false
		stage.field.enemies[u.index].slumped = u.broken > 0
		stage.field.enemies[u.index].set_charge(_charge_of(u))
		stage.field.enemies[u.index].set_state(_state_of(u))
		stage.field.enemies[u.index].set_regalia_state(_regalia_of(u))
		if not active:
			_match_form(u)
		if not active and u.hp <= 0 and not _downed[u.index] and units.size() > 1:
			_fall(u.index)   # RUSH の回転で倒れた敵は、筐体の画面のまま崩れる
	if not active:
		stage.field.focus = game.battle.target
	if party != null and not active:
		party.panel.sync()
	if not hold_player:
		_player_hp = game.battle.player_hp
		_block = game.battle.player_block
	hud.sync(game.battle, hold_player)
	var pv := game.stock_preview()
	stage.forecast_panel.sync(pv, game.battle)
	hud.show_plan({} if active else pv.units)


## 筐体の画面へ戻し、途中の演出を捨てる（やり直し・次の戦闘）。
func reset() -> void:
	_token += 1
	active = false
	_set_fast(false)
	_end_grand()
	stage.field.set_dim(0.0, 0.0)
	_frozen = 0
	fx.trail.on = false
	fx.screen.stop()
	_apply_rate()
	energy.clear()
	power.reset()
	reactions.clear()
	barrier.clear()
	_pending.clear()
	_line_up()
	party.line_up()
	stage.field.reset_ally()
	_title.visible = false
	director.jump_to_slot()
	stage.stock_panel.clear(game.spins_left)
	sync()


## 戦場に、この戦闘の敵を並べる。
func _line_up() -> void:
	var units := game.battle.units
	stage.field.set_enemy_count(units.size())
	_downed.clear()
	for u in units:
		var e := stage.field.enemies[u.index]
		e.reset_pose()
		e.set_model(EnemyRig3D.DISGUISE.get(u.data.model, u.data.model) if u.hp == u.max_hp and game.battle.turn <= 1 else u.data.model)
		e.set_regalia(u.data.id)
		e.set_look(u.data.tint, u.data.scale, u.data.glow)
		_downed.append(not u.alive())
		e.visible = u.alive()
		stage.field.auras[u.index].setup(u.data, stage.BATTLE_CONFIG.enemy_height * e.look_scale)
		_shell(u.index, u.barrier)


## 敵のモデルに見せる溜まり具合（0〜1）。固有ゲージのある敵はその値、蓄積する敵は次の大技までの近さ。
func _charge_of(u: EnemyUnit) -> float:
	if u.data.trait_id == &"stockpile":
		return u.intent_index % u.data.actions.size() / maxf(u.data.actions.size() - 1.0, 1.0)
	if u.data.trait_id == &"overcharge":   # ゲージは「中断まで」なので、溜めたターンの数で見せる
		return clampf(u.intent_index / 3.0, 0.0, 1.0)
	var g := EnemyTraits.gauge(game.battle, u)
	return 0.0 if g.is_empty() else float(g.value) / maxf(float(g.max), 1.0)


## 敵の固有の状態を、姿に写す形にする（EnemyRig3D.set_state）。
func _state_of(u: EnemyUnit) -> Dictionary:
	var state := {"hold": u.broken == 0 and (u.note(&"shell") > 0 or u.note(&"counter") > 0)}
	match u.data.trait_id:
		&"warden": state["lost"] = u.phase > 0
		&"countdown": state["tick"] = u.param(&"count", 3) - u.note(&"left")
	return state


## 幕の主の飾りに写す状態（BossRegalia3D.set_state）。
func _regalia_of(u: EnemyUnit) -> Dictionary:
	match u.data.trait_id:
		&"locks": return {"open": u.note(&"open") > 0, "keys": EnemyTraits.keys_open(u) * 3 / maxi(EnemyTraits.locks(game.battle, u), 1)}
		&"scales": return {"tilt": u.note(&"tilt"), "level": u.note(&"bare") > 0}
		&"masks": return {"mask": EnemyTraits.ROLES[u.note(&"mask") - 1] if u.note(&"mask") > 0 else &""}
	return {}


## HP や段階に合った姿か確かめて、違えば替える。替えたら true。
func _match_form(u: EnemyUnit) -> bool:
	if _downed[u.index]:
		return false
	match u.data.id:
		&"mol": return stage.field.enemies[u.index].change_form(&"mol_second" if u.phase > 0 else &"mol")
		&"ordia": return _last_stand(u) and stage.field.enemies[u.index].change_form(&"ordia_final")   # 回復しても元の姿には戻らない
	return false


## オルディアの最終形態（核が 2 つ同時に働く HP）。敵の番の計算はもう済んでいる（回復していることがある）ので、見せている HP で決める。
func _last_stand(u: EnemyUnit) -> bool:
	return _hp[u.index] * 100 <= u.max_hp * u.param(&"fast_hp_percent", 40)


## オルディアの HP が減って、真の姿を現す。
func _awaken(token: int) -> bool:
	for u in game.battle.units:
		if u.data.id != &"ordia" or not u.alive() or not _last_stand(u) or stage.field.enemies[u.index].form() != &"ordia":
			continue
		_focus(u.index)
		var at := stage.field.enemy_center(u.index)
		var gold := Color(1.0, 0.86, 0.50)
		_show_title("%s が真の姿を現す" % stage_name(u.index), 1.1, gold)
		_look_close(u.index)
		AudioManager.play(&"battle_charge", -3.0)
		BattleVfx.column(stage.field.fx_layer, at - Vector3(0, stage.field.enemy_size(u.index) * 0.48, 0), 2.6, 7.0, gold, 1.1)
		if not await _wait(0.45, token):
			return false
		_match_form(u)
		stage.field.enemies[u.index].flash(gold, 1.4, 0.6)
		BattleVfx.star(stage.field.fx_layer, at, 7.0, gold, 0.45)
		BattleVfx.ring(stage.field.fx_layer, at, 9.0, gold, 0.6)
		AudioManager.play(&"battle_smash", -3.0)
		stage.camera.shake(0.6, 0.5)
		if not await _wait(0.75, token):
			return false
	return true


## 構図と演出の中心にする敵を替える。
func _focus(i: int) -> void:
	if i < 0 or i >= stage.field.count:
		return
	stage.field.focus = i
	hud.focus_enemy(i)


## 敵 i の頭の上が画面のどこに見えるか。筐体の画面では背景の映像の中の位置。
func _plate_point(i: int) -> Vector2:
	if i >= stage.field.count or _downed[i]:
		return Vector2.INF
	var head := stage.field.enemy_center(i) + Vector3(0, stage.field.enemy_size(i) * 0.50, 0)
	if director.in_field():
		return Vector2.INF if stage.camera.is_position_behind(head) else stage.camera.unproject_position(head)
	return stage.lcd.project(head)


## 早送り（Enter・右クリック）。レバーとは別の操作。
func skip() -> void:
	if active:
		_set_fast(true)


## 1 スピンの札を増やす。リールの中段から札へ光を飛ばす。
func on_spin_stocked(result: Dictionary) -> void:
	var action: SpinAction = result.action
	stage.stock_panel.push(action, result.player_events)
	sync()
	if action.is_miss() and action.stars.is_empty():
		return
	var i := stage.stock_panel.entries.size() - 1
	var to := stage.panel_point(stage.stock_panel, stage.stock_panel.slot_uv(i))
	var color: Color = ROLE_COLOR.get(action.lead_role(), Color(0.6, 1.0, 0.9))
	for v: Dictionary in action.resonances:
		for row in [-1, 0, 1]:
			energy.launch(stage.cabinet.cell_position(v.reel, row) + Vector3(0, 0, 0.1), to, ROLE_COLOR.get(v.symbol, color), (row + 1) * 0.03, 0.22)
	if not action.snipe.is_empty():
		for r in 3:
			if action.grades[r] == 0:
				energy.launch(stage.cabinet.cell_position(r, 0) + Vector3(0, 0, 0.1), to, ROLE_COLOR.get(action.snipe.symbol, color), r * 0.03, 0.26)
	if not action.stars.is_empty():
		for r in 3:
			energy.launch(stage.cabinet.cell_position(r, 0) + Vector3(0, 0, 0.1), to, ROLE_COLOR.get(action.stars.roles[r], color), r * 0.05, 0.28)
	if action.wins.is_empty():
		return
	for r in 3:
		var row: int = stage.cabinet.config.paylines[action.wins[0].line].rows[r]
		energy.launch(stage.cabinet.cell_position(r, row) + Vector3(0, 0, 0.1), to, color, r * 0.03, 0.22)


func _on_stock_changed() -> void:
	if game.phase == SlotGame.Phase.TURN_START:
		stage.stock_panel.clear(game.spins_left)
		sync()


func _on_view_changed(v: BattleCameraDirector.View) -> void:
	hud.set_battle_view(v == BattleCameraDirector.View.FIELD, v != BattleCameraDirector.View.SLOT)
	party.panel.field = v == BattleCameraDirector.View.FIELD
	party.panel.visible = party.on() and (v == BattleCameraDirector.View.FIELD or v == BattleCameraDirector.View.SLOT)
	_skip_hint.visible = v == BattleCameraDirector.View.FIELD


# ---------------------------------------------------------------- 自分の攻撃

func _play_player(plan: Dictionary) -> void:
	_token += 1
	var token := _token
	active = true
	_frozen = 0
	_set_fast(false)
	var stock_n := stage.stock_panel.entries.size()
	stage.cabinet.controls_dim = 1.0
	var jackpot := _jackpot_symbol(plan)
	var grand := stock_n > 0 and jackpot != &"" and _special_allowed(jackpot)
	if grand:
		await _gather_jackpot(jackpot, token)
	elif stock_n > 0:
		await power.pour(plan, token)
	if token != _token:
		return
	AudioManager.play(&"fate_enter", -2.0 if grand else -6.0)
	power.brighten()
	director.dive(func() -> void:
		if token == _token:
			game.begin_player_battle(), stage.BATTLE_CONFIG.jackpot_dive_stretch if grand else 1.0)
	while token == _token and not director.in_field():
		await get_tree().process_frame
	if token != _token:
		return
	if grand:
		_end_grand()
	var combos: Array = plan.combos
	if stock_n > 0:
		power.full = power.full and not grand
		if not await power.receive(token, _combo_text(combos[0]) if not combos.is_empty() else ""):
			return
		if power.full:
			reactions.say(&"power")
			combos = combos.slice(1)   # 1 つめの名前は、力が宿る瞬間に出した
	elif not await _wait(0.12, token):
		return
	for c: Dictionary in combos:
		_show_title(_combo_text(c), 0.7)
		AudioManager.play(&"glow", -3.0)
		if not await _wait(0.34, token):
			return
	if not await _play_support(plan.events, token):
		return
	if not await _play_attacks(plan, token):
		return
	if not party.on() and not await party.prayer(plan.events, token):
		return
	if party.on():
		if not await party.fell(plan.events, true, token) or not await party.attacks(plan, token) or not await party.prayer(plan.events, token) or not await party.links(plan, token):
			return
		var over_kills: Array[Dictionary] = []
		over_kills.assign(plan.events.filter(func(e: Dictionary) -> bool: return e.type == &"overkill"))
		if not await _play_loud(over_kills, token):
			return
		for e: Dictionary in plan.events:
			if e.type == &"revive":
				party.revive(e)
	if game.battle.outcome == Battle.Outcome.WIN:
		if not await _play_down(token):
			return
	elif game.battle.outcome == Battle.Outcome.LOSE:
		if not await _play_defeat(token):
			return
	if before_sync.is_valid():
		before_sync.call("自分たちの番")
	power.calm()
	hud.sync(game.battle)
	sync()
	var over := game.battle.outcome != Battle.Outcome.ONGOING   # このあとの呼び出しで敵の番まで計算が進むので、先に見ておく
	game.finish_player_battle()
	if over:
		active = false
		_set_fast(false)


func _combo_text(c: Dictionary) -> String:
	return str(c.label) + ("・" + str(SpinAction.NAMES.get(c.role, "")) if c.role != &"" else "")


## このターンの攻撃に大当たりの役があれば、その図柄（複数ならいちばん強いもの）。
func _jackpot_symbol(plan: Dictionary) -> StringName:
	var best := -1
	for e: Dictionary in plan.events:
		if e.type == &"damage_enemy" and _mine(e) and SpinAction.category(e.get("symbol", &"")) == &"bonus":
			best = maxi(best, SpinAction.ROLES.find(e.symbol))
	return SpinAction.ROLES[best] if best >= 0 else &""


## 大当たりのターンだけの突入: 静寂 → 祭壇全体が目を覚ます → 3 つの図柄が浮かんで重なる → そのまま液晶へ飛び込む。
func _gather_jackpot(symbol: StringName, token: int) -> bool:
	var config := stage.BATTLE_CONFIG
	var color: Color = ROLE_COLOR.get(symbol, Color.WHITE)
	var engine := stage.cabinet.engine
	_set_special(true)
	_hush = true
	AudioManager.pause_bgm(0.04)
	var k := maxf(director.rate * config.speed, 0.01)
	_grand = create_tween().set_ignore_time_scale(true)
	_grand.tween_property(stage.lcd, "hush", 0.68, config.jackpot_hush_time * 0.8 / k)
	if not await _wait(config.jackpot_hush_time, token):
		return false
	_grand.kill()
	stage.lcd.hush = 0.68
	engine.surge_color = color
	_grand = create_tween().set_ignore_time_scale(true)
	_grand.tween_property(engine, "surge", 1.0, config.jackpot_awake_time * 0.7 / k).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	AudioManager.play(&"altar_awaken")
	stage.stock_panel.flash(config.jackpot_awake_time / k)
	stage.cabinet.flash_gems(1.6)
	for g: StringName in MagicCircuits3D.GROUPS:
		engine.circuits.pulse(g, 1.8)
	stage.camera.shake(0.35, 0.4)
	_raise_seals(symbol, color, k)
	if not await _wait(config.jackpot_awake_time, token):
		return false
	for i in stage.stock_panel.entries.size():
		energy.launch(stage.panel_point(stage.stock_panel, stage.stock_panel.slot_uv(i)), power.core_point(), color, 0.0, config.jackpot_merge_time * 0.45 / k)
	AudioManager.play(&"glow", 0.0)
	power.full = true
	var tint: Array[Color] = [FX_COLOR.get(symbol, color), Color(1.0, 0.72, 0.26)]
	if not await power.open(tint, config.jackpot_merge_time, token):
		return false
	# 飛び込みながら、奥の戦場が明るく戻る
	_grand.kill()
	engine.surge = 1.0
	_grand = create_tween().set_ignore_time_scale(true)
	_grand.tween_property(stage.lcd, "hush", 0.0, config.dive_time * config.jackpot_dive_stretch / k)
	return true


## リールの窓から図柄が 1 つずつ浮かび、中央で重なって、画面の奥へ突き抜ける。
func _raise_seals(symbol: StringName, color: Color, k: float) -> void:
	_clear_seals()
	_seals = Control.new()
	_seals.set_anchors_preset(Control.PRESET_FULL_RECT)
	_seals.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_seals)
	var config := stage.BATTLE_CONFIG
	var cab := stage.cabinet
	var goal := get_viewport().get_visible_rect().size * Vector2(0.5, 0.40)
	for i in 3:
		var from := stage.camera.unproject_position(cab.to_global(Vector3((i - 1) * Cabinet3D.LCD_PITCH, Cabinet3D.REEL_Y, Cabinet3D.LCD_Z)))
		var up := from + Vector2((i - 1) * 70.0, -300.0)
		var seal := Control.new()
		seal.position = from
		seal.scale = Vector2.ONE * 0.7
		seal.modulate.a = 0.0
		_seals.add_child(seal)
		seal.add_child(_seal_image(SparkBurst3D._dot_texture(), 520.0, Color(1.0, 0.70, 0.28, 0.34), true))
		seal.add_child(_seal_image(_symbol_texture(symbol), 296.0, Color(1.0, 0.86, 0.50, 0.75), true))
		seal.add_child(_seal_image(_symbol_texture(symbol), 270.0, Color.WHITE, false))
		seal.add_child(_seal_image(_symbol_texture(symbol), 270.0, Color(color.lerp(Color.WHITE, 0.5), 0.45), true))
		var tw := _seals.create_tween().set_ignore_time_scale(true)
		tw.tween_interval(i * 0.07 / k)
		tw.tween_property(seal, "modulate:a", 1.0, 0.10 / k)
		tw.parallel().tween_property(seal, "position", up, 0.34 / k).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(seal, "scale", Vector2.ONE, 0.34 / k).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval((config.jackpot_awake_time - 0.34 - i * 0.07) / k)
		tw.tween_property(seal, "position", goal, config.jackpot_merge_time / k).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(seal, "scale", Vector2.ONE * 1.25, config.jackpot_merge_time / k)
		var dive := config.dive_time * config.jackpot_dive_stretch / k
		tw.tween_property(seal, "scale", Vector2.ONE * 5.0, dive).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(seal, "modulate:a", 0.0, dive * 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _seal_image(tex: Texture2D, size: float, color: Color, add: bool) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.size = Vector2(size, size)
	t.position = -t.size * 0.5
	t.modulate = color
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if add:
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		t.material = m
	return t


func _symbol_texture(symbol: StringName) -> Texture2D:
	var path := "res://assets/symbols/%s.png" % symbol
	if ResourceLoader.exists(path):
		return load(path)
	# 1 枚絵の無い図柄（BAR など）は、リールと同じ一覧から切り出す
	var atlas := stage.cabinet.symbol_atlas
	var index := maxi(stage.cabinet.symbol_set.index_of(symbol), 0)
	var cell := Vector2(atlas.texture.get_size()) / Vector2(atlas.grid)
	var t := AtlasTexture.new()
	t.atlas = atlas.texture
	t.region = Rect2(Vector2(index % atlas.grid.x, index / atlas.grid.x) * cell, cell)
	return t


func _clear_seals() -> void:
	if _seals != null:
		_seals.queue_free()
		_seals = null


## 大当たりの突入の後始末。戦場に着いたときと、途中で打ち切ったとき。
## sound: false なら BGM は止めたまま（乱入では、敵が現れてから戻す）。
func _end_grand(sound: bool = true) -> void:
	if _grand != null:
		_grand.kill()
		_grand = null
	stage.cabinet.engine.end_surge()
	stage.lcd.hush = 0.0
	stage.lcd.disturb = 0.0
	_clear_seals()
	if is_instance_valid(_cut_in):
		_cut_in.queue_free()
	if sound:
		_end_hush(0.3)
	_set_special(false)


func _play_support(events: Array, token: int) -> bool:
	var s := TurnActionBuffer.summarize(events.filter(func(e: Dictionary) -> bool: return e.get("step", &"") == &"support" and _mine(e)))
	var others := party.on() and events.any(func(e: Dictionary) -> bool: return e.get("step", &"") == &"support" and not _mine(e))
	if s.block + s.heal + s.gem <= 0 and not others:
		return true
	stage.field.show_all_mates = others
	director.shot(&"PARTY" if others else &"ALLY", 0.22)
	if s.block + s.heal + s.gem > 0:
		stage.field.ally.play_battle(&"cast")
	if others:
		party.lend(events)
		party.support(events)
	if not await _wait(0.26, token):
		return false
	var at := stage.field.ally_center()
	if s.gem > 0:
		_number(at + Vector3(0, 0.9, 0), "攻撃力アップ", 0.5, Color(0.45, 1.0, 0.90))
		fx.bless(Color(0.35, 1.0, 0.88), 1.0)
		AudioManager.play(&"battle_buff", -3.0)
	if s.heal > 0:
		_player_hp = mini(_player_hp + s.heal, game.battle.player_max_hp)
		_number(at + Vector3(0, 0.45, 0), "回復 +%d" % s.heal, 0.5, Color(0.62, 1.0, 0.70))
		fx.bless(Color(0.48, 1.0, 0.58), 0.7)
		AudioManager.play(&"rest_heal", -4.0)
	if s.block > 0:
		_block += s.block
		_number(at, "ブロック +%d" % s.block, 0.5, Color(0.64, 0.86, 1.0))
		_barrier(&"guard")
		fx.bless(Color(0.45, 0.76, 1.0), 0.6)
		AudioManager.play(&"battle_guard_up", -3.0)
	hud.show_player(_player_hp, _block)
	if not await _wait(0.42, token):
		return false
	for e: Dictionary in events:
		if e.type == &"rescue":
			party.rescue(e, false)
			if not await _wait(0.75, token):
				return false
	stage.field.show_all_mates = false
	if not game.battle.fallen:
		stage.field.ally.play_stance()
	return true


## 自分（主人公）の出来事か。協力では仲間の番号が付いている。
func _mine(e: Dictionary) -> bool:
	return int(e.get("member", 0)) == 0 and not e.has("link")


## 攻撃をスピン順に。踏み込んで斬る。大当たりの一撃は間を置いて大きく。
func _play_attacks(plan: Dictionary, token: int) -> bool:
	var groups := {}
	var order: Array[int] = []
	for e: Dictionary in plan.events:
		if e.get("step", &"attack") != &"attack" or not _mine(e) or (party.on() and e.type == &"overkill"):
			continue
		if e.type == &"damage_enemy" or e.type == &"damage_player" or EXTRAS.has(e.type) or (e.has("finisher") and (e.type == &"heal" or e.type == &"max_hp_gain")):
			var k: int = e.get("spin", 0)
			if not groups.has(k):
				groups[k] = []
				order.append(k)
			(groups[k] as Array).append(e)
	if order.is_empty():
		return await _wait(0.2, token)
	var field := stage.field
	var ally := field.ally
	var home := field.ally_markers[0].position
	var near := _near_point()
	var closed := false   # 敵の近くまで踏み込んでいるか
	_swing = 0
	for n in order.size():
		var hits: Array = groups[order[n]]
		var ult := _ultimate_of(plan, order[n])
		if not ult.is_empty():
			if closed:
				field.reset_ally()
			if not await ultimate.play(ult, hits, token):
				return false
			near = _near_point()
			closed = not ally.is_ranged()
			if closed:
				ally.position = near
			continue
		if hits.any(func(e: Dictionary) -> bool: return e.has("finisher")):
			if closed:
				field.reset_ally()
				closed = false
			if not await finishers.play(hits, token):
				return false
			near = _near_point()
			continue
		var total := 0
		var amounts: Array[int] = []
		var self_damage := 0
		var symbol: StringName = &"basic"
		var unit := -1
		var loud: Array[Dictionary] = []   # 攻撃のあとに見せる出来事
		_pending.clear()
		for e: Dictionary in hits:
			match e.type:
				&"damage_enemy":
					var direct: bool = not SIDE_SOURCES.has(e.get("source", &""))
					if unit < 0 and direct:
						unit = int(e.get("unit", 0))
					if direct and int(e.get("unit", 0)) == unit:
						total += int(e.amount)
						amounts.append(int(e.amount))
						if symbol == &"basic":
							symbol = e.symbol
						if int(e.get("shield", 0)) > 0:
							_pending.append({"type": &"shield", "unit": unit, "amount": e.shield})
					else:
						_pending.append(e)
				&"damage_player": self_damage += int(e.amount)
				&"break_gain", &"trait_gauge": _pending.append(e)
				_: loud.append(e)
		if amounts.is_empty():
			_flush_pending()
			if not await _play_loud(loud, token):
				return false
			continue
		if unit != field.focus:
			if closed:
				field.reset_ally()
				closed = false
			_focus(unit)
			ally.rotation.y = field.ally_yaw()
		near = _near_point()
		if symbol == &"":
			symbol = &"basic"
		var name_text := str(SpinAction.NAMES.get(symbol if not plan.basic else &"basic", "追撃"))
		if hits.any(func(e: Dictionary) -> bool: return e.get("source", &"") == &"full_board"):
			name_text += "の極致"
		elif hits.any(func(e: Dictionary) -> bool: return e.get("source", &"") == &"resonance"):
			name_text += "＋共鳴"
		elif hits.all(func(e: Dictionary) -> bool: return e.type != &"damage_enemy" or e.get("source", &"") == &"snipe"):
			name_text += "の狙い撃ち"
		elif hits.all(func(e: Dictionary) -> bool: return e.type != &"damage_enemy" or e.get("source", &"") == &"star"):
			name_text += "（逆さの星座）"
		for a: SpinAction in plan.get("actions", []):   # この回転で出た小さい技の名前
			if a.number == order[n]:
				for s: Dictionary in a.skills:
					if not s.big:
						name_text += "＋" + str(s.label)
		if SpinAction.category(symbol) == &"bonus" and _want_special(symbol):
			if closed:
				field.reset_ally()
				closed = false
			if not await _play_special(symbol, total, name_text, token):
				return false
			closed = not ally.is_ranged()
		else:
			var p := PRESENTATIONS.pick(symbol)
			var cast := p.style == AttackPresentation.Style.CAST or ally.is_ranged()
			if cast and closed:
				# 唱える技は間合いを取り直す（構図が切り替わる瞬間に戻す）
				field.reset_ally()
				closed = false
			if not cast and not closed:
				director.shot(&"ALLY", 0.22)
				fx.dash(FX_COLOR.get(symbol, Color.WHITE))
				AudioManager.play(&"battle_dash", -4.0)
				ally.play_move(12.0)
				if not await _slide(ally, home, near, 0.26, token):
					return false
				closed = true
			if not await _play_hit(p, symbol, amounts, name_text, n, n == order.size() - 1, token):
				return false
		_flush_pending()
		if not await _play_loud(loud, token):
			return false
		if self_damage > 0:
			_player_hp = maxi(_player_hp - self_damage, 0)
			_number(field.to_global(ally.position) + Vector3(0, 1.8, 0), "-%d" % self_damage, 0.4, Color(1.0, 0.5, 0.45))
			hud.show_player(_player_hp, _block)
			if not await _wait(0.2, token):
				return false
	if not closed:
		return true
	if game.battle.outcome == Battle.Outcome.WIN and not (party.on() and plan.events.any(func(e: Dictionary) -> bool: return e.type == &"damage_enemy" and not _mine(e))):
		return true   # とどめを刺したら、その場で決着へ
	director.shot(&"WIDE", 0.24)
	ally.play_move(12.0)
	if not await _slide(ally, near, home, 0.20, token):
		return false
	field.reset_ally()
	return true


## 着弾と同時に見せるもの: ほかの敵に届いたダメージ、ブレイク値、固有ゲージ。
func _flush_pending() -> void:
	var list := _pending.duplicate()
	_pending.clear()
	for e: Dictionary in list:
		var i := int(e.get("unit", 0))
		match e.type:
			&"damage_enemy": _side_damage(i, int(e.amount), FX_COLOR.get(e.symbol, Color(0.85, 0.75, 1.0)))
			&"shield": _absorb(i, int(e.amount))
			&"break_gain": hud.show_break(int(e.value), int(e.max), i)
			&"trait_gauge":
				hud.show_gauge(int(e.value), int(e.max), i)
				stage.field.enemies[i].set_charge(float(e.value) / maxf(float(e.max), 1.0))
				# 満ちたときは「錠がすべて開いた」がすぐ続くので、文字を重ねない
				if e.key != &"keys" or int(e.value) < int(e.max):
					_note(i, "%s　%d / %d" % [e.text, e.value, e.max], Color(0.90, 0.66, 1.0))


## 振りのないダメージ（波及・跳ね返り・状態異常）。
func _side_damage(i: int, amount: int, color: Color) -> void:
	if amount <= 0:
		return
	var boss := stage.field.enemies[i]
	var at := stage.field.enemy_center(i)
	_hp[i] = maxi(_hp[i] - amount, 0)
	hud.show_enemy_hp(_hp[i], i)
	boss.play_hit(0.35)
	boss.flash(color, 0.8, 0.2)
	BattleVfx.star(stage.field.fx_layer, at, 2.4, color, 0.24)
	BattleVfx.sparks(stage.field.fx_layer, at, Vector3.UP, 20, 7.0, color, 80.0)
	_number(at + Vector3(0, 0.7, 0), str(amount), 0.35, color.lerp(Color.WHITE, 0.4))


## バリアの表示を value に合わせる（HP の上の帯と、敵を包む殻）。
func _shell(i: int, value: int) -> void:
	_walls[i] = value
	var top := game.battle.units[i].max_hp * EnemyMutations.param(&"iron", &"barrier") / 100.0
	stage.field.auras[i].set_barrier(value / maxf(top, 1.0))


## バリアが攻撃を吸った。0 になると砕ける。
func _absorb(i: int, amount: int) -> void:
	var left := maxi(int(_walls.get(i, 0)) - amount, 0)
	_shell(i, left)
	hud.show_barrier(left, i)
	var at := stage.field.enemy_center(i)
	_note(i, "バリア −%d" % amount, BARRIER_COLOR.lightened(0.2))
	BattleVfx.ring(stage.field.fx_layer, at, stage.field.enemy_size(i) * 1.1, BARRIER_COLOR, 0.35)
	if left == 0:
		_note(i, "バリアが砕けた", GameTheme.GOOD, -0.2)
		BattleVfx.star(stage.field.fx_layer, at, 5.0, BARRIER_COLOR, 0.35)
		BattleVfx.sparks(stage.field.fx_layer, at, Vector3.UP, 60, 9.0, BARRIER_COLOR, 90.0)
		AudioManager.play(&"battle_block", -4.0)


## 敵の頭の横に出す短い言葉。
func _note(i: int, text: String, color: Color, power: float = -0.55) -> void:
	_number(stage.field.enemy_center(i) + Vector3(0, stage.field.enemy_size(i) * 0.34, 0), text, power, color, 0.75)


## ブレイク・固有能力の反応・部位破壊・段階の変化・撃破を、起きた順に見せる。
func _play_loud(list: Array[Dictionary], token: int) -> bool:
	for e: Dictionary in list:
		var last_down := -1
		if game.battle.outcome == Battle.Outcome.WIN and _downed.count(false) == 1:
			last_down = _downed.find(false)   # 最後の 1 体は、決着の演出で崩れる
		var i := int(e.get("unit", 0))
		var at := stage.field.enemy_center(i)
		var wait := 0.0
		match e.type:
			&"enemy_break":
				_break(i, str(e.cancelled))
				wait = 0.55
			&"trait":
				_note(i, str(e.text), GameTheme.GOOD if e.good else Color(1.0, 0.70, 0.55))
				AudioManager.play(&"perfect" if e.good else &"glow", -7.0)
				wait = 0.30
			&"part_break":
				_note(i, "%sを壊した" % e.name, GameTheme.HILITE)
				BattleVfx.debris(stage.field.fx_layer, at, Vector3.UP, 40, 8.0, 0.3)
				BattleVfx.star(stage.field.fx_layer, at, 4.0, BREAK_COLOR, 0.3)
				stage.field.enemies[i].jolt(0.14, 0.4)
				AudioManager.play(&"battle_smash", -6.0)
				_look_close(i)
				stage.field.enemies[i].set_state(_state_of(game.battle.units[i]))
				stage.field.enemies[i].set_regalia_state(_regalia_of(game.battle.units[i]))
				wait = 0.55
			&"enemy_phase":
				_show_title("%s の様子が変わった" % stage_name(i), 0.9, Color(1.0, 0.62, 0.52))
				BattleVfx.column(stage.field.fx_layer, at - Vector3(0, stage.field.enemy_size(i) * 0.48, 0), 2.0, 6.0, Color(1.0, 0.36, 0.30), 1.0)
				AudioManager.play(&"battle_charge", -4.0)
				stage.camera.shake(0.6, 0.5)
				_look_close(i)
				stage.field.enemies[i].set_state(_state_of(game.battle.units[i]))
				stage.field.enemies[i].set_regalia_state(_regalia_of(game.battle.units[i]))
				if _match_form(game.battle.units[i]):
					stage.field.enemies[i].flash(Color(1.0, 0.42, 0.34), 1.3, 0.5)
				wait = 0.85
			&"enemy_status":
				if int(e.stacks) > 0:
					var d := StatusSet.def(e.id)
					_note(i, "%s %d" % [d.display_name, e.stacks], d.color.lightened(0.3))
			&"enemy_heal": _heal_enemy(i, int(e.amount))
			&"enemy_buff":   # 変異「共鳴」: 仲間が倒れて強くなった
				var aura := EnemyMutations.TABLE.get_entry(&"resonance").aura
				_note(i, "共鳴　攻撃 +%d%%" % int(e.get("percent", 0)), aura.lightened(0.35))
				BattleVfx.ring(stage.field.fx_layer, at, 6.0, aura, 0.5)
				AudioManager.play(&"battle_buff", -6.0)
				wait = 0.35
			&"enemy_flee":
				_flee(i)
				wait = 0.75
			&"overkill":
				if i != last_down:
					_overkill(i, int(e.rank), str(e.label), int(e.percent))
					wait = 0.35
			&"enemy_down":
				if i != last_down and not _downed[i]:
					_fall(i)
					wait = 0.55
		if wait > 0.0 and not await _wait(wait, token):
			return false
	return true


## 部位が壊れた・段階が変わった敵の正面へ寄る。次の攻撃や行動が、自分の構図に切り替える。
func _look_close(i: int) -> void:
	if FxSettings.battle_tempo == FxSettings.BattleTempo.MINIMAL or fast or not director.in_field():
		return
	_focus(i)
	director.shot(&"BOSS_FACE", 0.12)


func stage_name(i: int) -> String:
	return game.battle.units[i].data.display_name


## ブレイク: 体勢が崩れ、予告していた行動が消える。
func _break(i: int, cancelled: String) -> void:
	var boss := stage.field.enemies[i]
	var at := stage.field.enemy_center(i)
	var layer := stage.field.fx_layer
	hud.show_break(1, 1, i, true)
	if int(_walls.get(i, 0)) > 0:
		_absorb(i, _walls[i])
	boss.slumped = true
	boss.jolt(0.16, 0.5)
	boss.flash(BREAK_COLOR, 1.2, 0.4)
	BattleVfx.star(layer, at, 6.0, BREAK_COLOR, 0.36)
	BattleVfx.ring(layer, at, 8.0, BREAK_COLOR, 0.5)
	BattleVfx.debris(layer, at, Vector3.UP, 46, 9.0, 0.28, 1.3, 80.0)
	BattleVfx.crack(layer, at - Vector3(0, stage.field.enemy_size(i) * 0.48, 0), 3.4, BREAK_COLOR, 2.4)
	stage.camera.shake(0.9, 0.4)
	_freeze(0.12)
	_number(at + Vector3(0, 0.5, 0), "BREAK!", 2.0, BREAK_COLOR.lightened(0.35), 0.40)
	if cancelled != "":
		_number(at - Vector3(0, stage.field.enemy_size(i) * 0.22, 0), "「%s」を止めた" % cancelled, -0.35, GameTheme.GOOD, 0.6)
	AudioManager.play(&"battle_smash", -2.0)
	AudioManager.play(&"battle_block", -3.0)


func _heal_enemy(i: int, amount: int) -> void:
	if amount <= 0 or _downed[i]:
		return
	_hp[i] = mini(_hp[i] + amount, game.battle.units[i].max_hp)
	hud.show_enemy_hp(_hp[i], i)
	BattleVfx.motes(stage.field.fx_layer, stage.field.enemy_center(i) - Vector3(0, 1.2, 0), 1.3, 40, Color(0.40, 1.0, 0.56), 1.1, 2.4)
	_number(stage.field.enemy_center(i), "+%d" % amount, 0.4, Color(0.58, 1.0, 0.68))
	AudioManager.play(&"rest_heal", -8.0)


## 仲間が残っている敵が 1 体倒れる。崩れて、光になって消える。
func _fall(i: int) -> void:
	_downed[i] = true
	_hp[i] = 0
	var boss := stage.field.enemies[i]
	var at := stage.field.enemy_center(i)
	var glow := Color(0.45, 1.0, 0.88)
	boss.slumped = false
	boss.play_down()
	stage.field.auras[i].fade()
	BattleVfx.star(stage.field.fx_layer, at, 5.0, glow, 0.36)
	BattleVfx.debris(stage.field.fx_layer, at, Vector3.UP, 40, 8.0, 0.32, 1.4, 90.0)
	BattleVfx.dust(stage.field.fx_layer, at - Vector3(0, 1.0, 0), 2.4, 24)
	BattleVfx.motes(stage.field.fx_layer, at - Vector3(0, 1.0, 0), 1.6, 50, glow, 1.8, 2.6)
	AudioManager.play(&"battle_smash", -5.0)
	var battle := game.battle
	await get_tree().create_timer(0.75 / maxf(director.rate, 0.1), true, false, true).timeout
	if battle == game.battle and _downed[i]:   # やり直していなければ
		boss.visible = false


## 敵が逃げる: 光に包まれ、奥の闇へ跳んで消える。
func _flee(i: int) -> void:
	_downed[i] = true
	var boss := stage.field.enemies[i]
	var at := stage.field.enemy_center(i)
	var gold := Color(1.0, 0.82, 0.32)
	_show_title("%s は逃げていった" % stage_name(i), 0.9, gold)
	stage.field.auras[i].fade()
	BattleVfx.dust(stage.field.fx_layer, at - Vector3(0, stage.field.enemy_size(i) * 0.45, 0), 2.2, 26)
	BattleVfx.motes(stage.field.fx_layer, at, 1.4, 40, gold, 1.2, 1.6)
	AudioManager.play(&"battle_dash", -2.0)
	var from := boss.position
	var tw := create_tween().set_ignore_time_scale(true).set_speed_scale(maxf(director.rate, 0.1))
	tw.tween_property(boss, "position", from + Vector3(1.2, 1.6, -3.5), 0.28).set_ease(Tween.EASE_OUT)
	tw.tween_property(boss, "position", from + Vector3(3.0, 0.2, -9.0), 0.30).set_ease(Tween.EASE_IN)
	var battle := game.battle
	tw.tween_callback(func() -> void:
		boss.position = from
		if battle == game.battle and _downed[i]:
			boss.visible = false)


## 余りのダメージの格付け。上の段ほど大きく、JACKPOT KILL では金貨が吹き上がる。
func _overkill(i: int, rank: int, label: String, percent: int) -> void:
	var c := OVERKILL_COLOR[clampi(rank - 1, 0, OVERKILL_COLOR.size() - 1)]
	var at := stage.field.enemy_center(i)
	var foot := at - Vector3(0, stage.field.enemy_size(i) * 0.48, 0)
	var layer := stage.field.fx_layer
	_show_title("%s　%d%%" % [label, percent], 0.7 + 0.25 * rank, c.lightened(0.25))
	BattleVfx.column(layer, foot, 1.0 + 0.5 * rank, 6.0 + 2.0 * rank, c, 0.8 + 0.2 * rank)
	BattleVfx.ring(layer, at, 5.0 + 3.0 * rank, c, 0.45 + 0.1 * rank)
	if rank >= 2:
		BattleVfx.crack(layer, foot, 3.0 + rank, c, 2.0)
		stage.camera.shake(0.5 + 0.3 * rank, 0.4)
	if rank >= 3:
		BattleVfx.sparks(layer, at, Vector3.UP, 160, 13.0, c, 50.0, 1.3, 2.0)
		BattleVfx.motes(layer, foot, 2.6, 120, c, 2.0, 4.5)
		stage.flash.flash(c, FxSettings.flash_amount(0.25), 0.4)
	AudioManager.play(&"overkill", -4.0 + rank, 1.0 + 0.06 * (rank - 1))


## 敵の手前の、斬りかかる位置。
func _near_point() -> Vector3:
	var near := stage.field.ally_markers[0].position.lerp(stage.field.enemy_markers[stage.field.focus].position, 0.70)
	near.y = 0.0
	return near


## 1 スピンぶんの攻撃。成立したラインの数だけ振る（多いときは最後にまとめる）。last: このターンの最後の攻撃か。
func _play_hit(p: AttackPresentation, symbol: StringName, amounts: Array[int], name_text: String, n: int, last: bool, token: int) -> bool:
	var field := stage.field
	var ally := field.ally
	var color: Color = FX_COLOR.get(symbol, Color.WHITE)
	var brief := FxSettings.battle_tempo == FxSettings.BattleTempo.MINIMAL
	var shot: StringName = &"IMPACT" if brief or p.strike_shots.is_empty() else p.strike_shots[n % p.strike_shots.size()]
	var hits := _merge(amounts, 1 if brief else 4)
	_show_title(name_text, 0.6)
	if ally.is_magic() and p.style != AttackPresentation.Style.CAST:
		return await _play_magic(p, symbol, hits, color, shot, n, token)
	if ally.is_gunner():
		return await _play_gun(p, symbol, hits, color, shot, n, token)
	match p.style:
		AttackPresentation.Style.CAST:
			var hit := BattleMoves.hit_time(&"cast")
			director.shot(shot if brief else p.windup_shot, 0.0)
			ally.play_battle(&"cast")
			if not await _wait(0.30, token):
				return false
			fx.call_thunder(color)
			AudioManager.play(&"battle_charge", -4.0)
			if not await _wait(hit - 0.30 - 0.06, token):
				return false
			director.shot(shot, 0.0)
			if not await _wait(0.06, token):
				return false
			for i in hits.size():
				var power := _power(hits[i], n)
				fx.thunder(color, power, i == 0)
				AudioManager.play(&"battle_thunder", -5.0 + 4.0 * power)
				_land(symbol, hits[i], power, i == hits.size() - 1, p.shake, 1.0 if i % 2 == 0 else -1.0)
				if not await _wait(0.20 if i < hits.size() - 1 else p.recover, token):
					return false
		AttackPresentation.Style.HEAVY:
			var total := 0
			for v in amounts:
				total += v
			var power := maxf(_power(total, n), 0.5)
			director.shot(&"SLASH_L" if brief else &"IMPACT", 0.0)
			field.arm("skull_hammer")
			fx.trail.follow(field.weapon)
			fx.summon_hammer(color)
			AudioManager.play(&"battle_summon", -4.0)
			ally.play_battle(&"smash")
			if not await _wait(0.30, token):
				return false
			director.shot(shot, 0.0)
			_trail(color)
			AudioManager.play(&"battle_swing_heavy", -4.0)
			if not await _wait(BattleMoves.hit_time(&"smash") - 0.30, token):
				return false
			fx.smash(color, power, _symbol_texture(symbol))
			AudioManager.play(&"battle_smash", -3.0)
			_land(symbol, total, power, true, p.shake, 0.0)
			if not await _wait(p.recover + 0.12, token):
				return false
			fx.trail.on = false
			field.arm(ally.data.weapon)
		_:
			director.shot(shot, 0.0)
			fx.trail.follow(field.weapon)
			for i in hits.size():
				var end := i == hits.size() - 1
				var power := _power(hits[i], n)
				# 続けて振るほど動きが変わり、ターンの最後は跳んで叩き割る
				var move: StringName = &"thrust" if symbol == &"basic" and not (last and n > 0) else [&"slash_a", &"slash_b"][_swing % 2]
				if last and end and (_swing > 0 or power > 0.6):
					move = &"slash_c"
				_swing += 1
				ally.play_battle(move)
				var wait := BattleMoves.hit_time(move)
				if not await _wait(wait * 0.55, token):
					return false
				_trail(color)
				AudioManager.play(&"battle_swing", -5.0)
				if not await _wait(wait * 0.45, token):
					return false
				fx.slash(move, color, power, move == &"slash_c")
				AudioManager.play(&"battle_slash_heavy" if move == &"slash_c" else &"battle_slash", -4.0 + 3.0 * power)
				_land(symbol, hits[i], power, move == &"slash_c", p.shake, {&"slash_a": -1.0, &"slash_b": 1.0}.get(move, 0.0))
				if not await _wait(0.14 if not end else p.recover * (1.2 if move == &"slash_c" else 0.62), token):
					return false
				fx.trail.on = false
	return true


## 魔法使いの通常攻撃: その場から星の弾を撃つ。叩きつける役（ドクロ）は、敵の足元から突き上げる。
func _play_magic(p: AttackPresentation, symbol: StringName, hits: Array[int], color: Color, shot: StringName, n: int, token: int) -> bool:
	var field := stage.field
	var ally := field.ally
	var heavy := p.style == AttackPresentation.Style.HEAVY
	director.shot(&"ALLY" if n % 2 == 0 else &"BEHIND", 0.0)
	for i in hits.size():
		var end := i == hits.size() - 1
		var power := _power(hits[i], n)
		var move: StringName = [&"spell_a", &"spell_b"][_swing % 2]
		_swing += 1
		ally.play_battle(move)
		if not await _wait(BattleMoves.hit_time(move), token):
			return false
		var tip := fx.weapon_tip()
		UltimateFx.cast_flash(field.fx_layer, tip, color)
		AudioManager.play(&"magic_shot", -5.0, 1.0 + 0.06 * i)
		var fly := 0.17
		var k := maxf(director.rate * stage.BATTLE_CONFIG.speed, 0.01)
		var at := fx.contact_point(0.2)
		for s in (3 if end else 2):
			UltimateFx.shot(field.fx_layer, tip, at + Vector3(0, 0.35 * (s - 1), 0), color, fly / k, 1.0 + 0.6 * power)
		if not await _wait(fly * 0.6, token):
			return false
		director.shot(shot, 0.0)
		if not await _wait(fly * 0.4, token):
			return false
		if heavy:
			fx.smash(color, maxf(power, 0.5), _symbol_texture(symbol))
			AudioManager.play(&"battle_smash", -4.0)
		else:
			UltimateFx.shot_hit(field.fx_layer, at, fx.enemy_foot(), color, power)
			AudioManager.play(&"magic_hit", -4.0 + 3.0 * power)
		_land(symbol, hits[i], power, heavy, p.shake, 1.0 if i % 2 == 0 else -1.0)
		if not await _wait(0.12 if not end else p.recover * 0.8, token):
			return false
	return true


## 銃の通常攻撃: その場から 3 発ずつ撃つ。雷の役は弾に稲妻が落ち、叩きつける役（ドクロ）は重い 1 発で吹き飛ばす。
func _play_gun(p: AttackPresentation, symbol: StringName, hits: Array[int], color: Color, shot: StringName, n: int, token: int) -> bool:
	var field := stage.field
	var ally := field.ally
	var heavy := p.style == AttackPresentation.Style.HEAVY
	director.shot(&"GUN", 0.0)
	ally.play_battle(&"gun_aim")
	if not await _wait(0.16, token):
		return false
	for i in hits.size():
		var end := i == hits.size() - 1
		var power := _power(hits[i], n)
		if heavy:
			gun_shot(color, 1.6, fx.contact_point(0.1))
			AudioManager.play(&"gun_blast", -5.0)
			director.shot(shot, 0.0)
			if not await _wait(0.06, token):
				return false
			fx.smash(color, maxf(power, 0.5), _symbol_texture(symbol))
			AudioManager.play(&"battle_smash", -5.0)
		else:
			for s in 3:   # 三点射
				var at := fx.contact_point(0.28 * (s - 1)) + stage.camera.global_basis.x * (0.22 * (s - 1))
				gun_shot(color, 0.7, at)
				if s == 1 and i > 0:
					director.shot(shot, 0.0)
				if not await _wait(0.055, token):
					return false
				GunFx.hit(field.fx_layer, at, -fx.forward(), color, 0.25 + 0.6 * power)
			director.shot(shot, 0.0)
			if p.style == AttackPresentation.Style.CAST:
				fx.thunder(color, power, i == 0)
				AudioManager.play(&"battle_thunder", -7.0 + 4.0 * power)
		_land(symbol, hits[i], power, heavy, p.shake, 1.0 if i % 2 == 0 else -1.0)
		if not await _wait(0.13 if not end else p.recover * 0.8, token):
			return false
	AudioManager.play(&"gun_shells", -10.0)
	ally.play_stance()
	return true


## 1 発撃つ: 発射炎・曳光弾・薬莢・反動・音。at は当たる所。
func gun_shot(color: Color, power: float, at: Vector3) -> void:
	var field := stage.field
	var tip := fx.weapon_tip()
	var way := (at - tip).normalized()
	field.ally.kick(0.6 + 0.4 * power)
	GunFx.muzzle(field.fx_layer, tip, way, way.cross(Vector3.UP), power)
	GunFx.tracer(field.fx_layer, tip, at, color, 0.05 / maxf(director.rate * stage.BATTLE_CONFIG.speed, 0.01), power)
	AudioManager.play(&"gun_shot", -5.0 + 2.0 * power, FxSettings.rng.randf_range(0.94, 1.06))


## この番号の行動が必殺技なら、その中身（違えば空）。
func _ultimate_of(plan: Dictionary, number: int) -> Dictionary:
	for a: SpinAction in plan.get("actions", []):
		if a.number == number and not a.ultimate.is_empty():
			return a.ultimate
	return {}


## 多すぎるヒットは最後の 1 振りにまとめる。
func _merge(amounts: Array[int], top: int) -> Array[int]:
	var out: Array[int] = []
	for i in amounts.size():
		if out.size() < top:
			out.append(amounts[i])
		else:
			out[top - 1] += amounts[i]
	return out


## 見た目の強さ（0.15〜1）。ダメージの大きさと、このターンで何回つながったか。
func _power(amount: int, n: int) -> float:
	return minf(clampf(amount / 45.0, 0.15, 1.0) * (1.0 + PRESENTATIONS.combo_step * n), 1.0)


func _trail(color: Color) -> void:
	fx.trail.color = color
	fx.trail.on = true


## 着弾の手応え: 数字と HP、敵ののけぞりと光、動きの止め、揺れ、寄り。
func _land(symbol: StringName, amount: int, power: float, heavy: bool, shake: float, twist: float, big: bool = false) -> void:
	var color: Color = FX_COLOR.get(symbol, Color.WHITE)
	var at := stage.field.enemy_center()
	stage.boss.play_hit(power, twist)
	stage.boss.flash(color, 0.7 + 0.5 * power, 0.16 + 0.08 * power)
	stage.boss.jolt(0.05 + 0.10 * power, 0.16 + 0.12 * power)
	if amount > 0:
		var i := stage.field.focus
		_hp[i] = maxi(_hp[i] - amount, 0)
		hud.show_enemy_hp(_hp[i], i)
		var side := stage.camera.global_basis.x * (twist * 0.7 + FxSettings.rng.randf_range(-0.25, 0.25))
		_number(at + Vector3(0, 0.9, 0) + side, str(amount), 2.4 if big else 0.6 + power + (0.3 if heavy else 0.0), (ROLE_COLOR.get(symbol, Color.WHITE) as Color).lerp(Color.WHITE, 0.35))
	_flush_pending()
	stage.camera.shake(minf((0.30 + 0.60 * power + (0.2 if heavy else 0.0)) * shake, 1.3), 0.26 + (0.14 if heavy else 0.0))
	AudioManager.play(&"impact", -9.0 + 5.0 * power)
	director.push(0.04 + 0.05 * power, 0.10)
	_freeze(0.045 + 0.055 * power + (0.04 if heavy else 0.0))


## 当たった瞬間、敵と味方の動きだけを止める（火花や煙は動き続ける）。
func _freeze(seconds: float) -> void:
	if fast:
		return
	_frozen += 1
	_apply_rate()
	var token := _token
	await get_tree().create_timer(seconds / maxf(director.rate, 0.1), true, false, true).timeout
	if token == _token:
		_frozen = maxi(_frozen - 1, 0)
		_apply_rate()


## 必殺技の専用演出を流すか（設定と、このゲームで見たことがあるか）。
func _want_special(symbol: StringName) -> bool:
	if not _special_allowed(symbol):
		return false
	_seen_special[symbol] = true
	return true


## 設定が許しているか（見たことにはしない）。
func _special_allowed(symbol: StringName) -> bool:
	if FxSettings.battle_tempo == FxSettings.BattleTempo.MINIMAL or FxSettings.special_mode == FxSettings.SpecialMode.NEVER:
		return false
	return FxSettings.special_mode != FxSettings.SpecialMode.FIRST_ONLY or not _seen_special.has(symbol)


## 大当たりの一撃: 無音 → 顔 → 沈んで力をためる → 背後 → 駆け抜け → 止まった時間に無数の斬撃 → 静寂 → 大爆発 → 引き。
## BAR は、金の延べ板が 3 枚降ってから叩き割る。
func _play_special(symbol: StringName, total: int, name_text: String, token: int) -> bool:
	var field := stage.field
	var ally := field.ally
	var color: Color = FX_COLOR.get(symbol, Color.WHITE)
	_set_special(true)
	_hush = true
	AudioManager.pause_bgm(0.04)
	field.set_dim(0.55, 0.2)
	ally.play_stance()
	director.shot(&"FACE", 0.0)
	_glint(symbol, color)
	if not await _wait(0.58, token):
		return false
	AudioManager.play(&"battle_charge", 0.0)
	ally.play_battle(&"iai_ready")
	fx.charge(color, 3, 0.8)
	director.shot(&"SIDE", 0.34)
	if not await _wait(0.42, token):
		return false
	BattleVfx.arcs(field.fx_layer, field.ally_center(), 0.9, 6, color, 0.4)
	director.shot(&"BEHIND", 0.30)
	BattleRing3D.circle(field.fx_layer, field.enemy_center(), 3.4, color, 1.6)
	if not await _wait(0.38, token):
		return false
	_show_title(name_text, 0.9, color.lerp(Color.WHITE, 0.4))
	if not await _strike_finale(symbol, total, color, 8 if symbol != &"bar" else 0, token):
		return false
	director.shot(&"WIDE", 0.42)
	if not await _wait(0.60, token):
		return false
	_set_special(false)
	return true


## 駆け抜けて決める一撃（大当たりと RUSH の締めで共通）。cuts: 無数の斬撃の本数。total が 0 なら数字と HP を動かさない。
func _strike_finale(symbol: StringName, total: int, color: Color, cuts: int, token: int) -> bool:
	var field := stage.field
	var ally := field.ally
	if ally.is_magic():
		# 魔法使いは駆け寄らず、杖を振り下ろして光の槍を放つ
		ally.play_battle(&"call_star", 0.0)
		AudioManager.play(&"magic_shot", 0.0)
		for i in 5:
			UltimateFx.shot(field.fx_layer, fx.weapon_tip(), fx.contact_point(0.5 * (i - 2)), color, 0.13 / maxf(director.rate * stage.BATTLE_CONFIG.speed, 0.01), 1.8)
		if not await _wait(0.13, token):
			return false
		director.shot(&"FINISH", 0.0)
		UltimateFx.shot_hit(field.fx_layer, fx.contact_point(), fx.enemy_foot(), color, 1.0)
		AudioManager.play(&"magic_hit")
	elif ally.is_gunner():
		# 銃は、狙いを定めて重い 1 発
		ally.play_battle(&"gun_aim")
		if not await _wait(0.10, token):
			return false
		gun_shot(color, 2.0, fx.contact_point())
		AudioManager.play(&"gun_blast", -2.0)
		if not await _wait(0.05, token):
			return false
		director.shot(&"FINISH", 0.0)
		GunFx.hit(field.fx_layer, fx.contact_point(), -fx.forward(), color, 1.0)
	else:
		fx.dash(color)
		AudioManager.play(&"battle_dash", 0.0)
		fx.trail.follow(field.weapon)
		_trail(color)
		ally.play_battle(&"iai_ready")
		if not await _slide(ally, field.ally_markers[0].position, _near_point(), 0.13, token):
			return false
		director.shot(&"FINISH", 0.0)
		ally.play_battle(&"iai_cut", 0.0)
		fx.slash(&"iai_cut", color, 1.0, false)
		AudioManager.play(&"battle_slash_heavy", -2.0)
	stage.boss.jolt(0.10, 0.9)
	stage.boss.flash(color, 0.9, 0.3)
	if not await _wait(0.10, token):   # 振り抜いた姿まで動かしてから
		return false
	_frozen += 1   # 敵と主人公の時間が止まる
	_apply_rate()
	if not await _wait(0.10, token):
		return false
	fx.trail.on = false
	for i in cuts:
		fx.flurry(symbol, color, i)
		stage.camera.shake(0.35, 0.12)
		AudioManager.play(&"battle_slash", -7.0 + 0.5 * i)
		if not await _wait(0.055, token):
			return false
	if symbol == &"bar":
		for i in 3:
			var fall := fx.drop_slab(i, _symbol_texture(symbol))
			AudioManager.play(&"battle_swing_heavy", -6.0)
			if not await _wait(fall * maxf(director.rate, 0.1), token):
				return false
			fx.slab_land(i, color)
			stage.camera.shake(0.6 + 0.15 * i, 0.2)
			AudioManager.play(&"battle_smash", -5.0 + i)
			if not await _wait(0.08, token):
				return false
	# 斬り終えて、ひと呼吸の静寂
	if not await _wait(0.20, token):
		return false
	_frozen = maxi(_frozen - 1, 0)
	_apply_rate()
	_end_hush(0.4)
	field.set_dim(0.0, 0.12)
	fx.finale(symbol, color)
	_land(symbol, total, 1.0, true, 1.5, 0.0, true)
	stage.flash.flash(color.lerp(Color.WHITE, 0.4), FxSettings.flash_amount(0.30), 0.35)
	AudioManager.play(&"battle_finale")
	AudioManager.play(&"win_big", -5.0)
	return await _wait(0.62, token)


## 両方の瞳に、成立した図柄を映す。
func _glint(symbol: StringName, color: Color) -> void:
	var field := stage.field
	var h := stage.BATTLE_CONFIG.ally_height
	var facing := field.global_basis * field.ally.basis.orthonormalized()
	var k := maxf(director.rate, 0.1)
	for side: float in [-1.0, 1.0]:
		var eye := field.to_global(field.ally.position) + facing * (field.ally.data.eye * Vector3(side, 1.0, 1.0) * h)
		var t := TextureRect.new()
		t.texture = _symbol_texture(symbol)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.size = Vector2(64, 64)
		t.pivot_offset = t.size * 0.5
		t.modulate = Color(color.lerp(Color.WHITE, 0.3), 0.0)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var add := CanvasItemMaterial.new()
		add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		t.material = add
		_layer.add_child(t)
		t.position = stage.camera.unproject_position(eye) - t.size * 0.5
		var tw := t.create_tween().set_ignore_time_scale(true)
		tw.tween_property(t, "modulate:a", 0.95, 0.16 / k)
		tw.tween_interval(0.30 / k)
		tw.tween_property(t, "modulate:a", 0.0, 0.12 / k)
		tw.tween_callback(t.queue_free)


## 敵が崩れ落ちる。
func _play_down(token: int) -> bool:
	if not _downed.has(false):   # 最後の敵が逃げた: 勝ちだが、倒してはいない
		AudioManager.stop_bgm(0.8)
		return await _wait(0.6, token)
	_set_special(true)
	AudioManager.stop_bgm(0.4)
	AudioManager.play(&"boss_defeat")
	for i in _hp.size():
		if not _downed[i]:
			_focus(i)
	director.shot(&"IMPACT", 0.5)
	var glow := Color(0.45, 1.0, 0.88)
	stage.boss.jolt(0.09, 0.7)
	for i in 4:
		fx.crumble(glow)
		stage.boss.flash(glow, 0.6 + 0.15 * i, 0.12)
		AudioManager.play(&"battle_slash", -9.0 + i)
		if not await _wait(0.12, token):
			return false
	stage.boss.play_down()
	var last := stage.field.focus
	_downed[last] = true
	stage.field.auras[last].fade()
	fx.burst_down(glow)
	var rank := game.battle.overkill_rank(game.battle.units[last])
	if rank > 0:
		var u := game.battle.units[last]
		_overkill(last, rank, game.battle.overkill_rules.labels[rank - 1], u.overkill * 100 / u.max_hp)
	stage.camera.shake(1.0, 0.6)
	AudioManager.play(&"battle_smash", -2.0)
	if not await _wait(1.0, token):
		return false
	stage.field.reset_ally()
	stage.field.show_all_mates = party.on()
	director.shot(&"PARTY_WIN" if party.on() else &"VICTORY", 0.0)
	stage.field.ally.play_victory()
	reactions.on_victory()
	party.victory()
	if party.on():   # この戦いの貢献。早送りできる
		party.show_board()
		var ok := await _wait(1.8, token)
		party.board.close()
		return ok
	return await _wait(0.5, token)


func _play_defeat(token: int) -> bool:
	AudioManager.stop_bgm(1.2)
	director.shot(&"DEFEAT", 0.8)
	return await _wait(0.9, token)


## RUSH の回転で敵を倒した: 筐体の画面から飛び込み、とどめの一撃と崩れるところを全画面で見せる（ダメージは反映済み）。
func play_finish(done: Callable, total: int = 0, rank: int = 0) -> void:
	_token += 1
	var token := _token
	active = true
	if not await _play_rush_strike(total, rank, token) or not await _play_down(token):
		return
	active = false
	_set_fast(false)
	done.call()


## RUSH が終わった（敵はまだ立っている）: 締めの一撃と、RUSH で与えた合計を見せて筐体へ戻る。
## 合計はすでに反映したダメージの和なので、ここで敵の HP は動かさない。
func play_rush_end(total: int, rank: int, done: Callable) -> void:
	if total <= 0 or FxSettings.battle_tempo == FxSettings.BattleTempo.MINIMAL:
		done.call()
		return
	_token += 1
	var token := _token
	active = true
	if not await _play_rush_strike(total, rank, token) or not await _wait(0.35, token):
		return
	director.leave()
	while token == _token and director.view != BattleCameraDirector.View.SLOT:
		await get_tree().process_frame
	if token != _token:
		return
	stage.field.reset_ally()
	active = false
	_set_fast(false)
	sync()
	done.call()


## 液晶へ飛び込み、RUSH の締めの一撃。上位の RUSH（rank 1 以上）は顔・魔法陣・三重の衝撃波まで付ける。
func _play_rush_strike(total: int, rank: int, token: int) -> bool:
	_set_fast(false)
	_set_special(true)
	var field := stage.field
	var ally := field.ally
	var symbol: StringName = [&"seven", &"wild", &"rainbow_seven"][clampi(rank, 0, 2)]
	var color: Color = FX_COLOR[symbol]
	stage.lcd.pulse(1.0)
	AudioManager.play(&"fate_enter", -4.0)
	director.dive()
	while token == _token and not director.in_field():
		await get_tree().process_frame
	if token != _token:
		return false
	var upper := rank > 0 and FxSettings.battle_tempo != FxSettings.BattleTempo.MINIMAL
	ally.play_stance()
	AudioManager.play(&"battle_charge", -3.0)
	fx.charge(color, 1 + rank, 0.7)
	if upper:
		field.set_dim(0.45, 0.15)
		director.shot(&"FACE", 0.0)
		BattleRing3D.circle(field.fx_layer, field.to_global(ally.position), 2.2, color, 1.3)
		SparkBurst3D.spawn(field.fx_layer, field.ally_center(), 2.4, 0.9, color, true)
		if not await _wait(0.55, token):
			return false
	director.shot(&"BEHIND", 0.0)
	ally.play_battle(&"iai_ready")
	BattleRing3D.circle(field.fx_layer, field.enemy_center(), 2.4 + 0.7 * rank, color, 1.2)
	if not await _wait(0.34, token):
		return false
	if not await _strike_finale(symbol, 0, color, 4 + 2 * rank, token):
		return false
	if total > 0:
		_show_title("RUSH で与えたダメージ", 0.9, color.lerp(Color.WHITE, 0.4))
		_number(field.enemy_center() + Vector3(0, 0.8, 0), str(total), 2.0 + 0.4 * rank, color.lerp(Color.WHITE, 0.35), 0.7)
	return await _wait(0.75, token)


# ---------------------------------------------------------------- 敵の行動

func _play_enemy(events: Array) -> void:
	_token += 1
	var token := _token
	active = true
	hud.show_player(_player_hp, _block)
	_reset_ally()
	var split := split_turns(events)
	var acts: Array = split.acts
	if not await _awaken(token):
		return
	for n in acts.size():
		if not await _play_enemy_act(acts[n], n, token):
			return
	game.begin_enemy_attack()
	game.begin_enemy_resolving()
	if not await _play_turn_end(split.tail, token):
		return
	for e: Dictionary in events:
		if e.type == &"rescue" and party.on():
			party.rescue(e, true)
			if not await _wait(0.85, token):
				return
			stage.field.show_all_mates = false
	if before_sync.is_valid():
		before_sync.call("敵の番")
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
		_reset_ally()
		party.reset()
		reactions.on_return(game.battle.player_hp, game.battle.player_max_hp)
	active = false
	_set_fast(false)
	sync()
	game.finish_enemy_turn()


## 主人公を立ち位置へ戻す。倒れている間は横たわったまま。
func _reset_ally() -> void:
	stage.field.reset_ally()
	if game.battle.fallen:
		party.lie(stage.field.ally, 0.0)


## 敵の番の出来事を、敵 1 体の行動ごとと、ターンの終わり（状態異常など）に分ける。
## enemy_action は、その敵の行動の最後に並んでいる。途中で決着が付いたときは付かないことがある。
static func split_turns(events: Array) -> Dictionary:
	var acts: Array = []
	var cur: Array[Dictionary] = []
	for e: Dictionary in events:
		cur.append(e)
		if e.type == &"enemy_action":
			acts.append(cur)
			cur = []
		elif acts.size() > 0 and cur.size() == 1 and (e.type == &"reflect" or e.type == &"enemy_down") and int(e.get("unit", -1)) == int(acts[-1][-1].get("unit", -2)):
			acts[-1].append(e)
			cur = []
	if cur.any(func(e: Dictionary) -> bool: return e.type == &"reflect" or (e.type == &"damage_player" and not e.has("source"))):
		acts.append(cur)
		cur = []
	return {"acts": acts, "tail": cur}


## 敵 1 体の行動。n: このターンで何体目か（2 体目からは少し短く）。
func _play_enemy_act(events: Array, n: int, token: int) -> bool:
	var attacks: Array[Dictionary] = []
	var loud: Array[Dictionary] = []
	var reflect := 0
	var label := ""
	var note := ""
	var stopped := false
	var kind: StringName
	var unit := stage.field.focus
	var mates := {}                   # 仲間の番号 → 受けた攻撃の並び
	var downs: Array[int] = []        # この行動で倒れた人
	for e: Dictionary in events:
		if e.type == &"member_down":
			downs.append(int(e.member))
			continue
		if int(e.get("member", 0)) > 0 and not _mate_event(e, mates):
			unit = int(e.get("unit", unit))
			continue
		match e.type:
			&"enemy_action":
				label = str(e.get("label", ""))
				kind = e.get("kind", &"")
				stopped = kind == &"broken"
				unit = int(e.get("unit", 0))
			&"reflect":
				reflect += int(e.amount)
				unit = int(e.get("unit", unit))
			&"enemy_block": note = "守りを固めた"
			&"enemy_buff":
				if e.has("source"):
					loud.append(e)
				else:
					note = "攻撃力が上がった"
			&"poisoned": note = "毒を受けた"
			&"jammed": note = "次のターンの回転 −%d" % int(e.get("amount", 0))
			&"enemy_charge": note = "力をためている…"
			&"player_status": note = "%s %d" % [StatusSet.def(e.id).display_name, e.stacks]
			&"damage_player":
				attacks.append(e)
				unit = int(e.get("unit", unit))
			&"damage_enemy", &"break_gain", &"trait_gauge": _pending.append(e)
			_:
				if EXTRAS.has(e.type):
					loud.append(e)
	_focus(unit)
	if not game.battle.fallen:
		stage.field.ally.rotation.y = stage.field.ally_yaw()
	var sum := 0
	for a in attacks:
		sum += int(a.amount) + int(a.blocked)
	for m: int in mates:
		var one := 0
		for a: Dictionary in mates[m]:
			one += int(a.amount) + int(a.blocked)
		sum = maxi(sum, one)
	var heavy := sum >= 14
	director.shot(&"ENEMY_LOW" if heavy and FxSettings.battle_tempo != FxSettings.BattleTempo.MINIMAL else &"ENEMY", 0.24 if n == 0 else 0.18)
	_show_title(label, 1.0, Color(1.0, 0.66, 0.54) if not stopped else GameTheme.GOOD)
	if not await _wait(0.34 if n == 0 else 0.24, token):
		return false
	game.begin_enemy_attack()
	_own_cue(unit, kind)
	var at := stage.field.enemy_center()
	if attacks.is_empty() and mates.is_empty():
		if stopped:
			stage.boss.jolt(0.05, 0.4)
		else:
			stage.boss.play_guard()
			AudioManager.play(&"glow", -4.0)
		if note != "":
			_note(unit, note, Color(1.0, 0.86, 0.60), -0.2)
		_flush_pending()
		if not await _play_loud(loud, token):
			return false
		return await _wait(0.55 if n == 0 else 0.40, token)
	if heavy:
		# 大技: 足元に力がたまる
		BattleRing3D.circle(stage.field.fx_layer, at, 2.8, Color(1.0, 0.42, 0.30), 0.9)
		AudioManager.play(&"battle_charge", -6.0)
	fx.enemy_windup(Color(1.0, 0.40, 0.28), heavy)
	stage.boss.play_attack(&"heavy" if heavy else &"attack")
	# 腕を振り上げきったら味方側の構図へ切り替え、当たる瞬間を見せる（間は Boss3D.play_attack の動きに合わせる）
	if not await _wait(0.52 if heavy else 0.26, token):
		return false
	stage.field.show_all_mates = not mates.is_empty()
	director.shot(&"HIT" if mates.is_empty() else &"PARTY_HIT", 0.0)
	AudioManager.play(&"battle_swing_heavy", -5.0)
	if not await _wait(0.29 if heavy else 0.23, token):
		return false
	var rounds := attacks.size()
	for m: int in mates:
		rounds = maxi(rounds, (mates[m] as Array).size())
	for i in rounds:   # 何人が狙われていても、同じ瞬間に受ける
		if i < attacks.size():
			_take_hit(attacks[i], heavy)
		for m: int in mates:
			if i < (mates[m] as Array).size():
				party.take_hit(mates[m][i], heavy)
		if not await _wait(0.16 if i < rounds - 1 else 0.42, token):
			return false
	for m in downs:
		party.down(m)
		if not await _wait(0.55, token):
			return false
	stage.field.show_all_mates = false
	if note != "":
		_number(stage.field.ally_center() + Vector3(0, 0.9, 0), note, 0.1, Color(0.86, 0.68, 1.0))
	if reflect > 0:
		director.shot(&"IMPACT", 0.0)
		_show_title("反撃", 0.6)
		var power := clampf(reflect / 30.0, 0.2, 1.0)
		stage.field.ally.play_battle(&"slash_a")
		fx.slash(&"slash_a", FX_COLOR[&"reflect"], power, false)
		AudioManager.play(&"battle_slash", -3.0)
		_land(&"reflect", reflect, power, false, 1.0, -1.0)
		if not await _wait(0.5, token):
			return false
	_flush_pending()
	return await _play_loud(loud, token)


## 固有の行動の合図を、敵の姿に送る。ミミックは、まねた役の絵柄を口のリールにそろえる。
func _own_cue(i: int, kind: StringName) -> void:
	var boss := stage.field.enemies[i]
	boss.cue(kind)
	if kind == &"mimic" and game.battle.last_role != &"":
		boss.roll_reels([game.battle.last_role, game.battle.last_role, game.battle.last_role])


## 敵の行動のうち、仲間に起きたこと。true なら、敵に起きたこととして続けて扱う。
func _mate_event(e: Dictionary, mates: Dictionary) -> bool:
	var m := int(e.member)
	match e.type:
		&"damage_player":
			if not mates.has(m):
				mates[m] = []
			(mates[m] as Array).append(e)
		&"reflect":   # 仲間の反撃は、波及と同じ見せ方で
			_pending.append({"type": &"damage_enemy", "unit": e.unit, "amount": e.amount, "symbol": &"reflect"})
		&"poisoned", &"jammed", &"player_status":
			var word: String = {&"poisoned": "毒", &"jammed": "回転 −%d" % int(e.get("amount", 0))}.get(e.type, "")
			if e.type == &"player_status":
				word = StatusSet.def(e.id).display_name
			_number(stage.field.member_center(m) + Vector3(0, 1.0, 0), word, -0.4, Color(0.86, 0.68, 1.0), 0.8)
		_: return true
	return false


## ターンの終わり: 敵と自分の状態異常、毒。
func _play_turn_end(events: Array, token: int) -> bool:
	if events.is_empty():
		return true
	director.shot(&"WIDE", 0.2)
	var loud: Array[Dictionary] = []
	stage.field.show_all_mates = party.on()
	for e: Dictionary in events:
		if e.type == &"member_down":
			party.down(int(e.member))
			if not await _wait(0.55, token):
				return false
			continue
		if e.type == &"revive":
			party.revive(e)
			continue
		if int(e.get("member", 0)) > 0 and (e.type == &"heal" or e.type == &"damage_player"):
			party.turn_end(e)
			continue
		match e.type:
			&"damage_enemy": _side_damage(int(e.unit), int(e.amount), StatusSet.def(e.source).color if StatusSet.IDS.has(e.get("source", &"")) else Color(0.8, 0.6, 1.0))
			&"heal":
				_player_hp = mini(_player_hp + int(e.amount), game.battle.player_max_hp)
				_number(stage.field.ally_center() + Vector3(0, 0.5, 0), "+%d" % e.amount, 0.4, Color(0.62, 1.0, 0.70))
				hud.show_player(_player_hp, _block)
			&"damage_player":
				_player_hp = maxi(_player_hp - int(e.amount), 0)
				var id: StringName = e.get("source", &"poison")
				var tint := StatusSet.def(id).color if StatusSet.IDS.has(id) else Color(0.55, 0.35, 0.80)
				stage.flash.flash(tint, FxSettings.flash_amount(0.22), 0.4)
				_number(stage.field.ally_center() + Vector3(0, 0.5, 0), "%s -%d" % [StatusSet.def(id).display_name if StatusSet.IDS.has(id) else "毒", e.amount], 0.4, tint.lightened(0.4))
				hud.show_player(_player_hp, _block)
			_:
				if EXTRAS.has(e.type):
					loud.append(e)
				continue
		if not await _wait(0.30, token):
			return false
	return await _play_loud(loud, token)


## 味方の前に障壁を立てる。
func _barrier(kind: StringName) -> void:
	barrier.place(stage.field.ally_center(), stage.field.enemy_center())
	barrier.play(kind)


func _take_hit(e: Dictionary, heavy: bool = false) -> void:
	var at := stage.field.ally_center()
	var amount := int(e.amount)
	var blocked := int(e.get("blocked", 0))
	_block = maxi(_block - blocked, 0)
	_player_hp = maxi(_player_hp - amount, 0)
	hud.show_player(_player_hp, _block)
	fx.take_hit(amount, blocked, heavy)
	reactions.on_hit(0, amount, blocked, _player_hp, game.battle.player_max_hp, heavy)
	_freeze(0.09 if heavy else 0.055)
	stage.camera.shake(clampf(0.35 + amount / 28.0, 0.35, 1.0), 0.3)
	if amount > 0:
		stage.field.ally.play_battle(&"blown" if heavy or amount >= 10 else &"guard")
		stage.flash.flash(Color(0.9, 0.25, 0.2), FxSettings.flash_amount(0.28), 0.3)
		AudioManager.play(&"battle_hurt", -2.0)
		_number(at + Vector3(0, 0.5, 0), "-%d" % amount, 0.7, Color(1.0, 0.46, 0.38))
		if blocked > 0:
			_barrier(&"partial")
			_number(at + Vector3(0.9, 0.1, 0), "%d 防いだ" % blocked, 0.2, Color(0.66, 0.86, 1.0))
	elif blocked > 0:
		_barrier(&"perfect")
		stage.field.ally.play_battle(&"guard")
		AudioManager.play(&"battle_block", -2.0)
		AudioManager.play(&"perfect")
		_number(at + Vector3(0, 0.5, 0), "ガード成功", 0.5, Color(0.70, 0.90, 1.0))


# ---------------------------------------------------------------- 登場

## 戦闘の始まり: 戦場で敵が降りてきてから、液晶を抜けて筐体の画面へ引く。
## rare: レア敵の乱入。筐体が先に異変を起こし、液晶の乱れに飛び込む。
func play_intro(done: Callable, rare: bool = false) -> void:
	_token += 1
	var token := _token
	active = true
	_set_fast(false)
	if rare:
		if not await _play_intrusion(token):
			return
	elif _boss_intro_wanted():
		if not await _play_boss_intro(token):
			return
		director.leave()
		while token == _token and director.view != BattleCameraDirector.View.SLOT:
			await get_tree().process_frame
		if token != _token:
			return
		active = false
		_set_fast(false)
		done.call()
		return
	else:
		director.jump_to_field(&"ENEMY")
	_warm_enemies()
	var names := PackedStringArray()
	for u in game.battle.units:
		stage.field.enemies[u.index].play_intro(1.1 + 0.18 * u.index)
		if not names.has(u.data.display_name):
			names.append(u.data.display_name)
	if rare:
		_cut_in = RareCutIn.create(game.battle.units[0].data)
		_layer.add_child(_cut_in)
		AudioManager.play(&"rare_appear")
		stage.camera.shake(0.8, 0.6)
		_end_hush(1.2)
	else:
		_show_title("・".join(names), 1.1)
	director.shot(&"WIDE", 1.5)
	if rare:
		reactions.say(&"rare", 0, 0.7)
	if not await _wait(2.3 if rare else stage.BATTLE_CONFIG.intro_hold, token):
		return
	director.leave()
	while token == _token and director.view != BattleCameraDirector.View.SLOT:
		await get_tree().process_frame
	if token != _token:
		return
	active = false
	_set_fast(false)
	done.call()


## 当たって光る縁の描画も、登場の間に用意しておく（見えない強さで 1 度だけ重ねる）。
func _warm_enemies() -> void:
	for u in game.battle.units:
		stage.field.enemies[u.index].flash(Color.BLACK, 0.0, 0.1)


func _boss_intro_wanted() -> bool:
	return FxSettings.boss_intro and FxSettings.battle_tempo != FxSettings.BattleTempo.MINIMAL and game.battle.units[0].data.tier == &"boss"


## ボスの登場: 暗い広間を足元から見上げ、降り立つ衝撃と一緒に名前と固有能力を出し、戦場全体へ引く。
func _play_boss_intro(token: int) -> bool:
	_focus(0)
	director.jump_to_field(&"BOSS")
	_warm_enemies()
	stage.field.set_dim(0.35, 0.01)
	var data := game.battle.units[0].data
	for u in game.battle.units:
		stage.field.enemies[u.index].play_intro(1.5 + 0.2 * u.index)
	AudioManager.play(&"battle_charge", -3.0)
	# 逆光で潰れないよう、手前の低い位置から照らす
	BattleVfx.light(stage.field.fx_layer, fx.enemy_foot() + fx.forward() * -3.2 + Vector3(-1.2, 1.6, 0), Color(1.0, 0.72, 0.48), 3.2, 11.0, 5.0)
	if not await _wait(1.0, token):
		return false
	var foot := fx.enemy_foot()
	BattleVfx.dust(stage.field.fx_layer, foot, 4.0, 44, Color(0.46, 0.42, 0.38), 1.4, 0.9)
	BattleVfx.debris(stage.field.fx_layer, foot + Vector3(0, 0.3, 0), Vector3.UP, 44, 9.0, 0.3, 1.3)
	BattleVfx.crack(stage.field.fx_layer, foot, 4.6, BREAK_COLOR, 2.4)
	BattleRing3D.shockwave(stage.field.fx_layer, foot, 6.0, BREAK_COLOR, 0.6)
	AudioManager.play(&"battle_smash", 0.0)
	stage.camera.shake(1.0, 0.7)
	_show_title(data.display_name if data.trait_name == "" else "%s\n%s" % [data.display_name, data.trait_name], 1.5, Color(1.0, 0.80, 0.56))
	if not await _wait(0.45, token):
		return false
	director.shot(&"BOSS_FACE", 0.8)
	if not await _wait(1.15, token):
		return false
	stage.field.set_dim(0.0, 0.7)
	director.shot(&"WIDE", 1.0)
	reactions.say(&"boss", 0, 0.25)
	return await _wait(1.0, token)


## 乱入の前ぶれ: BGM が途切れ、起動核がひとりでに鳴り、祭壇が不穏に明滅して、液晶が乱れる。
func _play_intrusion(token: int) -> bool:
	var engine := stage.cabinet.engine
	_hush = true
	AudioManager.pause_bgm(0.05)
	for e in stage.field.enemies:
		e.visible = false
	engine.surge_color = RareCutIn.TINT
	stage.lcd.hush = 0.55
	if not await _wait(0.45, token):
		return false
	AudioManager.play(&"rare_lever")
	stage.camera.shake(0.15, 0.3)
	for i in 6:
		engine.surge = 0.75 if i % 2 == 0 else 0.12
		stage.lcd.disturb = 0.35 + 0.13 * i
		stage.lcd.pulse(0.5 + 0.08 * i)
		if i == 3:
			for g: StringName in MagicCircuits3D.GROUPS:
				engine.circuits.pulse(g, 1.4)
		if not await _wait(0.17 - 0.012 * i, token):
			return false
	engine.surge = 1.0
	stage.lcd.disturb = 1.0
	AudioManager.play(&"fate_enter", -4.0)
	director.dive()
	while token == _token and not director.in_field():
		await get_tree().process_frame
	if token != _token:
		return false
	_end_grand(false)
	for u in game.battle.units:
		stage.field.enemies[u.index].visible = true
	return true


# ---------------------------------------------------------------- 道具

func _set_fast(on: bool) -> void:
	fast = on
	if on:
		_frozen = 0
	if not on:
		_special = false
	_apply_rate()


func _set_special(on: bool) -> void:
	_special = on
	_apply_rate()


## 演出の速さを決め、敵と味方の動きにも同じ速さを掛ける（当たる瞬間がずれないように）。
func _apply_rate() -> void:
	var config := stage.BATTLE_CONFIG
	var rates := config.tempo_special_rates if _special else config.tempo_rates
	director.rate = SKIP_RATE if fast else rates[FxSettings.battle_tempo] * (1.2 if FxSettings.skip_long_fx else 1.0)
	var motion := director.rate * config.speed if active else 1.0
	if _frozen > 0:
		motion = 0.0
	for e in stage.field.enemies:
		e.time_scale = motion
	stage.field.ally.time_scale = motion
	for m in stage.field.mates:
		m.time_scale = motion


func _end_hush(fade: float) -> void:
	if _hush:
		_hush = false
		AudioManager.restore_bgm(fade)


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
func _number(world: Vector3, text: String, power: float, color: Color, hold: float = 0.32) -> void:
	if stage.camera.is_position_behind(world):
		return
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", GameTheme.sans(true))
	l.add_theme_font_size_override("font_size", int((60.0 + 50.0 * clampf(power, -0.6, 3.0)) * FxSettings.damage_number_scale))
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
	tw.tween_interval(hold)
	tw.tween_property(l, "position:y", l.position.y - 70.0, 0.30)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.30)
	tw.tween_callback(l.queue_free)

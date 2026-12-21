extends Node
## 通常のゲーム画面: 3D スロット筐体で戦う1戦ぶん。
## SPACE レバーオン / J・K・L 停止 / R やり直し / F1 デバッグ表示 / F2 演出テストへ / F3 次ゲーム大当たり（デバッグ）
## デバッグ表示中: 1〜9・0 でカメラ状態の切り替え / F6 敵の攻撃演出 / F7 完全防御の演出 / F8 一部防御の演出

const FX_TEST_SCENE := "res://scenes/fx_test_3d.tscn"
const RULES := preload("res://data/game_rules.tres")
const RUSH_RULES := preload("res://data/rush_rules.tres")
const LOTTERY := preload("res://data/bonus_lottery.tres")
const ANNOUNCE := preload("res://data/announce_config.tres")

@onready var stage: SlotStage3D = $SlotStage

## 乱数の種。0 なら起動のたびに変わる。
@export var seed_value: int = 0
## 戦闘開始の登場演出を見せるか（入力の自動テストでは切る）。
@export var play_intro: bool = true

var game: SlotGame
var rng: RngService
var hud: BattleHud
var win_fx: WinFx
var barrier: BarrierOverlay
var equip_vfx: EquipVfx
var attack_fx: AttackFx3D

## 敵ターンなどの「順番に見せる」演出。レバーを引いたら打ち切る（入力を待たせない）。
var _seq: Tween
var _pending_sync := false
var _demo_attack := -1

var _debug: DebugPanel
var _flag_label: Label


func _ready() -> void:
	rng = RngService.new(seed_value)
	game = SlotGame.new(stage.cabinet.machine, RULES, rng, RUSH_RULES, LOTTERY, ANNOUNCE)
	stage.cabinet.game_slip = game.provide_slip
	stage.cabinet.lever_gate = game.can_play
	game.turn_resolved.connect(_on_turn_resolved)
	game.reel_graded.connect(_on_reel_graded)
	win_fx = WinFx.new()
	add_child(win_fx)
	win_fx.setup(stage)
	stage.cabinet.machine.lever_pulled.connect(_on_lever_pulled)
	stage.cabinet.machine.reel_stop_accepted.connect(_check_reach)

	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	hud = BattleHud.new()
	layer.add_child(hud)
	hud.restart_requested.connect(_restart)
	var hint := Label.new()
	hint.text = "SPACE：レバー　J / K / L：停止　R：やり直し　F1：デバッグ"
	hint.add_theme_font_size_override("font_size", 20)
	hint.add_theme_color_override("font_color", Color(1.0, 0.97, 0.88, 0.9))
	hint.add_theme_color_override("font_outline_color", Color(0.2, 0.14, 0.1, 0.9))
	hint.add_theme_constant_override("outline_size", 6)
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint.position += Vector2(-20, -14)
	layer.add_child(hint)
	_debug = DebugPanel.new()
	_debug.cabinet = stage.cabinet
	_debug.position = Vector2(20, 130)
	_debug.visible = false
	layer.add_child(_debug)
	_flag_label = Label.new()
	_flag_label.add_theme_font_size_override("font_size", 18)
	_flag_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_flag_label.add_theme_constant_override("outline_size", 5)
	_flag_label.position = Vector2(20, 100)
	_flag_label.visible = false
	layer.add_child(_flag_label)
	barrier = BarrierOverlay.new()
	layer.add_child(barrier)
	equip_vfx = EquipVfx.new()
	stage.add_child(equip_vfx)
	equip_vfx.setup(stage.cabinet)
	attack_fx = AttackFx3D.new()
	stage.add_child(attack_fx)
	attack_fx.target = stage.boss_position + Vector3(0.0, 2.6, 0.0)
	hud.sync(game.battle)
	if play_intro:
		_play_intro()


func _process(_delta: float) -> void:
	if _flag_label.visible:
		var snap := game.rush.hud_snapshot()
		var rush_text := "%s　継続率 %d%%　連 %d　ストック %d/%d　累計 %d　攻撃 ×%.1f　SW %s" % [snap.rush_name, snap.continue_bp / 100, snap.chain, snap.stock, snap.stock_max, snap.total_damage, snap.attack_percent / 100.0, "可" if snap.second_wind_available else "済"] if snap.active else "RUSH なし"
		_flag_label.text = "内部状態　ボーナス：%s　設定 %d　%s　シード：%d　（F3：次ゲームで赤7成立）　カメラ：%s（1〜0 で切替、F6 敵の攻撃、F7 完全防御、F8 一部防御）" % [
				String(game.bonus_flag) if game.bonus_flag != &"" else "なし", snap.setting, rush_text, rng.seed_value, BattleCameraController.state_name(stage.battle_camera.state)]
		_flag_label.text += "\n装備の見た目：%s（U 強化、I 系統、O 覚醒、P 攻撃の見た目）" % equip_vfx.describe()


func _input(event: InputEvent) -> void:
	# 操作の構図にいないときのクリックは、まず構図を戻すのに使う（画面上の位置が筐体と合わないため）。
	if event is InputEventMouseButton and event.pressed and not stage.battle_camera.is_player_view():
		if _seq:
			_seq.kill()
			_seq = null
		if _pending_sync:
			_pending_sync = false
			hud.sync(game.battle)
		if game.battle.outcome == Battle.Outcome.ONGOING:
			stage.battle_camera.go(BattleCameraController.State.PLAYER_SPIN, 0.0)
			get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_debug"):
		_debug.visible = not _debug.visible
		_flag_label.visible = _debug.visible
	elif event.is_action_pressed(&"toggle_fx_test"):
		AudioManager.stop_loop(&"reel_loop")
		get_tree().change_scene_to_file(FX_TEST_SCENE)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_R:
			_restart()
		elif event.physical_keycode == KEY_F3:
			game.force_jackpot = true
		elif _debug.visible:
			_debug_key(event.physical_keycode)


## デバッグ表示中だけ効く、演出の確認用のキー。結果には関与しない。
func _debug_key(code: Key) -> void:
	var states := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0]
	var index := states.find(code)
	if index >= 0:
		stage.battle_camera.go(index as BattleCameraController.State)
	elif code == KEY_F6:
		_play_enemy_turn([{"type": &"damage_player", "amount": 12, "blocked": 0, "self": false}], false)
	elif code == KEY_F7:
		_play_enemy_turn([{"type": &"damage_player", "amount": 0, "blocked": 12, "self": false}], false)
	elif code == KEY_F8:
		_play_enemy_turn([{"type": &"damage_player", "amount": 5, "blocked": 7, "self": false}], false)
	elif code == KEY_U:
		# 強化 +0 → +1 → +2 → +3
		equip_vfx.set_level((equip_vfx.level + 1) % 4)
	elif code == KEY_I:
		var ids := equip_vfx.element_ids()
		equip_vfx.set_element(ids[(ids.find(equip_vfx.element) + 1) % ids.size()])
	elif code == KEY_O:
		# なし → エンチャント覚醒 → 真覚醒
		equip_vfx.set_awaken(((equip_vfx.awaken + 1) % 3) as EquipVfx.Awaken)
	elif code == KEY_P:
		# 攻撃の見た目だけを試す（剣 → 雷 → 盾 → ハートの順に切り替わる）
		var symbols: Array[StringName] = [&"sword", &"bolt", &"shield", &"heart"]
		_demo_attack = (_demo_attack + 1) % symbols.size()
		stage.battle_camera.show_then_return(BattleCameraController.State.PLAYER_ATTACK, 0.8)
		attack_fx.play(symbols[_demo_attack], equip_vfx.element, 0.8)
	if code in [KEY_U, KEY_I, KEY_O]:
		demo_reel_upgrade()


## 確認用: いまの強化値と系統の色を、リールの石板へ 1 つおきに掛ける（絵柄ごとの強化データは未実装のため）。
func demo_reel_upgrade() -> void:
	var lv := 3 if equip_vfx.awaken != EquipVfx.Awaken.NONE else equip_vfx.level
	for view in stage.cabinet.reel_views:
		for i in view.strip.length():
			view.set_symbol_upgrade(i, lv if i % 2 == 0 else 0, equip_vfx.tint())


## 戦闘開始の登場演出。フィールド全体と敵の全身を見せてから、操作の構図へ移る。レバーを引けば飛ばせる。
func _play_intro() -> void:
	var cam := stage.battle_camera
	cam.go(BattleCameraController.State.BATTLE_INTRO, 0.0)
	stage.boss.play_intro(cam.config.intro_time * 0.75)
	_seq = create_tween().set_ignore_time_scale(true)
	_seq.tween_interval(cam.config.intro_time)
	_seq.tween_callback(func() -> void: cam.go(BattleCameraController.State.PLAYER_SPIN, 0.9))


func _on_lever_pulled(_t: int, _lock: int) -> void:
	# 目押しが始まる。順番に見せていた演出は打ち切り、カメラはすぐ操作の構図へ。
	if _seq:
		_seq.kill()
		_seq = null
	if _pending_sync:
		_pending_sync = false
		hud.sync(game.battle)
	stage.battle_camera.on_lever()
	win_fx.on_lever()


func _restart() -> void:
	if stage.cabinet.machine.state != SlotMachine.State.IDLE:
		return
	game.start_run()   # やり直し = 新しいラン（設定・フラグ・RUSH を初期化）
	if _seq:
		_seq.kill()
	_pending_sync = false
	stage.boss.reset_pose()
	stage.battle_camera.go(BattleCameraController.State.PLAYER_SPIN)
	hud.clear_log()
	stage.cabinet.line_overlay.clear()
	for v in stage.cabinet.reel_views:
		v.clear_highlights()
	hud.sync(game.battle)


func _on_reel_graded(reel: int, _slip: int, grade: String) -> void:
	var at := stage.camera.unproject_position(stage.cabinet.cell_position(reel, -1)) + Vector2(0, -70)
	hud.show_grade(at, grade)
	win_fx.on_grade(reel, grade)


## 2 本止まった時点で、大当たり絵柄が有効ライン上に 2 つ並んでいればテンパイ演出（見せ方だけ）。
func _check_reach(_reel: int, _info: Dictionary) -> void:
	var cab := stage.cabinet
	var stopped: Array[int] = []
	for r in cab.machine.reels.size():
		if cab.machine.reels[r].state != ReelModel.State.RUNNING:
			stopped.append(r)
	if stopped.size() != 2:
		return
	for line: Payline in cab.config.paylines:
		var hit := true
		for r in stopped:
			var target: int = cab.last_stop_info[r].get("target_index", -1)
			if target < 0 or cab.config.strips[r].symbol_at(target - line.rows[r]) != RULES.jackpot_symbol:
				hit = false
		if hit:
			win_fx.set_reach(true)
			return


## ここから下は見せ方だけ。ゲームの状態は SlotGame がすでに確定させている。
func _on_turn_resolved(result: Dictionary) -> void:
	var cab := stage.cabinet
	var wins: Array = result.wins
	if not wins.is_empty():
		var lines := []
		for w: Dictionary in wins:
			lines.append(w.line)
			var payline: Payline = cab.config.paylines[w.line]
			for r in cab.reel_views.size():
				cab.reel_views[r].set_symbol_glow(cab.strip_index_at(r, payline.rows[r]), 1.0)
		stage.director.play_lines(lines)
		cab.flash_gems(1.0)
	var tier := win_fx.on_result(result)
	var cam := stage.battle_camera
	var dealt := 0
	for e: Dictionary in result.player_events:
		if e.type == &"damage_enemy":
			dealt += e.amount
	if dealt > 0:
		stage.boss.play_hit(clampf(dealt / 40.0, 0.2, 1.0))
		# 攻撃の見た目は、成立役と筐体の系統で変える（ダメージは変えない）
		attack_fx.play(wins[0].symbol, equip_vfx.element, clampf(dealt / 40.0, 0.0, 1.0))
	# 攻撃の規模でカメラを変える。通常の当たりは固定のまま。
	var lead := 0.0
	if tier == WinFx.Tier.JACKPOT:
		cam.go(BattleCameraController.State.JACKPOT)
		lead = 2.2
	elif tier == WinFx.Tier.BIG and dealt > 0:
		cam.go(BattleCameraController.State.PLAYER_ATTACK)
		lead = cam.config.transition_time + cam.config.attack_hold
	hud.show_result(result, game.battle.turn)
	var outcome := game.battle.outcome
	var enemy_events: Array = result.enemy_events
	if outcome == Battle.Outcome.WIN:
		hud.sync(game.battle)
		stage.boss.play_down()
		cam.go(BattleCameraController.State.VICTORY, 0.8)
		return
	if enemy_events.is_empty():
		hud.sync(game.battle)
		if lead > 0.0:
			_seq = create_tween().set_ignore_time_scale(true)
			_seq.tween_interval(lead)
			_seq.tween_callback(func() -> void: cam.go(BattleCameraController.State.PLAYER_SPIN))
		return
	# 敵のターン: プレイヤー側の HP 表示は、攻撃が届く瞬間まで待たせる
	hud.sync(game.battle, true)
	_pending_sync = true
	_seq = create_tween().set_ignore_time_scale(true)
	_seq.tween_interval(maxf(lead, 0.35))
	_seq.tween_callback(func() -> void: _play_enemy_turn(enemy_events, outcome == Battle.Outcome.LOSE))


## 敵ターンの見せ方。敵を中心にした構図へ移り、攻撃（または防御）の動きを見せてから操作の構図へ戻る。
func _play_enemy_turn(events: Array, lost: bool) -> void:
	var cam := stage.battle_camera
	cam.go(BattleCameraController.State.ENEMY_ATTACK)
	var attack: Dictionary = {}
	for e: Dictionary in events:
		if e.type == &"damage_player":
			attack = e
	var impact := func() -> void:
		if not attack.is_empty():
			if attack.amount > 0:
				stage.flash.flash(Color(0.9, 0.25, 0.2), 0.3, 0.35)
				stage.camera.shake(clampf(0.3 + attack.amount / 30.0, 0.3, 0.9), 0.3)
				AudioManager.play(&"impact")
				if attack.blocked > 0:
					barrier.play(&"partial")
			elif attack.blocked > 0:
				barrier.play(&"perfect")
				AudioManager.play(&"glow")
				AudioManager.play(&"perfect")
		if _pending_sync:
			_pending_sync = false
			hud.sync(game.battle)
	if attack.is_empty():
		stage.boss.play_guard()
		AudioManager.play(&"glow", -4.0)
		impact.call()
	else:
		stage.boss.play_attack(&"heavy" if int(attack.amount) + int(attack.blocked) >= 14 else &"attack", impact)
	_seq = create_tween().set_ignore_time_scale(true)
	_seq.tween_interval(cam.config.transition_time + cam.config.enemy_hold)
	if lost:
		_seq.tween_callback(func() -> void: cam.go(BattleCameraController.State.DEFEAT, 0.9))
	else:
		_seq.tween_callback(func() -> void: cam.go(BattleCameraController.State.PLAYER_SPIN))

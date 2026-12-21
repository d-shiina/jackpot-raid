extends Node
## 通常のゲーム画面: 3D スロット筐体で戦う1戦ぶん。
## SPACE レバーオン / J・K・L 停止 / R やり直し / F1 デバッグ表示 / F2 演出テストへ / F3 次ゲーム大当たり（デバッグ）

const FX_TEST_SCENE := "res://scenes/fx_test_3d.tscn"
const RULES := preload("res://data/game_rules.tres")

@onready var stage: SlotStage3D = $SlotStage

## 乱数の種。0 なら起動のたびに変わる。
@export var seed_value: int = 0

var game: SlotGame
var rng: RngService
var hud: BattleHud
var win_fx: WinFx

var _debug: DebugPanel
var _flag_label: Label


func _ready() -> void:
	rng = RngService.new(seed_value)
	game = SlotGame.new(stage.cabinet.machine, RULES, rng)
	stage.cabinet.game_slip = game.provide_slip
	stage.cabinet.lever_gate = game.can_play
	game.turn_resolved.connect(_on_turn_resolved)
	game.reel_graded.connect(_on_reel_graded)
	win_fx = WinFx.new()
	add_child(win_fx)
	win_fx.setup(stage)
	stage.cabinet.machine.lever_pulled.connect(func(_t: int, _lock: int) -> void: win_fx.on_lever())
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
	hud.sync(game.battle)


func _process(_delta: float) -> void:
	if _flag_label.visible:
		_flag_label.text = "内部状態　大当たりフラグ：%s　シード：%d　（F3：次ゲームで成立）" % ["成立中" if game.jackpot_flag else "なし", rng.seed_value]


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


func _restart() -> void:
	if stage.cabinet.machine.state != SlotMachine.State.IDLE:
		return
	game.start_battle()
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
	win_fx.on_result(result)
	for e: Dictionary in result.enemy_events:
		if e.type == &"damage_player" and e.amount > 0:
			stage.flash.flash(Color(0.9, 0.25, 0.2), 0.22, 0.3)
			stage.camera.shake(clampf(0.2 + e.amount / 40.0, 0.2, 0.7), 0.25)
	hud.show_result(result, game.battle.turn)
	hud.sync(game.battle)

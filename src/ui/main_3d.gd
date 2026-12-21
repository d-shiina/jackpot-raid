extends Node
## 通常のゲーム画面: 3D スロット筐体で戦う1戦ぶん。
## SPACE レバーオン / J・K・L 停止 / R やり直し / F1 デバッグ表示 / F2 演出テストへ / F3 次ゲーム大当たり（デバッグ）

const FX_TEST_SCENE := "res://scenes/fx_test_3d.tscn"
const RULES := preload("res://data/game_rules.tres")
const RUSH_RULES := preload("res://data/rush_rules.tres")
const LOTTERY := preload("res://data/bonus_lottery.tres")
const ANNOUNCE := preload("res://data/announce_config.tres")

@onready var stage: SlotStage3D = $SlotStage

## 乱数の種。0 なら起動のたびに変わる。
@export var seed_value: int = 0

var game: SlotGame
var rng: RngService
var hud: BattleHud

var _debug: DebugPanel
var _flag_label: Label


func _ready() -> void:
	rng = RngService.new(seed_value)
	game = SlotGame.new(stage.cabinet.machine, RULES, rng, RUSH_RULES, LOTTERY, ANNOUNCE)
	stage.cabinet.game_slip = game.provide_slip
	stage.cabinet.lever_gate = game.can_play
	game.turn_resolved.connect(_on_turn_resolved)
	game.reel_graded.connect(_on_reel_graded)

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
		var snap := game.rush.hud_snapshot()
		var rush_text := "%s　継続率 %d%%　連 %d　ストック %d/%d　累計 %d　攻撃 ×%.1f　SW %s" % [snap.rush_name, snap.continue_bp / 100, snap.chain, snap.stock, snap.stock_max, snap.total_damage, snap.attack_percent / 100.0, "可" if snap.second_wind_available else "済"] if snap.active else "RUSH なし"
		_flag_label.text = "内部状態　ボーナス：%s　設定 %d　%s　シード：%d　（F3：次ゲームで赤7成立）" % [String(game.bonus_flag) if game.bonus_flag != &"" else "なし", snap.setting, rush_text, rng.seed_value]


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
	game.start_run()   # やり直し = 新しいラン（設定・フラグ・RUSH を初期化）
	hud.clear_log()
	stage.cabinet.line_overlay.clear()
	for v in stage.cabinet.reel_views:
		v.clear_highlights()
	hud.sync(game.battle)


func _on_reel_graded(reel: int, _slip: int, grade: String) -> void:
	var at := stage.camera.unproject_position(stage.cabinet.cell_position(reel, -1)) + Vector2(0, -70)
	hud.show_grade(at, grade)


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
	var dealt := 0
	for e: Dictionary in result.player_events:
		if e.type == &"damage_enemy":
			dealt += e.amount
	if dealt > 0:
		stage.director.play_damage(dealt)
		stage.camera.shake(clampf(0.15 + dealt / 80.0, 0.15, 0.9), 0.25)
	if result.jackpot:
		stage.flash.flash(Color(1.0, 0.92, 0.6), 0.7, 0.6)
		stage.director.play_sparks()
		AudioManager.play(&"impact")
	for e: Dictionary in result.enemy_events:
		if e.type == &"damage_player" and e.amount > 0:
			stage.flash.flash(Color(0.9, 0.25, 0.2), 0.22, 0.3)
	hud.show_result(result, game.battle.turn)
	hud.sync(game.battle)

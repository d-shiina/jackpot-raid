class_name AimPractice
extends Node
## 目押しの練習（タイトルの「目押しの練習」と、戦闘の外の設定メニューから）。
## 本番と同じ筐体（SlotStage3D）と SlotGame を使うので、速さ・判定・滑りは本番と同じ。
## 敵は動かず、回転の残りも減らず、報酬・セーブ・ランには何も残らない（1 回転ごとに戦闘を始め直す）。
## 記録は設定（速さ・判定の幅・入力の補正）ごとに分け、混ざらないようにする。docs/AIM_TUNING.md 6 章。

const MAIN_SCENE := "res://scenes/main_3d.tscn"
const RULES := preload("res://data/game_rules.tres")
const RUSH_RULES := preload("res://data/rush_rules.tres")
const LOTTERY := preload("res://data/bonus_lottery.tres")
const ANNOUNCE := preload("res://data/announce_config.tres")
## 連続 PERFECT の最高記録だけを、設定とは別のファイルに残す。
const RECORD_PATH := "user://aim_practice.cfg"
## 止まってから、次の回転を自動で始めるまでの間（秒）。結果を読む時間。
const AUTO_WAIT := 0.9

@onready var stage: SlotStage3D = $SlotStage

var game: SlotGame
var marking := SymbolMarking.new()
var marking_bar: MarkingBar
var view: AimPracticeView
var lab: ReelLabPanel
## 1 本だけ練習するときのリール。-1 なら 3 本。
var single := -1
## 次の回転を自動で始めるか。
var auto_spin := true
## 保存先（空なら保存しない。自動テスト用）。
var record_path := RECORD_PATH

var _books: Dictionary = {}
var _best: Dictionary = {}
var _win_fx: WinFx
var _grade_layer: Control
var _wait := 0.0
var _left := false


func _ready() -> void:
	PauseMenu.load_settings()
	var cab := stage.cabinet
	game = SlotGame.new(cab.machine, RULES, RngService.new(0), RUSH_RULES, LOTTERY, ANNOUNCE)
	game.auto_advance = false
	cab.game_slip = game.provide_slip
	cab.lever_gate = game.can_play
	cab.show_spins(RULES.spins_per_turn, FateShardRack3D.Why.TURN)
	stage.stock_panel.visible = false
	stage.forecast_panel.visible = false
	game.reel_aimed.connect(_on_reel_aimed)
	# 次の回転を始めたら、前の判定の札を片付ける（1 本だけの練習では、消える前に次の札が重なるため）
	cab.machine.lever_pulled.connect(func(_t: int, _lock: int) -> void:
		for c in _grade_layer.get_children():
			c.queue_free())
	_win_fx = WinFx.new()
	add_child(_win_fx)
	_win_fx.setup(stage)
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	marking_bar = MarkingBar.new()
	marking_bar.setup(marking, cab.marking_config, cab.symbol_atlas, cab.symbol_set)
	marking_bar.mode_source = func() -> MarkingBar.Mode: return MarkingBar.Mode.EDITABLE
	marking_bar.info_source = func(symbol: StringName) -> Dictionary: return SymbolMarkInfo.describe(game, cab.symbol_set, symbol)
	marking_bar.board_point = stage.marking_point
	layer.add_child(marking_bar)
	marking_bar.set_symbols(SymbolMarkInfo.available(cab.machine.config.strips, cab.symbol_set, RULES.blank_symbol))
	_grade_layer = Control.new()
	_grade_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_grade_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_grade_layer)
	view = AimPracticeView.new()
	view.practice = self
	layer.add_child(view)
	lab = ReelLabPanel.new()
	layer.add_child(lab)
	lab.setup(cab, RULES)
	_load_best()
	marking.follow_machine(cab.machine)
	marking.changed.connect(_on_marking_changed)
	FxSettings.changed.connect(_apply_settings)
	_apply_settings()
	marking.toggle(&"sword")
	AudioManager.set_bgm.call_deferred(&"bgm_battle", 1.0)


func _process(delta: float) -> void:
	var m := stage.cabinet.machine
	if game.phase == SlotGame.Phase.SPIN_RESULT:
		# 1 回転ごとに戦闘を始め直す。敵の番も RUSH も魔力も来ない。
		game.bonus_flag = &""
		game.start_battle()
		_wait = AUTO_WAIT
	if single >= 0 and m.state == SlotMachine.State.READY:
		for i in SlotMachine.REEL_COUNT:
			if i != single:
				m.stop_reel(i, stage.cabinet.seen_usec(), false)
	if auto_spin and m.state == SlotMachine.State.IDLE and game.can_play():
		_wait -= delta
		if _wait <= 0.0:
			stage.cabinet.pull_lever()


## ---- 設定 ----

## 速さはその場で変える（本番では次の回転から）。回っているリールも、いまの位置から続けて速さだけが変わる。
func _apply_settings() -> void:
	# 選んだ速さは筐体が受け取っている。練習では、それを回っているリールにもすぐ当てる
	stage.cabinet.machine.apply_base_speed(stage.cabinet.seen_usec())
	game.aim_offset_usec = FxSettings.input_offset_ms * 1000
	game.aim_relaxed = FxSettings.aim_relaxed
	_sync_guide()
	view.refresh()


func _sync_guide() -> void:
	var guide := stage.cabinet.aim_guide
	guide.visible = FxSettings.aim_guide
	var w: int = RULES.aim_windows(game.aim_target == &"", game.aim_relaxed)[0]
	guide.build(stage.cabinet.reel_views, w, w)


func set_speed_mode(i: int) -> void:
	FxSettings.reel_speed_mode = i
	view.rebuild_options()


## 1 本だけ（0〜2）か、3 本続けて（-1）か。回っている回転の途中でも替えられる。
func set_single(reel: int) -> void:
	single = reel
	var on := [1.0, 1.0, 1.0]
	if reel >= 0:
		on = [0.35, 0.35, 0.35]
		on[reel] = 1.0
	stage.cabinet.set_lamps(on[0], on[1], on[2])
	view.refresh()


func _on_marking_changed() -> void:
	stage.cabinet.apply_marking(marking, game.rules)
	game.aim_target = marking.basis
	_sync_guide()
	view.refresh()


## ---- 記録 ----

func _key() -> Array:
	return [FxSettings.reel_speed_mode, FxSettings.aim_relaxed, FxSettings.input_offset_ms]


## いまの設定の記録。
func stats() -> AimStats:
	var k := _key()
	if not _books.has(k):
		_books[k] = AimStats.new()
	return _books[k]


## 速さ mode の記録（判定の幅と補正はいまの設定のもの）。まだ無ければ null。
func stats_of(mode: int) -> AimStats:
	return _books.get([mode, FxSettings.aim_relaxed, FxSettings.input_offset_ms])


## いまの速さと判定の幅での、連続 PERFECT の最高記録（前に遊んだぶんも含む）。
func best_streak() -> int:
	return int(_best.get(_best_key(), 0))


func _best_key() -> String:
	return "speed%d%s" % [SlotConfig.SPEED_MODES[FxSettings.reel_speed_mode], "_relaxed" if FxSettings.aim_relaxed else ""]


func clear_stats() -> void:
	_books.erase(_key())
	view.refresh()


func apply_suggestion() -> void:
	FxSettings.input_offset_ms = stats().suggested_offset_ms(FxSettings.input_offset_ms)
	view.rebuild_options()


func _on_reel_aimed(aim: Dictionary) -> void:
	if not aim.manual:
		return
	var s := stats()
	s.add(aim)
	# 記録に残すのは、刻印を狙ったときだけ
	if aim.aim_symbol != &"" and s.streak > best_streak():
		_best[_best_key()] = s.streak
	var reel: int = aim.reel
	var at := stage.camera.unproject_position(stage.cabinet.window_top(reel)) + Vector2(0, -26)
	BattleHud.show_grade_on(_grade_layer, at, aim.grade_name, AimFeedback.describe(aim), FxSettings.aim_detail)
	_win_fx.on_grade(reel, aim.grade_name)
	if int(aim.grade) == 0:
		stage.cabinet.perfect(reel)
	view.refresh()


func _load_best() -> void:
	var cfg := ConfigFile.new()
	if record_path == "" or cfg.load(record_path) != OK or not cfg.has_section("best_streak"):
		return
	for k in cfg.get_section_keys("best_streak"):
		_best[k] = int(cfg.get_value("best_streak", k, 0))


## ---- 操作 ----

func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var code := (event as InputEventKey).physical_keycode
	if code == KEY_ESCAPE:
		leave()
	elif code >= KEY_1 and code < KEY_1 + SlotConfig.SPEED_MODES.size():
		set_speed_mode(code - KEY_1)
	elif code == KEY_F8:
		lab.toggle()
	elif code == KEY_R:
		clear_stats()
	else:
		return
	get_viewport().set_input_as_handled()


## 設定と最高記録を残して、タイトルへ戻る。
func leave() -> void:
	if _left:
		return
	_left = true
	PauseMenu.save_settings()
	if record_path != "" and not _best.is_empty():
		var cfg := ConfigFile.new()
		for k: String in _best:
			cfg.set_value("best_streak", k, _best[k])
		cfg.save(record_path)
	AudioManager.stop_reel_spin()
	get_tree().change_scene_to_file(MAIN_SCENE)

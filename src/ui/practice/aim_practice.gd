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
const LAB_PATH := "user://aim_lab.csv"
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

## 回転の速さ（%、検証用）。
var slow_percent := 100
var aim_assist: AimAssist
## 検証のページを開いた状態で始めるか（デバッグルームから）。
static var open_lab := false

var _spin := 0
var _lever_at := 0
var _watch_from := -1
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
	# リールの長さは 1 周の時間を決める。本番と同じ間合いで練習できるように、主人公の初期リールを使う
	game.set_character(CharacterKit.load_id(&"explorer"))
	game.start_run()
	cab.config = cab.machine.config
	for r in cab.reel_views.size():
		cab.reel_views[r].strip = cab.config.strips[r]
		cab.reel_views[r].rebuild_strip()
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
	cab.machine.lever_pulled.connect(func(t: int, _lock: int) -> void:
		_win_fx.on_lever()
		_spin += 1
		_lever_at = t
		_watch_from = -1
		_sync_guide())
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
	aim_assist = AimAssist.new()
	cab.add_child(aim_assist)
	aim_assist.setup(cab, func(reel: int) -> Array[StringName]: return marking.glow_for(reel, RULES))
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
		_apply_slow()
		_wait = AUTO_WAIT
	if m.state == SlotMachine.State.READY and _watch_from < 0:
		_watch_from = stage.cabinet.seen_usec()
	if single >= 0 and m.state == SlotMachine.State.READY:
		for i in SlotMachine.REEL_COUNT:
			if i != single:
				m.stop_reel(i, stage.cabinet.seen_usec(), false)
	if auto_spin and m.state == SlotMachine.State.IDLE and game.can_play():
		_wait -= delta
		if _wait <= 0.0:
			stage.cabinet.pull_lever()


## 回転の速さ（%）。ゆっくり回して見え方を確かめる。回っているリールもすぐに変わる。
func set_slow(percent: int) -> void:
	slow_percent = percent
	_apply_slow()
	view.refresh()


func _apply_slow() -> void:
	var m := stage.cabinet.machine
	m.next_speed_percent = PackedInt32Array([slow_percent, slow_percent, slow_percent])
	for r in SlotMachine.REEL_COUNT:
		m.set_reel_speed_percent(r, stage.cabinet.seen_usec(), slow_percent)


## ---- 設定 ----

## 速さはその場で変える（本番では次の回転から）。回っているリールも、いまの位置から続けて速さだけが変わる。
func _apply_settings() -> void:
	# 選んだ速さは筐体が受け取っている。練習では、それを回っているリールにもすぐ当てる
	stage.cabinet.machine.apply_base_speed(stage.cabinet.seen_usec())
	game.aim_offset_usec = FxSettings.input_offset_ms * 1000
	game.aim_window_percent = FxSettings.aim_window_percent
	game.aim_chain = FxSettings.aim_chain
	_sync_guide()
	view.refresh()


func _sync_guide() -> void:
	var guide := stage.cabinet.aim_guide
	guide.visible = FxSettings.aim_guide
	var w: int = RULES.aim_windows(game.aim_target == &"", game.aim_percent_now())[0]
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

## 結果か見え方が変わる設定の組。これごとに記録を分ける。
func _key() -> Array:
	var cue := FxSettings.aim_cue
	return [FxSettings.reel_speed_mode, FxSettings.aim_window_percent, FxSettings.aim_chain, FxSettings.input_offset_ms, slow_percent,
		FxSettings.aim_visual, cue, FxSettings.aim_cue_lead_ms if cue == FxSettings.AimCue.SINGLE else 0]


## いまの設定の記録。
func stats() -> AimStats:
	var k := _key()
	if not _books.has(k):
		_books[k] = AimStats.new()
	return _books[k]


## 速さ mode の記録（ほかはいまの設定のもの）。まだ無ければ null。
func stats_of(mode: int) -> AimStats:
	var k := _key()
	k[0] = mode
	return _books.get(k)


## 比較用の組み合わせ A〜E の記録（速さと補正はいまの設定のもの）。まだ無ければ null。
func stats_of_preset(i: int) -> AimStats:
	var k := _key()
	k[1] = FxSettings.AIM_PRESET_WIDTH if i == 4 else 100
	k[2] = false
	k[5] = i in [1, 3, 4]
	k[6] = FxSettings.AimCue.APPROACH if i >= 2 else FxSettings.AimCue.OFF
	k[7] = 0
	return _books.get(k)


## 設定ごとの集計を CSV（タブ区切り）にして、クリップボードと user://aim_lab.csv へ出す。
func export_stats() -> String:
	var rows := PackedStringArray(["速さ\t幅%\t連続で広げる\t補正ms\t回転%\t視覚\t予兆音\t先行ms\t停止数\tPERFECT%\tALL PERFECT%\tEARLY%\tLATE%\t平均のずれms\t標準偏差ms\t見送った周\t操作の秒/回転"])
	for k: Array in _books:
		var list: Array[Dictionary] = _books[k].records
		if list.is_empty():
			continue
		var n := float(list.size())
		var side := AimStats.missed_sides(list)
		var all := AimStats.all_perfect(list)
		rows.append("\t".join(PackedStringArray([str(SlotConfig.SPEED_MODES[k[0]]), str(k[1]), str(int(k[2])), str(k[3]), str(k[4]), str(int(k[5])), FxSettings.AIM_CUE_NAMES[k[6]], str(k[7]), str(list.size()),
			"%.1f" % (AimStats.grades(list)[0] * 100.0 / n), "%.1f" % (all[0] * 100.0 / all[1]) if all[1] > 0 else "", "%.1f" % (side[0] * 100.0 / n), "%.1f" % (side[1] * 100.0 / n),
			"%.1f" % (AimStats.mean_abs_usec(list) / 1000.0), "%.1f" % (AimStats.sd_usec(list) / 1000.0), "%.2f" % AimStats.mean_of(list, "laps"), "%.2f" % (AimStats.mean_of(list, "spin_usec") / 1e6)])))
	var text := "\n".join(rows)
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(text)
	if record_path != "":
		var f := FileAccess.open(LAB_PATH, FileAccess.WRITE)
		if f:
			f.store_string(text + "\n")
	return text


## いまの速さと判定の幅での、連続 PERFECT の最高記録（前に遊んだぶんも含む）。
func best_streak() -> int:
	return int(_best.get(_best_key(), 0))


func _best_key() -> String:
	var width := ""
	if FxSettings.aim_window_percent != 100:   # 1.5 倍は、以前の「緩和案」の記録を引き継ぐ
		width = "_relaxed" if FxSettings.aim_window_percent == 150 else "_w%d" % FxSettings.aim_window_percent
	return "speed%d%s%s%s" % [SlotConfig.SPEED_MODES[FxSettings.reel_speed_mode], width, "_chain" if FxSettings.aim_chain else "", "" if slow_percent == 100 else "_slow%d" % slow_percent]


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
	var cab := stage.cabinet
	var at_usec := maxi(cab.seen_usec(), _watch_from)
	var last := single >= 0 or not range(SlotMachine.REEL_COUNT).any(func(i: int) -> bool: return i != int(aim.reel) and cab.machine.can_stop(i, at_usec))
	aim["spin"] = _spin
	# 見送った周: この 1 本に取りかかってから止めるまで
	aim["laps"] = (at_usec - _watch_from) / 1e6 * int(aim.cruise_speed) / (cab.machine.config.strips[aim.reel].length() * ReelModel.MK)
	aim["spin_usec"] = at_usec - _lever_at if last else -1
	_watch_from = at_usec
	s.add(aim)
	# 記録に残すのは、刻印を狙ったときだけ
	if aim.aim_symbol != &"" and s.streak > best_streak():
		_best[_best_key()] = s.streak
	var reel: int = aim.reel
	var at := stage.camera.unproject_position(stage.cabinet.window_top(reel)) + Vector2(0, -26)
	BattleHud.show_grade_on(_grade_layer, at, aim.grade_name, AimFeedback.describe(aim), true)
	_win_fx.on_grade(reel, aim.grade_name)
	if int(aim.grade) == 0:
		stage.cabinet.perfect(reel)
	if game.aim_chain:
		_sync_guide()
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

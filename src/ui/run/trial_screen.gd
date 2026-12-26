class_name TrialScreen
extends Control
## 目押しの試練（マップの「試練」のマス）。いまのリールを数回転だけ回し、止めた評価と、狙った絵柄がそろったかの点数（RunRules.trial_points・trial_line_points）で報酬が決まる。
## 回すのは TrialPlay（本番と同じ速さ・判定・引き込みの、別の SlotGame）で、本番のストックや抽選には触れない。
## 数えるのと報酬は RunState（record_trial_spin）。ここは見せて、評価を渡すだけ。

signal leave_requested
signal settings_requested
## 回り始めた（true）、止まりきった・閉じた（false）。
signal spinning(on: bool)

const STOPS: Array[StringName] = [&"stop_left", &"stop_center", &"stop_right"]
const SYMBOLS := preload("res://data/symbol_set.tres")

var run: RunState
var trial: TrialPlay
var marking := SymbolMarking.new()
## 真を返す間は入力を受けない（設定メニューが上に出ているとき）。
var blocked := Callable()

var _reels: TrialReels
var _hud: GameHUD
var _aim: VBoxContainer
var _pips: Control
var _tiers: VBoxContainer
var _result: Label
var _button: FantasyButton
var _view: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var veil := ColorRect.new()
	veil.color = Color(GameTheme.BG, 0.72)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud = GameHUD.new()
	add_child(_hud)
	var left := OrnamentPanel.make(&"chip", Vector2(24, 20))
	add_child(left)
	left.position = Vector2(48, 200)
	left.custom_minimum_size = Vector2(372, 0)
	var lc := VBoxContainer.new()
	lc.add_theme_constant_override("separation", 16)
	left.add_child(lc)
	_aim = VBoxContainer.new()
	_aim.add_theme_constant_override("separation", 10)
	lc.add_child(_aim)
	lc.add_child(GameTheme.label("止めた結果", &"body", GameTheme.GOLD))
	_pips = Control.new()
	_pips.custom_minimum_size = Vector2(320, 150)
	_pips.draw.connect(_draw_pips)
	lc.add_child(_pips)
	_reels = TrialReels.new()
	add_child(_reels)
	_reels.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_reels.offset_left = 460
	_reels.offset_right = -460
	_reels.offset_top = 170
	_reels.offset_bottom = -170
	_reels.stop_pressed.connect(press_stop)
	var right := OrnamentPanel.make(&"chip", Vector2(24, 20))
	add_child(right)
	right.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	right.offset_left = -420
	right.offset_right = -48
	right.offset_top = 200
	_tiers = VBoxContainer.new()
	_tiers.add_theme_constant_override("separation", 14)
	right.add_child(_tiers)
	var foot := VBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_theme_constant_override("separation", 12)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(foot)
	foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	foot.offset_top = -170
	foot.offset_bottom = -36
	_result = GameTheme.label("", &"heading", GameTheme.GOOD)
	_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foot.add_child(_result)
	_button = FantasyButton.make("", press_main, true)
	_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_button.focus_mode = Control.FOCUS_NONE
	foot.add_child(_button)


## 開く。もう開いていれば、読み直すだけ（回転の途中のリールはそのまま）。
func open(p_run: RunState, game: SlotGame) -> void:
	if trial == null or run != p_run:
		run = p_run
		trial = TrialPlay.create(game, game.build, randi())
		marking = SymbolMarking.new()
		marking.follow_machine(trial.machine)
		trial.game.reel_aimed.connect(_reels.on_aimed)
		trial.game.turn_resolved.connect(_on_result)
		_reels.setup(trial, marking)
		visible = true
	_refresh()


func close() -> void:
	if trial != null and trial.is_spinning():
		AudioManager.stop_reel_spin()
	visible = false
	if trial != null:
		spinning.emit(false)
	trial = null


func _refresh() -> void:
	_view = run.trial_view()
	_hud.set_title("目押しの試練", "第 %d 幕　　%d 回転で点を集める。狙った絵柄がそろうと %d 点、PERFECT で止めると %d 点、GREAT・GOOD は %d 点" % [run.act, _view.spins, run.rules.trial_line_points, run.rules.trial_points[0], run.rules.trial_points[2]])
	_hud.set_stats(run.hp, run.max_hp, run.gold)
	if not trial.is_spinning():
		_aim_next()
	for c in _tiers.get_children():
		_tiers.remove_child(c)
		c.queue_free()
	_tiers.add_child(GameTheme.label("%d 点" % _view.points, &"title", GameTheme.HILITE))
	var tiers: Array = _view.tiers
	var best := -1
	for i in tiers.size():
		best = i if tiers[i].reached else best
	for i in range(tiers.size() - 1, -1, -1):
		var ink := GameTheme.HILITE if i == best else GameTheme.SUB
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 0)
		row.add_child(GameTheme.label("%s%d 点以上" % ["▶ " if i == best else "", tiers[i].need] if i > 0 else ("▶ " if best == 0 else "") + "参加賞", &"note", ink))
		row.add_child(GameTheme.label(tiers[i].text, &"body", GameTheme.TEXT if i == best else GameTheme.SUB))
		_tiers.add_child(row)
	_result.text = str(_view.result_text)
	_button.text = "先へ進む（Enter）" if _view.done else "回す（SPACE）"
	_button.disabled = trial.is_spinning()
	_pips.queue_redraw()


## 次の回転で狙う絵柄を示し、リールの中で刻印する。
func _aim_next() -> void:
	for c in _aim.get_children():
		_aim.remove_child(c)
		c.queue_free()
	if _view.done:
		_aim.add_child(GameTheme.label("試練は終わった", &"heading", GameTheme.HILITE))
		return
	var s: StringName = _view.symbol
	_aim.add_child(GameTheme.label("%d 回転目　　この絵柄を狙え" % (_view.spin + 1), &"body", GameTheme.GOLD))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 18)
	_aim.add_child(line)
	var d := trial.game.build.catalog.get_symbol(s)
	line.add_child(SymbolThumb.rect(d.texture, 104.0))
	line.add_child(GameTheme.label(d.display_name, &"title", GameTheme.HILITE))
	marking.clear()
	marking.toggle(s)
	trial.game.aim_target = marking.basis


## 回転 × リールの評価。大きい丸が PERFECT、中くらいの丸が GREAT と GOOD、点が MISS。右の数字は、狙った絵柄がそろった回転の点。
func _draw_pips() -> void:
	var done: Array = _view.get("grades", [])
	var font := GameTheme.sans(true)
	for spin in int(_view.get("spins", 0)):
		var y := 24.0 + 50.0 * spin
		_pips.draw_string(font, Vector2(0, y + 7), "%d 回転目" % (spin + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, GameTheme.SUB)
		if spin < done.size() and _view.lined[spin]:
			_pips.draw_string(font, Vector2(288, y + 8), "+%d" % run.rules.trial_line_points, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, GameTheme.HILITE)
		for r in 3:
			var at := Vector2(150.0 + 58.0 * r, y)
			if spin < done.size():
				match int(done[spin][r]):
					0: _pips.draw_circle(at, 16.0, GameTheme.HILITE)
					1, 2: _pips.draw_circle(at, 10.0, GameTheme.GOLD)
					_: _pips.draw_circle(at, 4.0, GameTheme.SUB)
			_pips.draw_arc(at, 17.0, 0.0, TAU, 40, GameTheme.GOLD, 2.0, true)


## 回す。終わっていれば先へ進む。
func press_main() -> void:
	if trial == null:
		return
	if _view.done:
		if not trial.is_spinning():
			AudioManager.play(&"ui_select")
			leave_requested.emit()
	else:
		press_lever()


func press_lever() -> bool:
	if trial == null or _view.done or trial.is_spinning():
		return false
	# 1 回転ごとに始め直す。前の回転の成立や RUSH を次へ持ち込まない
	trial.game.bonus_flag = &""
	trial.reset()
	if not trial.lever(Time.get_ticks_usec()):
		return false
	AudioManager.play(&"lever")
	_reels.on_lever()
	_button.disabled = true
	spinning.emit(true)
	return true


func press_stop(reel: int) -> bool:
	if trial == null or not trial.stop(reel, _reels.seen_usec):
		return false
	AudioManager.play(&"button")
	return true


func _process(_delta: float) -> void:
	if trial != null and visible:
		trial.advance(Time.get_ticks_usec())


func _on_result(r: Dictionary) -> void:
	_reels.on_result(r)
	AudioManager.play(&"reel_stop")
	var grades: Array = r.reel_grades
	if grades.has(0):
		AudioManager.play(&"win_normal")
	# リールが止まりきってから数える（この合図は止まる処理の途中で来る）
	_count.call_deferred(grades.duplicate(), trial.lined_up(_view.symbol))


func _count(grades: Array, lined: bool) -> void:
	if trial != null:
		spinning.emit(false)
		run.record_trial_spin(grades, lined)


## 本番の筐体やほかの画面より先に受け取り、表示中はすべて止める。
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or trial == null or (blocked.is_valid() and blocked.call()) or not (event is InputEventKey or event is InputEventJoypadButton):
		return
	get_viewport().set_input_as_handled()
	if not event.is_pressed() or event.is_echo():
		return
	for i in 3:
		if event.is_action_pressed(STOPS[i]):
			press_stop(i)
			return
	if event.is_action_pressed(&"lever_on"):
		press_main()
	elif event is InputEventKey:
		match (event as InputEventKey).physical_keycode:
			KEY_ENTER, KEY_KP_ENTER:
				if _view.done:
					press_main()
			KEY_ESCAPE:
				if not trial.is_spinning():
					settings_requested.emit()

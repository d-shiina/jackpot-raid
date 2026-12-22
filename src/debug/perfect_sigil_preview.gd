class_name PerfectSigilPreview
extends Node
## PERFECT 魔法陣のプレビュー画面。F5 で開き、F5 か Esc でゲームへ戻る。
## 本編の戦闘画面をそのまま動かし、SigilDemo が本物の回転を自動で打つ。自分で J・K・L を押してもよい。
## 停止の間隔、演出だけの速さ、層ごとの表示・回転・明るさ、音ごとの音量を試せる（保存はしない。決めた値はシーンへ書く）。

const MAIN_SCENE := "res://scenes/main_3d.tscn"

var main: Node

var _status: Label
var _loop := false
var _last_case := 3


func _ready() -> void:
	main = (load(MAIN_SCENE) as PackedScene).instantiate()
	main.run_enabled = false
	main.play_intro = false
	add_child(main)
	main.sigil_demo.case_finished.connect(_on_case_finished)
	_build_ui()


## index は 1〜7。前の演出と戦闘を片付け、同じ状態から始める。
func play(index: int) -> void:
	_last_case = index
	# 回っている途中なら、残りを止めてから
	for i in SlotMachine.REEL_COUNT:
		if main.stage.cabinet.machine.is_reel_spinning(i):
			main.stage.cabinet.press_stop(i)
	for i in 240:
		if main.stage.cabinet.machine.state == SlotMachine.State.IDLE:
			break
		await get_tree().process_frame
	main._restart()
	if main.sigil_demo.play(index):
		_status.text = "再生中：%s" % SigilDemo.CASES[index - 1][0]


func _on_case_finished(index: int) -> void:
	if index <= 2 and not main.sigil_demo.finish_open:
		_status.text = "残りのリールは回したまま。J・K・L で続きを止められます"
	if _loop:
		await get_tree().create_timer(3.0, true, false, true).timeout
		if _loop and _last_case == index and main.sigil_demo.current == 0:
			play(index)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var code: Key = event.physical_keycode
		if code == KEY_F5 or code == KEY_ESCAPE:
			AudioManager.stop_reel_spin()
			get_viewport().set_input_as_handled()
			get_tree().change_scene_to_file(MAIN_SCENE)
		elif code >= KEY_1 and code <= KEY_7:
			get_viewport().set_input_as_handled()
			play(code - KEY_0)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "PreviewUI"
	layer.layer = 30
	add_child(layer)
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	panel.offset_left = -430.0
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.047, 0.098, 0.125, 0.92)
	back.set_content_margin_all(14.0)
	panel.add_theme_stylebox_override("panel", back)
	layer.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	_label(box, "PERFECT 魔法陣　プレビュー（F5・Esc で戻る）")
	_status = _label(box, "1〜7 のキーか、下のボタンで再生")
	for i in SigilDemo.CASES.size():
		var b := Button.new()
		b.text = "%d　%s" % [i + 1, SigilDemo.CASES[i][0]]
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(play.bind(i + 1))
		box.add_child(b)
	var sigil: PerfectSigil = main.sigil
	_check(box, "くり返す", false, func(on: bool) -> void: _loop = on)
	_check(box, "フラッシュを軽減", FxSettings.reduce_flashing, func(on: bool) -> void: FxSettings.reduce_flashing = on)
	_check(box, "長い演出を短く", FxSettings.skip_long_fx, func(on: bool) -> void: FxSettings.skip_long_fx = on)
	_slider(box, "停止の間隔（秒）", 0.0, 3.0, main.sigil_demo.gap, func(v: float) -> void: main.sigil_demo.gap = v)
	_slider(box, "演出の速さ", 0.1, 1.0, sigil.rate, func(v: float) -> void: sigil.rate = v)
	_label(box, "音（dB）")
	for p in sigil.get_node("Audio").get_children():
		var key := String(p.name)
		_slider(box, key, -40.0, 6.0, sigil.sound_level(key), func(v: float) -> void: sigil.set_sound_level(key, v))
	_label(box, "層（表示・回転・明るさ）")
	for l in sigil.layers():
		_check(box, l.name, true, func(on: bool) -> void: l.layers = 1 if on else 0)
		_slider(box, "　回転", -1.5, 1.5, l.spin_speed, func(v: float) -> void: l.spin_speed = v)
		if l.name != "Frame":
			_slider(box, "　明るさ", 0.0, 2.5, l.energy, func(v: float) -> void: l.energy = v)
	_label(box, "粒")
	for p in sigil.get_node("Particles").get_children():
		_check(box, p.name, true, func(on: bool) -> void: (p as GPUParticles3D).layers = 1 if on else 0)


func _label(box: Container, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(l)
	return l


func _check(box: Container, text: String, on: bool, action: Callable) -> void:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = on
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(action)
	box.add_child(c)


func _slider(box: Container, text: String, low: float, high: float, value: float, action: Callable) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.custom_minimum_size.x = 150.0
	l.text = text
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = low
	s.max_value = high
	s.step = 0.01
	s.value = value
	s.focus_mode = Control.FOCUS_NONE
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(s)
	var n := Label.new()
	n.custom_minimum_size.x = 56.0
	n.text = "%.2f" % value
	row.add_child(n)
	s.value_changed.connect(func(v: float) -> void:
		n.text = "%.2f" % v
		action.call(v))
	box.add_child(row)

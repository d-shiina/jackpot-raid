class_name EscapePanel
extends Control
## 近くで見る窓（石碑・メモ・壁画・文字盤）と、クリアの画面。中身を並べて、決定と取り消しを知らせるだけ。

signal closed
signal submitted

var wheels: EscapeWheels

var _box: VBoxContainer
var _button: FantasyButton
var _done := false


static func make(title: String) -> EscapePanel:
	var p := EscapePanel.new()
	p._build(title)
	return p


func _build(title: String) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.04, 0.06, 0.55)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := OrnamentPanel.make(&"panel", Vector2(48, 36))
	center.add_child(frame)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 22)
	frame.add_child(_box)
	_add_label(title, &"heading", GameTheme.HILITE)


## 読むだけの文。
func add_text(text: String, kind: StringName = &"body") -> void:
	var l := _add_label(text, kind)
	l.add_theme_constant_override("line_spacing", 12)


func add_mural() -> void:
	var m := EscapeMural.new()
	m.custom_minimum_size = Vector2(1080, 640)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(m)


func add_wheels(w: EscapeWheels) -> void:
	wheels = w
	var row := CenterContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(w)
	_box.add_child(row)


## 下のボタン。submit を渡すと決定のボタンになり、左に「やめる」が付く。
func add_buttons(ok: String, submit: bool) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	_box.add_child(row)
	if submit:
		var back := FantasyButton.make("やめる", close)
		row.add_child(back)
		back.focus_mode = Control.FOCUS_NONE
	_button = FantasyButton.make(ok, confirm, true)
	row.add_child(_button)
	# 操作は EscapeRoom がまとめて受けるので、ボタンには焦点を渡さない
	_button.focus_mode = Control.FOCUS_NONE
	_submit = submit

var _submit := false


func confirm() -> void:
	if _done:
		return
	if _submit:
		submitted.emit()
	else:
		close()


func close() -> void:
	if _done:
		return
	_done = true
	AudioManager.play(&"ui_cancel")
	closed.emit()
	queue_free()


## 正解。音は呼ぶ側で鳴らす。
func finish() -> void:
	_done = true
	var tw := create_tween()
	tw.tween_interval(0.35)
	tw.tween_property(self, "modulate:a", 0.0, 0.2)
	tw.tween_callback(queue_free)


## 方向の操作。
func press(dir: Vector2i) -> void:
	if wheels == null or _done:
		return
	if dir.x != 0:
		wheels.select(wheels.selected + dir.x)
	elif dir.y != 0:
		wheels.turn(wheels.selected, dir.y)


func _add_label(text: String, kind: StringName, color: Color = GameTheme.TEXT) -> Label:
	var l := GameTheme.label(text, kind, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(l)
	return l

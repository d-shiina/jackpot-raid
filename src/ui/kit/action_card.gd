class_name ActionCard
extends Control
## アイコン付きの選択カード（野営地のアクション、報酬のカードなど。ItemCard の土台）。
## カードそのものがボタン: ホバー・フォーカスで選択、もう一度押す（または決定）で確定。
## 選択中は少し浮き上がり、細い金の発光が付く。

signal chosen
signal focused

var title := ""
var caption := ""
var icon_name := ""
var hotkey := ""
var enabled := true
var selected := false

var _panel: OrnamentPanel
var _body: Control
var _glow: GlowFrame
var _icon: TextureRect
var _lift := 0.0
var _tween: Tween
var _scale_tween: Tween
var _pressed_inside := false


static func make(p_title: String, p_caption: String, p_icon: String, p_hotkey: String = "", p_enabled: bool = true) -> ActionCard:
	var c := ActionCard.new()
	c.title = p_title
	c.caption = p_caption
	c.icon_name = p_icon
	c.hotkey = p_hotkey
	c.enabled = p_enabled
	return c


func _ready() -> void:
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(300, 150)
	focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW
	# 浮き上がる中身（板と発光をまとめて動かす）
	_body = Control.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)
	_body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = OrnamentPanel.make(&"card" if enabled else &"card_disabled", Vector2(24, 18))
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_glow = GlowFrame.new()
	_glow.visible = false
	_body.add_child(_glow)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(row)
	# アイコン（円い台座の上）
	var medal := IconMedal.new()
	medal.icon_name = icon_name
	medal.dim = not enabled
	medal.custom_minimum_size = Vector2(92, 92)
	medal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(medal)
	var texts := VBoxContainer.new()
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override("separation", 2)
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(texts)
	texts.add_child(GameTheme.label(title, &"heading", GameTheme.HILITE if enabled else GameTheme.SUB))
	var cap := GameTheme.label(caption, &"body", GameTheme.TEXT if enabled else Color(GameTheme.SUB, 0.7))
	cap.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texts.add_child(cap)
	if hotkey != "":
		var key := GameTheme.label(hotkey, &"note", GameTheme.SUB)
		key.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_body.add_child(key)
		key.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		key.offset_right = -18
		key.offset_top = 10
	mouse_entered.connect(func() -> void:
		if enabled:
			grab_focus())
	focus_entered.connect(func() -> void: focused.emit())
	resized.connect(func() -> void: pivot_offset = size * 0.5)


func set_selected(on: bool) -> void:
	if selected == on:
		return
	selected = on
	_panel.set_style(&"card_selected" if on else (&"card" if enabled else &"card_disabled"))
	_glow.visible = on
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_body, "position:y", -10.0 if on else 0.0, GameTheme.HOVER_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_scale_to(GameTheme.HOVER_SCALE if on else 1.0, GameTheme.HOVER_TIME)


## 強化成功などで、光が枠線を一周する。
func flash() -> void:
	_glow.visible = true
	_glow.sweep()


func _scale_to(value: float, time: float) -> void:
	if _scale_tween:
		_scale_tween.kill()
	_scale_tween = create_tween()
	_scale_tween.tween_property(self, "scale", Vector2.ONE * value, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _gui_input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pressed_inside = true
			_scale_to(GameTheme.PRESS_SCALE, GameTheme.PRESS_TIME)
		elif _pressed_inside:
			_pressed_inside = false
			_scale_to(GameTheme.HOVER_SCALE if selected else 1.0, GameTheme.PRESS_TIME)
			if Rect2(Vector2.ZERO, size).has_point((event as InputEventMouseButton).position):
				accept_event()
				chosen.emit()
	elif event.is_action_pressed(&"ui_accept"):
		accept_event()
		chosen.emit()

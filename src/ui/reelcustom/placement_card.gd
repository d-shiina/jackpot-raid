class_name PlacementCard
extends PanelContainer
## 配置の候補 1 つ（番号・場所・主な理由。番号 0 は「もう置いた場所」）。1 回押すと仮に置いて見せ、選んだ状態でもう一度押すと配置する。

signal pressed

var _on := false
var _badges: Array[StringName] = []
var _box := StyleBoxFlat.new()


static func make(number: int, place: String, reasons: Array, status: StringName, status2: StringName, on: bool) -> PlacementCard:
	var c := PlacementCard.new()
	c._on = on
	c._badges.append(status)
	if status2 != &"":
		c._badges.append(status2)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(col)
	var head := GameTheme.label("%d　%s" % [number, place] if number > 0 else "配置：" + place, &"note", GameTheme.HILITE)
	head.add_theme_font_override("font", GameTheme.sans(true))
	head.add_theme_font_size_override("font_size", 20)
	col.add_child(head)
	# 主な理由を 2 つまで（全部は右の欄に出る）
	for i in mini(reasons.size(), 2):
		var l := GameTheme.label(reasons[i].text, &"note", ReelCompareText.KIND_COLOR.get(reasons[i].kind, GameTheme.TEXT))
		l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		l.max_lines_visible = 2
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.custom_minimum_size.x = 100
		col.add_child(l)
	if on:
		col.add_child(GameTheme.label("もう一度押すか Enter で配置", &"note", GameTheme.MANA))
	return c


func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_box.set_corner_radius_all(6)
	_box.content_margin_left = 16
	_box.content_margin_right = 12
	_box.content_margin_top = 8
	_box.content_margin_bottom = 8
	_style(false)
	add_theme_stylebox_override("panel", _box)
	mouse_entered.connect(_style.bind(true))
	mouse_exited.connect(_style.bind(false))


func _style(over: bool) -> void:
	_box.bg_color = Color(GameTheme.PANEL.lightened(0.10 if _on else (0.05 if over else 0.0)), 0.95)
	_box.border_color = ReelStripView.STATUS_COLOR[_badges[0]] if _on else Color(GameTheme.GOLD, 0.7 if over else 0.3)
	_box.set_border_width_all(2 if _on else 1)


func _draw() -> void:
	for i in _badges.size():
		ReelStripView.badge(self, Vector2(size.x - 24.0 - i * 28.0, 23.0), 10.0, _badges[i])


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		pressed.emit()

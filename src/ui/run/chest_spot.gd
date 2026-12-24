class_name ChestSpot
extends Button
## 大宝物庫の宝箱に重ねる、透明なボタンと名札（D-092）。押す・フォーカス・数字キーは、ふつうのボタンと同じに扱える。

var _hall: TreasureHall3D
var _index := 0
var _name := ""
var _plate: PanelContainer


static func make(hall: TreasureHall3D, index: int, kind: String, enabled: bool) -> ChestSpot:
	var b := ChestSpot.new()
	b._hall = hall
	b._index = index
	b._name = TreasureHall3D.chest_name(StringName(kind))
	b.disabled = not enabled
	return b


func _ready() -> void:
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	focus_mode = Control.FOCUS_NONE if disabled else Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_ARROW if disabled else Control.CURSOR_POINTING_HAND
	_plate = PanelContainer.new()
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_plate)
	var text := "%d　%s" % [_index + 1, _name] if not disabled else "受け取り済み"
	_plate.add_child(GameTheme.label(text, &"body", GameTheme.HILITE if not disabled else GameTheme.SUB))
	_mark(false)
	if not disabled:
		mouse_entered.connect(grab_focus)
		focus_entered.connect(_mark.bind(true))
		focus_exited.connect(_mark.bind(false))
	_follow()


func _mark(on: bool) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = Color("123840f2") if on else Color("0b2029d0")
	s.border_color = GameTheme.HILITE if on else Color(GameTheme.GOLD, 0.0 if disabled else 0.5)
	s.set_border_width_all(2 if on else 1)
	s.set_corner_radius_all(8)
	s.content_margin_left = 22
	s.content_margin_right = 22
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	if on:
		s.shadow_color = Color("ffc66055")
		s.shadow_size = 14
	_plate.add_theme_stylebox_override("panel", s)


## カメラが動いている間も箱に付いていく。
func _process(_delta: float) -> void:
	_follow()


func _follow() -> void:
	if not is_instance_valid(_hall):
		return
	var r := _hall.chest_rect(_index)
	position = r.position
	size = r.size
	_plate.size = _plate.get_combined_minimum_size()
	_plate.position = Vector2((size.x - _plate.size.x) * 0.5, size.y + 6.0)

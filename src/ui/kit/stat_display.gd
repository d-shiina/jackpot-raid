class_name StatDisplay
extends OrnamentPanel
## アイコン＋数値の小さな板（HP・ゴールドなど）。

var _label: Label
var _icon: TextureRect


static func make_stat(icon_name: String, tint: Color) -> StatDisplay:
	var s := StatDisplay.new()
	s.style = &"chip"
	s.content = Vector2(18, 8)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	s.add_child(row)
	s._icon = TextureRect.new()
	s._icon.texture = GameTheme.icon(icon_name)
	s._icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	s._icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	s._icon.custom_minimum_size = Vector2(30, 30)
	s._icon.modulate = tint
	s._icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(s._icon)
	s._label = GameTheme.label("", &"number")
	row.add_child(s._label)
	return s


func set_text(text: String) -> void:
	_label.text = text

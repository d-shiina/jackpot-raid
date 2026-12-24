class_name UiKit
extends RefCounted
## デバッグ・テスト用UIの部品をまとめて作る小さなヘルパー。


static func slider(parent: Node, text: String, min_v: float, max_v: float, step: float, value: float, on_change: Callable) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = 150
	label.add_theme_font_size_override("font_size", 18)
	row.add_child(label)
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(190, 28)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.focus_mode = Control.FOCUS_NONE
	row.add_child(s)
	var val := Label.new()
	val.text = "%.2f" % value
	val.custom_minimum_size.x = 56
	val.add_theme_font_size_override("font_size", 18)
	row.add_child(val)
	s.value_changed.connect(func(v: float) -> void:
		val.text = "%.2f" % v
		on_change.call(v))
	return s


static func check(parent: Node, text: String, value: bool, on_change: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = value
	c.focus_mode = Control.FOCUS_NONE
	c.add_theme_font_size_override("font_size", 18)
	c.toggled.connect(on_change)
	parent.add_child(c)
	return c


static func option(parent: Node, text: String, items: Array, selected: int, on_change: Callable) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = 150
	label.add_theme_font_size_override("font_size", 18)
	row.add_child(label)
	var o := OptionButton.new()
	for it: String in items:
		o.add_item(it)
	o.selected = selected
	o.focus_mode = Control.FOCUS_NONE
	o.add_theme_font_size_override("font_size", 18)
	o.item_selected.connect(on_change)
	row.add_child(o)
	return o


static func button(parent: Node, text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 44)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b


static func heading(parent: Node, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", Palette.GOLD_LIGHT)
	parent.add_child(l)
	return l

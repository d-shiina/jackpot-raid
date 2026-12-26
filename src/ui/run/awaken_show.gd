class_name AwakenShow
extends Control
## 幕を越えて装備の段が開いた瞬間（D-132）。後ろに本物の祭壇を見せ、下に段の名前と、新しく開いた力を出す。
## 何か押すか、時間が来れば終わる。確認のボタンは置かない。開いた中身は、マップにもしばらく残る（Chip）。

signal finished

const TIME := {1: 2.0, 2: 3.2}

var info := {}
var _left := 0.0
var _bar: ColorRect


static func make(p_info: Dictionary) -> AwakenShow:
	var s := AwakenShow.new()
	s.info = p_info
	return s


static func lines_of(p_info: Dictionary) -> PackedStringArray:
	return p_info.lines if not (p_info.lines as PackedStringArray).is_empty() else PackedStringArray(["付けている装備の力が、もう 1 段強くなる"])


static func title_of(p_info: Dictionary) -> String:
	var aw: Dictionary = p_info.get("awakening", {})
	return "%s" % aw.label if aw.get("type", &"none") != &"none" else "筐体が目を覚ます"


static func ink_of(p_info: Dictionary) -> Color:
	return {&"true": Color("ffd27a"), &"fusion": Color("d9a8ff"), &"unique": Color("8fe9ff")}.get((p_info.get("awakening", {}) as Dictionary).get("type", &"none"), GameTheme.MANA)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_left = float(TIME.get(int(info.stage), 2.0)) * (0.5 if FxSettings.skip_long_fx else 1.0)
	var ink := ink_of(info)
	var veil := TextureRect.new()
	veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grad := GradientTexture2D.new()
	grad.fill_to = Vector2.DOWN
	grad.gradient = Gradient.new()
	grad.gradient.offsets = PackedFloat32Array([0.0, 0.5, 0.72, 1.0])
	grad.gradient.colors = PackedColorArray([Color("06131b88"), Color("06131b00"), Color("06131bc8"), Color("040d13fa")])
	veil.texture = grad
	add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 一瞬の光
	var flash := ColorRect.new()
	flash.color = Color(ink, 0.0 if FxSettings.skip_long_fx else 0.35)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.create_tween().tween_property(flash, "color:a", 0.0, 0.7)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	box.offset_left = 200
	box.offset_right = -200
	box.offset_bottom = -64
	box.offset_top = -64
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var title := GameTheme.label(title_of(info), &"title", ink)
	title.add_theme_font_size_override("font_size", 68 if int(info.stage) == 2 else 52)
	title.add_theme_color_override("font_outline_color", Color(0.02, 0.05, 0.08, 0.9))
	title.add_theme_constant_override("outline_size", 12)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	for l: String in lines_of(info):
		var row := GameTheme.label(l, &"body", GameTheme.TEXT)
		row.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(row)
	for i in box.get_child_count():
		var c: Control = box.get_child(i)
		c.modulate.a = 0.0
		c.create_tween().tween_property(c, "modulate:a", 1.0, 0.18).set_delay(0.10 + 0.10 * i)
	_bar = ColorRect.new()
	_bar.color = Color(ink, 0.8)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar)
	_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bar.offset_top = -4
	set_meta("total", _left)


func _process(delta: float) -> void:
	_left -= delta / maxf(Engine.time_scale, 0.01)
	_bar.anchor_right = clampf(_left / float(get_meta("total")), 0.0, 1.0)
	if _left <= 0.0:
		skip()


func skip() -> void:
	if is_queued_for_deletion():
		return
	queue_free()
	finished.emit()


func _input(event: InputEvent) -> void:
	if (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton) and event.is_pressed() and not event.is_echo():
		get_viewport().set_input_as_handled()
		skip()


## マップの左下に残す小さな板（次の部屋を選ぶと消える）。
static func chip(p_info: Dictionary) -> Control:
	var p := OrnamentPanel.make(&"chip", Vector2(20, 14))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	v.add_child(GameTheme.label("新しく開いた力", &"note", ink_of(p_info)))
	for l: String in lines_of(p_info):
		var row := GameTheme.label(l, &"note", GameTheme.TEXT)
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.custom_minimum_size.x = 470
		v.add_child(row)
	return p

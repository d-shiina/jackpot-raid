class_name BossOmen
extends Button
## マップの右上に出す、この幕の主の予兆（D-097）: 影・名前・弱点・筐体のひとこと。押すと、固有能力と戦い方まで開く。
## 中身は RunState.boss_omen()。影の絵は tests/boss_shadow.tscn で撮ったもの。

const WIDTH := 430.0
const SHADOW := 132.0
const SYMBOLS: SymbolSet = preload("res://data/symbol_set.tres")

var _id: StringName
var _open := false
var _omen := {}
var _picture: TextureRect
var _name: Label
var _quote: Label
var _weak: HBoxContainer
var _more: VBoxContainer
var _tip: Label
var _box: VBoxContainer


func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	size_flags_horizontal = Control.SIZE_SHRINK_END
	for s: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var p := StyleBoxFlat.new()
		p.bg_color = Color("0c1f25f0") if s != "hover" else Color("12323af5")
		p.border_color = Color(GameTheme.GOLD, 0.65 if s != "hover" else 1.0)
		p.set_border_width_all(1)
		p.border_width_top = 3
		p.set_corner_radius_all(8)
		p.shadow_color = Color("02090c80")
		p.shadow_size = 10
		add_theme_stylebox_override(s, p)
	pressed.connect(func() -> void:
		_open = not _open
		AudioManager.play(&"ui_open" if _open else &"ui_cancel")
		_fit())


func _ready() -> void:
	_box = VBoxContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", 6)
	_box.position = Vector2(14, 10)
	_box.custom_minimum_size.x = WIDTH - 28.0
	add_child(_box)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 14)
	_box.add_child(top)
	_picture = TextureRect.new()
	_picture.custom_minimum_size = Vector2(SHADOW, SHADOW)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/boss_shadow.gdshader")
	mat.set_shader_parameter("linear_out", RenderInfo.linear_canvas(get_viewport()))
	_picture.material = mat
	top.add_child(_picture)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)
	top.add_child(v)
	v.add_child(GameTheme.label("この幕の主", &"note", GameTheme.SUB))
	_name = GameTheme.label("", &"heading", GameTheme.HILITE)
	v.add_child(_name)
	_weak = HBoxContainer.new()
	_weak.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weak.add_theme_constant_override("separation", 6)
	v.add_child(_weak)
	_tip = GameTheme.label("", &"note", GameTheme.GOLD)
	v.add_child(_tip)
	_quote = GameTheme.label("", &"body", GameTheme.MANA)
	_quote.add_theme_font_override("font", GameTheme.serif())
	_quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(_quote)
	_more = VBoxContainer.new()
	_more.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_more)
	for l: Label in _box.find_children("*", "Label", true, false):
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.minimum_size_changed.connect(_fit)


func show_omen(o: Dictionary) -> void:
	visible = not o.is_empty()
	if o.is_empty() or _id == o.id:
		return
	_id = o.id
	_omen = o
	_open = false
	var path := "res://assets/art/omens/%s.png" % _id
	_picture.texture = load(path) if ResourceLoader.exists(path) else null
	_name.text = str(o.name)
	_quote.text = "「%s」" % o.omen
	for c in _weak.get_children():
		c.queue_free()
	_weak.add_child(GameTheme.label("弱点" if not (o.weak as Array).is_empty() else "弱点は無い", &"note", GameTheme.SUB))
	for s: StringName in o.weak:
		var back := PanelContainer.new()
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var plate := StyleBoxFlat.new()
		plate.bg_color = Color("E9E2CF")
		plate.set_corner_radius_all(6)
		back.add_theme_stylebox_override("panel", plate)
		back.add_child(SymbolThumb.rect(SYMBOLS.get_symbol(s).texture, 36.0))
		_weak.add_child(back)
	for c in _more.get_children():
		c.queue_free()
	for row: Array in [[str(o.trait_name), &"body", GameTheme.GOLD], [str(o.trait_text), &"note", GameTheme.TEXT], ["戦い方　" + str(o.counter_text), &"note", GameTheme.GOOD]]:
		var l := GameTheme.label(row[0], row[1], row[2])
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = WIDTH - 28.0
		_more.add_child(l)
	_fit()


func _fit() -> void:
	_more.visible = _open
	_tip.text = "▲ 閉じる" if _open else "▼ 押すと戦い方"
	custom_minimum_size = Vector2(WIDTH, _box.get_combined_minimum_size().y + 22.0)
	_box.size = Vector2(WIDTH - 28.0, 0)

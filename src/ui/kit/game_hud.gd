class_name GameHUD
extends Control
## 画面上部の HUD: 左に画面タイトル（と補足）、右に HP とゴールド。上端は暗いグラデーションで文字を読みやすくする。

var _title: Label
var _sub: Label
var _hp: StatDisplay
var _gold: StatDisplay


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fade := TextureRect.new()
	fade.texture = GameTheme.texture("fade_top")
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.stretch_mode = TextureRect.STRETCH_SCALE
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)
	fade.anchor_left = 0.0
	fade.anchor_right = 1.0
	fade.anchor_top = 0.0
	fade.anchor_bottom = 0.0
	fade.offset_left = 0.0
	fade.offset_right = 0.0
	fade.offset_top = 0.0
	fade.offset_bottom = 170.0
	var left := VBoxContainer.new()
	left.position = Vector2(48, 30)
	left.add_theme_constant_override("separation", 0)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(left)
	_title = GameTheme.label("", &"title", GameTheme.HILITE)
	left.add_child(_title)
	var rule := HudRule.new()
	rule.custom_minimum_size = Vector2(300, 18)
	left.add_child(rule)
	_sub = GameTheme.label("", &"note", GameTheme.TEXT)
	left.add_child(_sub)
	var right := HBoxContainer.new()
	right.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	right.position = Vector2(-48, 34)
	right.add_theme_constant_override("separation", 14)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(right)
	_hp = StatDisplay.make_stat("heart", Color("FF7A7A"))
	right.add_child(_hp)
	_gold = StatDisplay.make_stat("coin", GameTheme.HILITE)
	right.add_child(_gold)


func set_title(title: String, sub: String = "") -> void:
	_title.text = title
	_sub.text = sub
	_sub.visible = sub != ""


func set_stats(hp: int, max_hp: int, gold: int) -> void:
	_hp.set_text("%d / %d" % [hp, max_hp])
	_gold.set_text(str(gold))

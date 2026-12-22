extends SceneTree
## ui/theme.tres を作り直す（標準の Button・Panel・スライダーなども新しいデザインシステムの見た目にそろえる）。
## 使い方: godot --headless --path . -s tools/ui/build_theme.gd

const DIR := "res://assets/ui/"
const TEXT := Color("F3EFE3")
const SUB := Color("AAB9BD")
const GOLD := Color("D8B56A")
const HILITE := Color("FFE5A0")
const PANEL := Color("102B30")
const BG := Color("0C1920")
const MANA := Color("4DE3CF")


func _patch(name: String, edge: int, pad: int, cx: float, cy: float) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = load(DIR + name + ".png")
	sb.set_texture_margin_all(edge + pad)
	sb.set_expand_margin_all(pad)
	sb.content_margin_left = cx
	sb.content_margin_right = cx
	sb.content_margin_top = cy
	sb.content_margin_bottom = cy
	return sb


func _flat(fill: Color, edge: Color, radius: int, width: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = edge
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	return sb


func _init() -> void:
	var old: Theme = load("res://ui/theme.tres")
	var t := Theme.new()
	t.default_font = old.default_font
	t.default_font_size = old.default_font_size
	var sans: Font = load("res://assets/fonts/ZenKakuGothicNew-Bold.ttf")
	var states := {"normal": "button_normal", "hover": "button_hover", "pressed": "button_pressed",
		"disabled": "button_disabled", "focus": "button_hover"}
	for type: String in ["Button", "OptionButton", "MenuButton"]:
		for state: String in states:
			t.set_stylebox(state, type, _patch(states[state], 14, 12, 22, 9))
		t.set_font("font", type, sans)
		t.set_color("font_color", type, TEXT)
		t.set_color("font_hover_color", type, HILITE)
		t.set_color("font_pressed_color", type, TEXT)
		t.set_color("font_hover_pressed_color", type, HILITE)
		t.set_color("font_focus_color", type, HILITE)
		t.set_color("font_disabled_color", type, Color(SUB, 0.55))
	for type: String in ["CheckBox", "CheckButton"]:
		t.set_font("font", type, sans)
		t.set_color("font_color", type, TEXT)
		t.set_color("font_hover_color", type, HILITE)
		t.set_color("font_pressed_color", type, HILITE)
		t.set_stylebox("focus", type, _flat(Color(0, 0, 0, 0), Color(HILITE, 0.8), 6))
	var plate := _flat(Color(PANEL, 0.94), Color(GOLD, 0.55), 8)
	plate.set_content_margin_all(12)
	plate.shadow_color = Color(0.01, 0.03, 0.04, 0.45)
	plate.shadow_size = 8
	plate.shadow_offset = Vector2(0, 3)
	t.set_stylebox("panel", "PanelContainer", plate)
	t.set_stylebox("panel", "Panel", plate)
	t.set_stylebox("panel", "PopupMenu", _flat(Color(PANEL, 0.98), Color(GOLD, 0.7), 8))
	t.set_stylebox("hover", "PopupMenu", _flat(Color("1B444A"), Color(HILITE, 0.6), 6))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", HILITE)
	t.set_font("font", "PopupMenu", sans)
	t.set_stylebox("panel", "TooltipPanel", _flat(Color(BG, 0.96), Color(GOLD, 0.7), 6))
	t.set_color("font_color", "TooltipLabel", TEXT)
	# スライダー: 細い溝と金の進み
	var groove := _flat(Color("07141A"), Color(GOLD, 0.35), 4)
	groove.content_margin_top = 4
	groove.content_margin_bottom = 4
	var fill := _flat(GOLD, Color(HILITE, 0.9), 4)
	for type: String in ["HSlider"]:
		t.set_stylebox("slider", type, groove)
		t.set_stylebox("grabber_area", type, fill)
		t.set_stylebox("grabber_area_highlight", type, _flat(HILITE, HILITE, 4))
	t.set_stylebox("background", "ProgressBar", groove)
	t.set_stylebox("fill", "ProgressBar", fill)
	t.set_color("font_color", "Label", TEXT)
	t.set_stylebox("normal", "LineEdit", _flat(Color("07141A"), Color(GOLD, 0.5), 6))
	t.set_stylebox("focus", "LineEdit", _flat(Color("07141A"), HILITE, 6))
	t.set_color("font_color", "LineEdit", TEXT)
	var sep := StyleBoxLine.new()
	sep.color = Color(GOLD, 0.45)
	sep.thickness = 1
	t.set_stylebox("separator", "HSeparator", sep)
	var err := ResourceSaver.save(t, "res://ui/theme.tres")
	print("ui/theme.tres を保存しました: ", err)
	quit()

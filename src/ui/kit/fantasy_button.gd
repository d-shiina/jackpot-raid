class_name FantasyButton
extends Button
## ボタン。濃い青緑に細い金の縁（primary は金の面）。
## ホバーで 1.03 倍（120ms）、押下で 0.97 倍（70ms）。フォーカス中は金の発光。

var primary := false
var icon_name := ""

var _tween: Tween
var _glow: GlowFrame


static func make(p_text: String, on_press: Callable, p_primary: bool = false, p_icon: String = "") -> FantasyButton:
	var b := FantasyButton.new()
	b.text = p_text
	b.primary = p_primary
	b.icon_name = p_icon
	if on_press.is_valid():
		b.pressed.connect(on_press)
	return b


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(maxf(custom_minimum_size.x, 180.0), maxf(custom_minimum_size.y, 56.0))
	add_theme_font_override("font", GameTheme.sans(true))
	add_theme_font_size_override("font_size", GameTheme.SIZE_BUTTON)
	var pre := "button_primary" if primary else "button"
	var states := {"normal": pre if primary else "button_normal", "hover": pre + "_hover", "pressed": pre + "_pressed",
		"disabled": "button_disabled", "focus": pre + "_hover"}
	for state: String in states:
		add_theme_stylebox_override(state, GameTheme.patch(states[state], 14, 12, Vector2(26, 10)))
	var ink := GameTheme.INK if primary else GameTheme.TEXT
	add_theme_color_override("font_color", ink)
	add_theme_color_override("font_hover_color", GameTheme.INK if primary else GameTheme.HILITE)
	add_theme_color_override("font_pressed_color", ink)
	add_theme_color_override("font_focus_color", ink)
	add_theme_color_override("font_disabled_color", Color(GameTheme.SUB, 0.55))
	add_theme_color_override("icon_normal_color", ink)
	add_theme_color_override("icon_hover_color", GameTheme.INK if primary else GameTheme.HILITE)
	add_theme_constant_override("h_separation", 10)
	if icon_name != "":
		icon = GameTheme.icon(icon_name)
		expand_icon = true
		add_theme_constant_override("icon_max_width", 28)
	_glow = GlowFrame.new()
	_glow.radius = 9.0
	_glow.visible = false
	add_child(_glow)
	mouse_entered.connect(_scale_to.bind(GameTheme.HOVER_SCALE, GameTheme.HOVER_TIME))
	mouse_exited.connect(_scale_to.bind(1.0, GameTheme.HOVER_TIME))
	button_down.connect(_scale_to.bind(GameTheme.PRESS_SCALE, GameTheme.PRESS_TIME))
	button_up.connect(func() -> void: _scale_to(GameTheme.HOVER_SCALE if is_hovered() else 1.0, GameTheme.PRESS_TIME))
	focus_entered.connect(func() -> void: _glow.visible = true)
	focus_exited.connect(func() -> void: _glow.visible = false)
	resized.connect(func() -> void: pivot_offset = size * 0.5)
	pivot_offset = size * 0.5


func _scale_to(value: float, time: float) -> void:
	if disabled and value > 1.0:
		return
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "scale", Vector2.ONE * value, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

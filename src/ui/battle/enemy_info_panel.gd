class_name EnemyInfoPanel
extends PanelContainer
## 敵 1 体の説明（次の行動・固有能力・対策・弱点・状態）。敵の表示にカーソルを合わせるか、E で出す。

const WIDTH := 470.0

var _box: VBoxContainer


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.x = WIDTH
	visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.075, 0.09, 0.95)
	sb.border_color = Color(GameTheme.GOLD, 0.8)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 22.0
	sb.content_margin_right = 22.0
	sb.content_margin_top = 16.0
	sb.content_margin_bottom = 18.0
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 12
	add_theme_stylebox_override("panel", sb)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 5)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)


func show_enemy(v: Dictionary) -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	var d: EnemyData = v.data
	_line(v.name, 28, GameTheme.HILITE, true)
	_head("次の行動")
	_line(v.intent.title, 21, GameTheme.TEXT)
	_line(v.intent.detail, 18, GameTheme.SUB)
	if d.trait_name != "":
		_head("固有能力　" + d.trait_name)
		_line(d.trait_text, 18, GameTheme.TEXT)
	if d.counter_text != "":
		_head("対策")
		_line(d.counter_text, 18, GameTheme.GOOD)
	for m in EnemyText.mutations(d):
		_head("変異　" + m.display_name, m.aura.lerp(Color.WHITE, 0.35))
		_line(m.text, 18, GameTheme.TEXT)
		_line(m.counter_text, 18, GameTheme.GOOD)
	if int(v.flee) > 0:
		_head(EnemyText.flee(int(v.flee)), Color(1.0, 0.84, 0.40))
	if not d.weak_roles.is_empty():
		_head("弱点")
		_line(EnemyText.roles(d.weak_roles) + "　（ダメージとブレイクが増える）", 18, GameTheme.TEXT)
	if int(v.break_max) > 0:
		_head("ブレイク　%d / %d" % [v.break, v.break_max])
		_line("目押しと役でたまる。満ちると予告した行動を取り消し、ダメージも増える。", 18, GameTheme.SUB)
	for s: Dictionary in v.statuses:
		_head("%s %d　あと %d ターン" % [s.name, s.stacks, s.turns], s.color)
		_line(s.text, 18, GameTheme.SUB)
	reset_size()
	visible = true


func _head(text: String, color: Color = GameTheme.GOLD) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = 3
	_box.add_child(gap)
	_line(text, 18, color, true)


func _line(text: String, size_px: int, color: Color, serif: bool = false) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = WIDTH - 48.0
	l.add_theme_font_override("font", GameTheme.serif() if serif else GameTheme.sans())
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(l)

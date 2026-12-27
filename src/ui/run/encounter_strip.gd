extends Control
## 3D 情景を残し、下部だけに選択肢・記録を配置する。
const RARITY := {
	"common": ["コモン", "c2d3d4"], "uncommon": ["アンコモン", "69edc7"],
	"rare": ["レア", "85ceff"], "epic": ["エピック", "d5adff"],
	"legendary": ["レジェンダリー", "ffd87c"], "cursed": ["呪い", "ff897b"]
}
const TYPES := {"gold": "ゴールド", "equipment": "装備", "cabinet": "筐体", "lever": "起動核",
	"button": "ボタン", "core_board": "魔導基板", "relic": "レリック", "relic_choice": "レリック",
	"reel": "リール改造", "pick": "報酬", "board": "魔導基板", "align": "レア改造", "duplicate": "レア改造", "engrave": "レア改造", "transplant": "レア改造", "gild": "レア改造", "add": "リール改造", "convert": "リール改造", "remove": "リール改造", "event": "選択肢", "upgrade": "絵柄の強化", "enchant": "刻印", "evolve": "進化",
	"forge": "装備の強化", "lean": "懸ける", "tactic": "作戦札", "material": "素材", "workshop": "工房"}
var row: HBoxContainer
var stack: VBoxContainer
var footer: HBoxContainer
var status: Label
var _focus: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var veil := TextureRect.new()
	veil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	veil.mouse_filter = MOUSE_FILTER_IGNORE
	var grad := GradientTexture2D.new()
	grad.fill_to = Vector2.DOWN
	grad.gradient = Gradient.new()
	grad.gradient.offsets = PackedFloat32Array([0, 0.29, 0.55, 0.93])
	grad.gradient.colors = PackedColorArray([Color("07141c44"), Color("07141c0a"), Color("081822bd"), Color("06131bfa")])
	veil.texture = grad
	add_child(veil)
	veil.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	stack = VBoxContainer.new()
	add_child(stack)
	stack.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	stack.offset_left = 72
	stack.offset_right = -72
	stack.offset_bottom = -42
	stack.offset_top = -42
	stack.grow_vertical = GROW_DIRECTION_BEGIN
	stack.add_theme_constant_override("separation", 22)
	row = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	footer = HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 30)
	status = GameTheme.label("", &"body", GameTheme.BAD)
	footer.add_child(status)
	status.visible = false


func start(title: String, subtitle: String, hp: int, max_hp: int, gold: int) -> void:
	var hud := GameHUD.new()
	add_child(hud)
	hud.set_title(title, subtitle)
	hud.set_stats(hp, max_hp, gold)


func line(value: String, kind: StringName, ink: Color) -> Label:
	var l := GameTheme.label(value, kind, ink)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(l)
	return l


func finish(caption: String, cb: Callable, hint: String) -> Button:
	if row.get_child_count():
		stack.add_child(row)
	else:
		row.free()
	if not hint.is_empty():
		footer.add_child(GameTheme.label(hint, &"note", GameTheme.SUB))
	var next: Button = null
	if not caption.is_empty():
		next = FantasyButton.make(caption, cb, _focus == null)
		footer.add_child(next)
	stack.add_child(footer)
	if _focus != null:
		GameTheme.focus_later(_focus)
	elif next != null:
		GameTheme.focus_later(next)
	stack.modulate.a = 0.0
	stack.create_tween().tween_property(stack, "modulate:a", 1.0, GameTheme.PANEL_TIME)
	return next


func _plate(edge: Color, fill: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.border_width_top = 3
	style.set_corner_radius_all(9)
	style.shadow_color = Color("02090c80")
	style.shadow_size = 12
	style.shadow_offset = Vector2(0, 6)
	return style


func choice(data: Dictionary, kind: String, number: int, enabled: bool, cb: Callable, total: int) -> Button:
	var b := Button.new()
	b.disabled = not enabled
	b.custom_minimum_size = Vector2(minf(525, (1728.0 - 24 * (total - 1)) / maxi(total, 1)), 0)
	var rarity: Array = RARITY.get(str(data.get("rarity", "")), ["", "d8b56a"])
	var accent := Color(rarity[1])
	if kind == "boost" or kind == "pick":   # その場で効く強化は、種類ごとの名前と印にする
		kind = str(data.get("kind", kind))
	var tag := str(TYPES.get(str(data.get("slot_kind", kind)), "報酬"))
	if rarity[0] != "":
		tag += "   /   " + str(rarity[0])
	if str(data.get("set_label", "")) != "":
		tag += "   /   " + str(data.set_label)
	var normal := _plate(Color(accent, 0.64), Color("0b2029f5"))
	var active := _plate(GameTheme.HILITE, Color("123840fa"))
	active.shadow_color = Color("ffc66042")
	active.shadow_size = 16
	for state in ["normal", "disabled", "hover", "focus", "pressed"]:
		b.add_theme_stylebox_override(state, normal if state in ["normal", "disabled"] else active)
	var body := VBoxContainer.new()
	body.mouse_filter = MOUSE_FILTER_IGNORE
	body.add_theme_constant_override("separation", 12)
	b.add_child(body)
	body.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	body.offset_left = 26
	body.offset_right = -26
	body.offset_top = 23
	body.offset_bottom = -23
	var heading := GameTheme.label("%02d     %s" % [number, tag], &"note", accent)
	_seal(b, str(data.get("slot_kind", kind)), accent)
	heading.text += "　　　　"
	if data.get("symbol") is Texture2D:
		var pic := SymbolThumb.rect(data.symbol, 84.0)
		pic.size_flags_horizontal = SIZE_SHRINK_BEGIN
		var back := PanelContainer.new()
		var plate := StyleBoxFlat.new()
		plate.bg_color = Color("E9E2CF")
		plate.set_corner_radius_all(6)
		back.add_theme_stylebox_override("panel", plate)
		back.size_flags_horizontal = SIZE_SHRINK_BEGIN
		back.mouse_filter = MOUSE_FILTER_IGNORE
		back.add_child(pic)
		body.add_child(back)
	var title := GameTheme.label(str(data.get("label", "")), &"heading", GameTheme.TEXT)
	var desc := GameTheme.label(str(data.get("description", "")), &"body", Color("c7dbde"))
	for l: Label in [heading, title, desc]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if not l.text.is_empty():
			body.add_child(l)
		else:
			l.free()
	if not enabled:
		b.modulate = Color(0.63, 0.69, 0.71)
		b.focus_mode = FOCUS_NONE
		if data.get("taken", false):
			body.add_child(GameTheme.label("受け取り済み", &"note", GameTheme.GOOD))
	elif _focus == null:
		_focus = b
	b.pressed.connect(cb)
	row.add_child(b)
	b.custom_minimum_size.y = 185
	var fit := func() -> void:
		b.custom_minimum_size.y = maxf(185, body.get_combined_minimum_size().y + 50)
		b.pivot_offset = b.size * 0.5
	body.minimum_size_changed.connect(fit)
	b.resized.connect(fit)
	if enabled:
		b.mouse_entered.connect(b.grab_focus)
		b.focus_entered.connect(_zoom.bind(b, 1.03))
		b.focus_exited.connect(_zoom.bind(b, 1.0))
		b.button_down.connect(_zoom.bind(b, 0.97))
		b.button_up.connect(_zoom.bind(b, 1.03))
	return b


func _zoom(b: Button, amount: float) -> void:
	var old: Tween = b.get_meta("motion") if b.has_meta("motion") else null
	if old != null:
		old.kill()
	var tween := b.create_tween()
	b.set_meta("motion", tween)
	tween.tween_property(b, "scale", Vector2.ONE * amount, 0.07 if amount < 1 else 0.12)


func record(entries: Array) -> void:
	for entry: Array in entries:
		var block := VBoxContainer.new()
		block.custom_minimum_size.x = 270
		row.add_child(block)
		for l: Label in [GameTheme.label(str(entry[1]), &"title", GameTheme.HILITE),
				GameTheme.label(entry[0], &"body", GameTheme.TEXT)]:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			block.add_child(l)
		block.modulate.a = 0.0
		block.create_tween().tween_property(block, "modulate:a", 1.0, 0.22).set_delay(block.get_index() * 0.08)


## 種別の印。線画をカードの右上に置き、名前を読む前にも判別できるようにする。
func _seal(b: Button, key: String, ink: Color) -> void:
	var mark := Control.new()
	mark.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(mark)
	mark.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	mark.offset_left = -44
	mark.offset_top = 36
	var paint := func() -> void:
		var c := ink
		mark.draw_arc(Vector2.ZERO, 19, 0, TAU, 48, Color(c, 0.44), 1.5, true)
		match key:
			"gold", "button":
				mark.draw_arc(Vector2.ZERO, 11, 0, TAU, 32, c, 2, true)
				mark.draw_circle(Vector2.ZERO, 5, c)
			"lever":
				mark.draw_line(Vector2(-5, 9), Vector2(4, -5), c, 4, true)
				mark.draw_circle(Vector2(5, -7), 5, c)
				mark.draw_line(Vector2(-11, 10), Vector2(6, 10), c, 2, true)
			"reel", "cabinet", "equipment", "align", "duplicate", "engrave", "transplant", "gild", "add", "convert", "remove":
				mark.draw_rect(Rect2(-12, -8, 24, 16), c, false, 2)
				for x in [-4, 4]:
					mark.draw_line(Vector2(x, -8), Vector2(x, 8), c, 2)
			_:
				mark.draw_polyline(PackedVector2Array([Vector2(0,-14),Vector2(10,0),Vector2(0,14),Vector2(-10,0),Vector2(0,-14)]), c, 2, true)
				mark.draw_circle(Vector2.ZERO, 3, c)
	mark.draw.connect(paint)

class_name BestiaryScreen
extends SceneView3D
## 敵の図鑑（docs/ENEMIES.md 13 章）。左に一覧、中央に 3D の姿（回す・寄る）、右に記録。
## 出会っていない敵は影だけで名前を伏せる。記録は Collection.bestiary を読むだけで、結果には関わらない。

signal closed

const TIERS := {&"normal": "通常の敵", &"elite": "強敵", &"boss": "ボス", &"rare": "乱入する敵"}
const HEIGHT := 2.6
const ZOOM := Vector2(4.2, 11.0)

var enemies: Array[EnemyData] = []
var selected := 0
## 中央の姿に重ねている変異（空なら素の姿）。
var worn: StringName = &""
## 中央で見ている別の姿のモデル（空ならいつもの姿）。
var form: StringName = &""

var _overkill: OverkillRules = preload("res://data/overkill_rules.tres")
var _collection: Collection
var _rules: EquipmentRules
var _built := false
var _env: Environment
var _cam: Camera3D
var _turn: Node3D
var _model: Boss3D
var _aura: EnemyAura3D
var _yaw := 0.35
var _tilt := 0.10
var _dist := 7.2
var _idle := 0.0          # 触っていない時間。しばらく触らないとゆっくり回る
var _drag := false
var _count: Label
var _list: VBoxContainer
var _list_scroll: ScrollContainer
var _rows: Array[Button] = []
var _page: VBoxContainer
var _page_scroll: ScrollContainer
var _chips: HFlowContainer
var _caption: Label


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func open(list: Array[EnemyData], collection: Collection, rules: EquipmentRules) -> void:
	_collection = collection if collection != null else Collection.new()
	_rules = rules
	enemies = sorted(list)
	if not _built:
		_build()
	visible = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	set_process(true)
	_fill_list()
	var first := enemies.find_custom(func(e: EnemyData) -> bool: return known(e))
	select(maxi(first, 0))
	_rows[selected].grab_focus.call_deferred()


func close() -> void:
	if not visible:
		return
	visible = false
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	set_process(false)
	AudioManager.play(&"ui_cancel", -4.0)
	closed.emit()


func is_open() -> bool:
	return visible


func known(e: EnemyData) -> bool:
	return int(_collection.enemy_record(e.id).seen) > 0


## 種別（通常・強敵・ボス・乱入）→ 出る幕 → 名前の順。
static func sorted(list: Array[EnemyData]) -> Array[EnemyData]:
	var out := list.duplicate()
	var order := TIERS.keys()
	out.sort_custom(func(a: EnemyData, b: EnemyData) -> bool:
		var ka := [order.find(tier_of(a)), first_act(a), String(a.id)]
		var kb := [order.find(tier_of(b)), first_act(b), String(b.id)]
		return ka < kb)
	return out


static func tier_of(e: EnemyData) -> StringName:
	return &"rare" if e.rare else e.tier


static func first_act(e: EnemyData) -> int:
	return e.acts[0] if e.acts.size() > 0 else 1


func select(i: int) -> void:
	selected = clampi(i, 0, enemies.size() - 1)
	worn = &""
	form = &""
	for k in _rows.size():
		_rows[k].button_pressed = k == selected
	_yaw = 0.35
	_tilt = 0.10
	_dist = 7.2
	_show_model()
	_fill_page()


## 見つけた変異の姿に着替える（同じものをもう一度押すと素の姿へ）。
func wear(id: StringName) -> void:
	worn = &"" if worn == id else id
	_show_model()
	_fill_chips()


## 別の姿（第 2 形態・擬態）を見る。
func show_form(id: StringName) -> void:
	form = id
	_show_model()
	_fill_chips()


# ---------------------------------------------------------------- 組み立て

func _build() -> void:
	_built = true
	setup_view()
	_build_scene()
	var shade := TextureRect.new()   # 左右の読む所だけ、背景を沈める
	var g := GradientTexture2D.new()
	g.gradient = Gradient.new()
	g.gradient.offsets = PackedFloat32Array([0.0, 0.24, 0.34, 0.58, 0.70, 1.0])
	g.gradient.colors = PackedColorArray([Color("051016f5"), Color("051016e6"), Color("05101600"), Color("05101600"), Color("051016f2"), Color("051016fa")])
	shade.texture = g
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 左: 見出しと一覧
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 12)
	add_child(left)
	left.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	left.offset_left = 48
	left.offset_right = 448
	left.offset_top = 36
	left.offset_bottom = -36
	left.add_child(GameTheme.label("敵の図鑑", &"title", GameTheme.HILITE))
	_count = GameTheme.label("", &"note", GameTheme.SUB)
	left.add_child(_count)
	var rule := HudRule.new()
	rule.custom_minimum_size = Vector2(300, 12)
	left.add_child(rule)
	_list_scroll = _scroller()
	left.add_child(_list_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	_list_scroll.add_child(_list)
	# 右: 記録
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 14)
	add_child(right)
	right.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	right.offset_left = -600
	right.offset_right = -48
	right.offset_top = 36
	right.offset_bottom = -36
	_page_scroll = _scroller()
	right.add_child(_page_scroll)
	_page = VBoxContainer.new()
	_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.add_theme_constant_override("separation", 6)
	_page_scroll.add_child(_page)
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_theme_constant_override("separation", 14)
	right.add_child(foot)
	for b: FantasyButton in [FantasyButton.make("動きを見る", _act), FantasyButton.make("閉じる", close)]:
		b.focus_mode = Control.FOCUS_NONE
		foot.add_child(b)
	# 中央の下: 変異と操作の案内
	var mid := VBoxContainer.new()
	mid.alignment = BoxContainer.ALIGNMENT_END
	mid.add_theme_constant_override("separation", 10)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(mid)
	mid.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	mid.offset_left = 500
	mid.offset_right = -640
	mid.offset_top = -220
	mid.offset_bottom = -32
	_caption = GameTheme.label("", &"body", GameTheme.TEXT)
	_chips = HFlowContainer.new()
	_chips.alignment = FlowContainer.ALIGNMENT_CENTER
	_chips.add_theme_constant_override("h_separation", 8)
	_chips.add_theme_constant_override("v_separation", 8)
	var hint := GameTheme.label("↑ ↓：選ぶ　ドラッグ / A・D：回す　ホイール / W・S：寄る　Esc：閉じる", &"note", GameTheme.SUB)
	for l: Label in [_caption, hint]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mid.add_child(_caption)
	mid.add_child(_chips)
	mid.add_child(hint)


func _scroller() -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.follow_focus = true
	return s


## 遺跡の広間に置いた、丸い台座。
func _build_scene() -> void:
	var world := Node3D.new()
	_vp.add_child(world)
	_env = Environment.new()
	_env.fog_enabled = true
	_env.fog_mode = Environment.FOG_MODE_DEPTH
	_env.fog_depth_begin = 9.0
	_env.fog_depth_end = 30.0
	_env.fog_density = 0.85
	PropLib.gloom(_env, Color(0.42, 0.58, 0.82), Color(0.05, 0.12, 0.15))
	var we := WorldEnvironment.new()
	we.environment = _env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46.0, -32.0, 0.0)
	sun.light_color = Color(0.78, 0.88, 1.0)
	sun.light_energy = 0.75
	sun.shadow_enabled = true
	world.add_child(sun)
	var tiles: Array[Transform3D] = []
	for x in 5:
		for z in 3:
			tiles.append(PropLib.at(Vector3(-12.8 + 8.0 * x - 4.0 * z, 0, 3.0 - 8.0 * z)))
	PropLib.scatter(world, &"floor_tile", tiles)
	RuinHall.arcade(world, Vector3.ZERO, 11.0, -160.0, -20.0, 7)
	PropLib.place(world, &"gear_giant", Vector3(0.0, 4.2, -9.2), 0.0, 0.85)
	for s: float in [-1.0, 1.0]:
		var stand := PropLib.place(world, &"brazier", Vector3(3.4 * s, 0, -2.4), 0.0, 1.0)
		PropLib.flame(stand, Vector3(0, 1.22, 0), 0.7)
		PropLib.omni(world, Color(1.0, 0.68, 0.38), 2.4, Vector3(3.0 * s, 2.4, -1.4), 7.0)
	PropLib.omni(world, Color(0.40, 0.92, 0.90), 1.6, Vector3(0.0, 3.2, -4.6), 6.0)   # 輪郭の光
	PropLib.motes(world, 30, Vector3(0, 2.2, 0.0), Vector3(5, 2.0, 3.0), Color(0.60, 0.90, 1.0, 0.45), 0.04)
	var dais := CylinderMesh.new()
	dais.top_radius = 1.9
	dais.bottom_radius = 2.05
	dais.height = 0.24
	dais.radial_segments = 48
	RuinProps.add(world, dais, RuinProps.stone(Color(0.62, 0.66, 0.66), 0.4), Vector3(0, 0.12, 0))
	_turn = Node3D.new()
	_turn.position.y = 0.24
	world.add_child(_turn)
	_model = Boss3D.new()
	_model.height = HEIGHT
	_model.bob = 0.05
	_turn.add_child(_model)
	_aura = EnemyAura3D.new()
	_turn.add_child(_aura)
	_cam = Camera3D.new()
	_cam.fov = 34.0
	world.add_child(_cam)
	_cam.current = true


# ---------------------------------------------------------------- 一覧

func _fill_list() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_rows.clear()
	var found := 0
	var tier := &""
	for i in enemies.size():
		var e := enemies[i]
		if tier_of(e) != tier:
			tier = tier_of(e)
			_list.add_child(GameTheme.label(TIERS[tier], &"note", GameTheme.GOLD))
		var on := known(e)
		found += 1 if on else 0
		var b := Button.new()
		b.toggle_mode = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 40
		b.text = e.display_name if on else "？？？"
		b.add_theme_font_override("font", GameTheme.sans(on))
		b.add_theme_font_size_override("font_size", 21)
		b.add_theme_color_override("font_color", GameTheme.TEXT if on else Color(GameTheme.SUB, 0.6))
		for state in ["font_pressed_color", "font_hover_color", "font_focus_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(state, GameTheme.HILITE)
		b.add_theme_stylebox_override("normal", _row_box(Color(0, 0, 0, 0), 0.0))
		b.add_theme_stylebox_override("hover", _row_box(Color(0.10, 0.24, 0.27, 0.65), 0.4))
		b.add_theme_stylebox_override("focus", _row_box(Color(0, 0, 0, 0), 0.0))
		b.add_theme_stylebox_override("pressed", _row_box(Color(0.10, 0.27, 0.30, 0.92), 1.0))
		b.add_theme_stylebox_override("hover_pressed", _row_box(Color(0.10, 0.27, 0.30, 0.92), 1.0))
		b.focus_entered.connect(func() -> void:
			if selected != i:
				AudioManager.play(&"ui_select", -12.0)
				select(i))
		b.pressed.connect(select.bind(i))
		_list.add_child(b)
		_rows.append(b)
	_count.text = "見つけた敵　%d / %d" % [found, enemies.size()]


func _row_box(fill: Color, edge: float) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = Color(GameTheme.GOLD, edge)
	s.border_width_left = 4
	s.set_corner_radius_all(4)
	s.content_margin_left = 18
	return s


# ---------------------------------------------------------------- 姿と記録

func _show_model() -> void:
	var e := enemies[selected]
	var on := known(e)
	var look := e
	if worn != &"":
		look = e.duplicate(true)
		EnemyMutations.apply(look, [worn] as Array[StringName])
	_model.reset_pose()
	_model.set_model(form if form != &"" else e.model)
	_model.set_look(e.tint if on else Color(0.03, 0.05, 0.06), look.scale, e.glow if on else Color(0.02, 0.04, 0.05, 1.0))
	_model.eye_light.visible = on
	if worn == &"" or not on:
		_aura.clear()
	else:
		_aura.setup(look, HEIGHT * _model.look_scale)
	if worn != &"":
		_caption.text = look.display_name + "　─　" + EnemyMutations.TABLE.get_entry(worn).text
	else:
		_caption.text = ""


func _act() -> void:
	if known(enemies[selected]):
		_model.play_attack(&"heavy" if tier_of(enemies[selected]) != &"normal" else &"attack")
		AudioManager.play(&"battle_swing_heavy", -8.0)


func _fill_page() -> void:
	for c in _page.get_children():
		_page.remove_child(c)
		c.queue_free()
	_page_scroll.scroll_vertical = 0
	var e := enemies[selected]
	var r := _collection.enemy_record(e.id)
	_fill_chips()
	if not known(e):
		_text("？？？", &"title", GameTheme.SUB)
		_text("%s。まだ出会っていない。" % where(e), &"body", GameTheme.SUB)
		return
	_text(e.display_name, &"title", GameTheme.HILITE)
	_text(where(e), &"note", GameTheme.GOLD)
	_text(e.description, &"body", GameTheme.TEXT)
	if e.lore != "":
		_text(e.lore, &"note", GameTheme.SUB)
	_head("記録")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 36)
	grid.add_theme_constant_override("v_separation", 2)
	_page.add_child(grid)
	var over := int(r.overkill)
	var ranks := _overkill.labels
	for pair: Array in [["出会った回数", str(r.seen)], ["倒した回数", str(r.kills)], ["一撃の最大ダメージ", str(r.max_hit)],
			["最高の撃破", "―" if over <= 0 else ranks[over - 1]]]:
		var name := GameTheme.label(pair[0], &"body", GameTheme.SUB)
		var value := GameTheme.label(pair[1], &"body", GameTheme.HILITE)
		grid.add_child(name)
		grid.add_child(value)
	if e.trait_name != "":
		_head("固有能力　" + e.trait_name)
		_text(e.trait_text, &"note", GameTheme.TEXT)
		_text(e.counter_text, &"note", GameTheme.GOOD)
	if not e.weak_roles.is_empty():
		_head("弱点")
		_text(EnemyText.roles(e.weak_roles), &"body", GameTheme.TEXT)
	_head("行動　" + ("条件と気分で選ぶ" if e.pattern == &"weighted" else "上から順にくり返す"))
	_text(actions(e.actions), &"note", GameTheme.TEXT)
	if e.phase_hp_percent > 0:
		_text("HP %d%% 以下" % e.phase_hp_percent, &"note", GameTheme.BAD)
		_text(actions(e.phase_actions) if not e.phase_actions.is_empty() else "行動は変わらず、能力が強まる", &"note", GameTheme.TEXT)
	if not e.parts.is_empty():
		_head("壊せる部位")
		for p in e.parts:
			var broken: bool = r.parts.has(p.id)
			_text("%s　（%s に弱い）　%s" % [p.name, SpinAction.NAMES.get(p.weak, p.weak), "破壊した" if broken else "未破壊"], &"note", GameTheme.GOOD if broken else GameTheme.SUB)
	if e.material != &"":
		_head("落とす素材")
		if int(r.kills) > 0:
			_text("%s　%d%%　（所持 %d）" % [_rules.material_names.get(e.material, String(e.material)), e.material_percent, int(_collection.materials.get(e.material, 0))], &"body", GameTheme.TEXT)
		else:
			_text("一度倒すと分かる", &"note", GameTheme.SUB)


func _fill_chips() -> void:
	for c in _chips.get_children():
		_chips.remove_child(c)
		c.queue_free()
	var e := enemies[selected]
	if not known(e):
		return
	for f: Array in EnemyRig3D.FORMS.get(e.id, []):
		var on: bool = form == f[0] or (form == &"" and e.model == f[0])
		_chips.add_child(_chip(f[1], GameTheme.GOLD, true, on, "この姿を見る", show_form.bind(f[0])))
	if tier_of(e) == &"boss" or tier_of(e) == &"rare":   # ボスとレア敵は変異しない
		return
	var found: Dictionary = _collection.enemy_record(e.id).mutations
	for m in EnemyMutations.TABLE.entries:
		var on := found.has(m.id)
		_chips.add_child(_chip(m.display_name if on else "？", m.aura, on, worn == m.id, m.text if on else "まだ出会っていない変異", wear.bind(m.id)))


## 姿を選ぶ丸い札。
func _chip(text: String, color: Color, on: bool, chosen: bool, tip: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = not on
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(84, 36)
	b.add_theme_font_override("font", GameTheme.sans(true))
	b.add_theme_font_size_override("font_size", 18)
	b.tooltip_text = tip
	for state in ["normal", "hover", "pressed", "disabled"]:
		var s := StyleBoxFlat.new()
		s.bg_color = Color(color.darkened(0.35 if chosen else 0.72), 0.95) if on else Color(0.06, 0.10, 0.12, 0.85)
		s.border_color = Color(color, 1.0 if chosen or state == "hover" else 0.6) if on else Color(GameTheme.SUB, 0.25)
		s.set_border_width_all(2)
		s.set_corner_radius_all(18)
		b.add_theme_stylebox_override(state, s)
	b.pressed.connect(func() -> void:
		AudioManager.play(&"ui_select", -4.0)
		action.call())
	return b


static func where(e: EnemyData) -> String:
	var acts := PackedStringArray()
	for a in e.acts:
		acts.append(str(a))
	return "%s　第 %s 幕" % [TIERS[tier_of(e)], "・".join(acts)]


static func actions(list: Array[EnemyActionData]) -> String:
	var out := PackedStringArray()
	for a in list:
		out.append("・" + EnemyText.action(a))
	return "\n".join(out)


func _head(text: String) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = 6
	_page.add_child(gap)
	_text(text, &"heading", GameTheme.GOLD)


func _text(text: String, kind: StringName, color: Color) -> void:
	if text == "":
		return
	var l := GameTheme.label(text, kind, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.add_child(l)


# ---------------------------------------------------------------- 操作

func _process(delta: float) -> void:
	if not visible or _cam == null:
		return
	_idle += delta
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	var spin := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)) + (stick.x if absf(stick.x) > 0.2 else 0.0)
	var pull := float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)) + (stick.y if absf(stick.y) > 0.2 else 0.0)
	if spin != 0.0 or pull != 0.0:
		_idle = 0.0
	_yaw += spin * delta * 2.2 + (delta * 0.25 if _idle > 4.0 else 0.0)
	zoom(pull * delta * 5.0)
	_turn.rotation.y = _yaw
	# 中央の空きに置くため、視線の先を少しずらす（左の一覧より右の記録のほうが広い）
	var mid := Vector3(0.0, 0.24 + HEIGHT * 0.50, 0.0)
	var from := mid + Vector3(0.0, sin(_tilt), cos(_tilt)) * _dist
	_cam.position = from + Vector3(0.10 * _dist * 0.35, 0, 0)
	_cam.look_at(mid + Vector3(0.10 * _dist * 0.35, -0.03 * _dist, 0), Vector3.UP)


func zoom(amount: float) -> void:
	_dist = clampf(_dist + amount, ZOOM.x, ZOOM.y)


func turn(by: Vector2) -> void:
	_idle = 0.0
	_yaw += by.x
	_tilt = clampf(_tilt + by.y, -0.06, 0.75)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT: _drag = event.pressed
			MOUSE_BUTTON_WHEEL_UP: zoom(-0.5)
			MOUSE_BUTTON_WHEEL_DOWN: zoom(0.5)
		_idle = 0.0
		accept_event()
	elif event is InputEventMouseMotion and _drag:
		turn(event.relative * Vector2(0.010, 0.006))
		accept_event()


## 開いている間は、下の画面へキーを渡さない。
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B:
		close()
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey):
		return
	var code := (event as InputEventKey).physical_keycode
	if event.pressed and code in [KEY_UP, KEY_DOWN]:
		var next := clampi(selected + (1 if code == KEY_DOWN else -1), 0, _rows.size() - 1)
		_rows[next].grab_focus()
	if event.pressed and not event.echo:
		if code in [KEY_ESCAPE, KEY_B]:
			close()
		elif code == KEY_SPACE:
			_act()
	get_viewport().set_input_as_handled()

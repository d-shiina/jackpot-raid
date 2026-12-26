class_name CharacterSelectScreen
extends Control
## 主人公を選ぶ画面（タイトル → ここ → 出発の準備）。左に 3D の本人、右に性能。性能は CharacterKit を読んで写すだけ。
## ← → で選ぶ、Enter で決める、V で必殺技をもう 1 度見る、Esc でもどる（ゲームパッドは十字キー・A・X・B）。

signal chosen(id: StringName)
signal canceled

const DIFFICULTY := ["", "やさしい", "ふつう", "むずかしい"]
const PANEL_WIDTH := 830.0
## 性能の行の間。説明が長くて枠に入らないときは、LINE_GAP_MIN まで詰める。
const LINE_GAP := 12
const LINE_GAP_MIN := 3
const SYMBOLS: SymbolSet = preload("res://data/symbol_set.tres")

var stage: CharacterStage3D
var index := 0
## 永続の所持品（武器と心得の解放と、選んだもの）。null なら初期の装備だけを見せる。
var collection: Collection
## いま変えている枠（↑ ↓ で選び、Z / C で替える）。
var _slot: StringName = CharacterGear.WEAPON
## 次のランの深度。踏破するまでは選べない（札も出さない）。
var depth := 0
var depth_picker: DepthPicker
## 見ている装備（解放前のものも見られるが、選んだことにはならない）。{ 枠: 番号 }
var _shown := {}

var _symbols: SymbolSet
var _atlas: SymbolAtlas
var _panel: OrnamentPanel
var _info: VBoxContainer
var _tabs: Array[Button] = []
var _transition: ScreenTransition
var _auto: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


## 初めて開くときに組み立てる（3D があるので、使わないあいだは作らない）。
func _build() -> void:
	_atlas = SymbolAtlas.build(_symbols)
	stage = CharacterStage3D.new()
	add_child(stage)
	var title := GameTheme.label("主人公を選ぶ", &"title", GameTheme.HILITE)
	title.position = Vector2(56, 40)
	title.add_theme_color_override("font_outline_color", Color(0.02, 0.06, 0.08, 0.9))
	title.add_theme_constant_override("outline_size", 8)
	add_child(title)
	_panel = OrnamentPanel.make(&"panel", Vector2(38, 30), true)
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_panel.offset_left = -PANEL_WIDTH - 48
	_panel.offset_right = -48
	_panel.offset_top = 48
	_panel.offset_bottom = -124
	_info = VBoxContainer.new()
	_info.add_theme_constant_override("separation", LINE_GAP)
	_info.minimum_size_changed.connect(_fit_lines)
	_panel.add_child(_info)
	# 左下: 顔の札
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 18)
	add_child(tabs)
	tabs.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	tabs.grow_vertical = Control.GROW_DIRECTION_BEGIN
	tabs.position += Vector2(56, -96)
	for i in PlayerCharacter3D.open_count():
		var d: CharacterData = load(PlayerCharacter3D.ROSTER[i])
		var b := FantasyButton.make(CharacterKit.load_id(d.id).job, select.bind(i))
		b.focus_mode = Control.FOCUS_NONE
		b.icon = d.portrait
		b.custom_minimum_size = Vector2(300, 92)
		tabs.add_child(b)
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 72)
		b.add_theme_font_size_override("font_size", GameTheme.SIZE_HEADING)
		b.add_theme_color_override("icon_normal_color", Color.WHITE)
		b.add_theme_color_override("icon_hover_color", Color.WHITE)
		b.add_theme_color_override("icon_pressed_color", Color.WHITE)
		_tabs.append(b)
	var hint := GameTheme.label("← →　主人公　　↑ ↓　武器・心得・深度の枠　　Z / C　替える　　V　必殺技　　Enter　決める", &"note", GameTheme.SUB)
	add_child(hint)
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint.position += Vector2(56, -28)
	# 右下: 操作
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 16)
	bar.alignment = BoxContainer.ALIGNMENT_END
	add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.position += Vector2(-48, -34)
	for spec: Array in [["もどる", cancel, false], ["必殺技を見る", preview, false], ["この主人公で始める", confirm, true]]:
		var b := FantasyButton.make(spec[0], spec[1], spec[2])
		b.focus_mode = Control.FOCUS_NONE
		bar.add_child(b)
	_transition = ScreenTransition.new()
	add_child(_transition)


func open(id: StringName) -> void:
	if stage != null and _tabs.size() != PlayerCharacter3D.open_count():   # 隠しキャラが増えた
		for c in get_children():
			remove_child(c)
			c.queue_free()
		_tabs.clear()
		depth_picker = null
		stage = null
	if stage == null:
		_symbols = SYMBOLS
		_build()
	visible = true
	index = 0
	for i in PlayerCharacter3D.open_count():
		if stage.heroes[i].data.id == id:
			index = i
	_shown.clear()
	_make_depth()
	stage.pick(index, true)
	_show_info()
	_transition.reveal()
	_auto_preview(1.0)


## 深度の札。左下、顔の札のすぐ上。
func _make_depth() -> void:
	if depth_picker != null:
		depth_picker.queue_free()
		depth_picker = null
	var top := collection.open_depth((load("res://data/run_rules.tres") as RunRules).depth_max) if collection != null else 0
	depth = clampi(depth, 0, top)
	if _slot == &"depth" and top == 0:
		_slot = CharacterGear.WEAPON
	if top == 0:
		return
	depth_picker = DepthPicker.create(top, depth)
	depth_picker.changed.connect(func(d: int) -> void: depth = d)
	add_child(depth_picker)
	depth_picker.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	depth_picker.grow_vertical = Control.GROW_DIRECTION_BEGIN
	depth_picker.position += Vector2(56, -206)
	_mark_depth()


func _mark_depth() -> void:
	if depth_picker != null:
		depth_picker.focused = _slot == &"depth"
		depth_picker.refresh()


func close() -> void:
	visible = false
	if _auto:
		_auto.kill()
	if stage != null:
		stage.stop()


func select(i: int) -> void:
	i = posmod(i, PlayerCharacter3D.open_count())
	if i == index:
		preview()
		return
	index = i
	_shown.clear()
	AudioManager.play(&"ui_select")
	stage.pick(index)
	_show_info()
	_auto_preview(0.75)


## 選んだら、少し間を置いて必殺技を見せる。
func _auto_preview(delay: float) -> void:
	if _auto:
		_auto.kill()
	_auto = create_tween()
	_auto.tween_callback(preview).set_delay(delay)


func preview() -> void:
	if _auto:
		_auto.kill()
	stage.show_ultimate(_kit().ultimate.style)


func confirm() -> void:
	AudioManager.play(&"ui_select")
	var id := stage.heroes[index].data.id
	close()
	chosen.emit(id)


func cancel() -> void:
	AudioManager.play(&"ui_cancel")
	close()
	canceled.emit()


## 選んだ武器を付けたあとの性能（説明も武器に合わせて替わる）。
func _kit() -> CharacterKit:
	return CharacterKit.load_id(stage.heroes[index].data.id).with_gear(_gear(CharacterGear.WEAPON), _gear(CharacterGear.CREED))


func _gear(slot: StringName) -> CharacterGear:
	var hero := stage.heroes[index].data.id
	if collection == null:
		return CharacterGearTable.table().pick(hero, slot, &"", [])
	return collection.chosen_gear(hero, slot)


## 枠 slot の装備を替える。まだ解放していないものは、条件だけ見せる。
func cycle_gear(slot: StringName, step: int) -> void:
	var hero := stage.heroes[index].data.id
	var list := CharacterGearTable.table().list(hero, slot)
	_slot = slot
	_shown[slot] = posmod(int(_shown.get(slot, list.find(_gear(slot)))) + step, list.size())
	var g := list[_shown[slot]]
	if collection != null and _unlocked(g):
		collection.choose_gear(hero, slot, g.id)
		AudioManager.play(&"ui_select")
	else:
		AudioManager.play(&"ui_cancel")
	_show_info(false)


func _unlocked(g: CharacterGear) -> bool:
	return g.unlock.is_empty() or (collection != null and collection.gear.has(g.id))


## 枠 1 つの行: ◀ 名前 ▶ と、得るもの・失うもの（解放前は条件）。
func _gear_row(slot: StringName, caption: String, ink: Color) -> void:
	var list := CharacterGearTable.table().list(stage.heroes[index].data.id, slot)
	var at := int(_shown.get(slot, list.find(_gear(slot))))
	var g := list[at]
	var open := _unlocked(g)
	var h := _row(10)
	var c := _caption(("▸ " if slot == _slot else "　") + caption)
	c.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(c)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	v.add_child(top)
	for step: int in [-1, 1]:
		var b := Button.new()
		b.text = "◀" if step < 0 else "▶"
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_color_override("font_color", GameTheme.GOLD)
		b.custom_minimum_size = Vector2(38, 28)
		b.pressed.connect(cycle_gear.bind(slot, step))
		top.add_child(b)
		if step < 0:
			var name_label := GameTheme.label(g.display_name, &"heading", ink if open else GameTheme.SUB)
			name_label.custom_minimum_size.x = 210
			name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			top.add_child(name_label)
	top.add_child(GameTheme.label("%d / %d" % [at + 1, list.size()] + ("" if open else "　未解放"), &"note", GameTheme.SUB))
	var text := "＋ %s　／　− %s" % [g.gain_text, g.cost_text] if open else "解放の条件：%s\n%s" % [g.unlock_text, "＋ " + g.gain_text]
	var l := GameTheme.label(text, &"note", GameTheme.TEXT if open else GameTheme.SUB)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.y = 46
	v.add_child(l)


# ---- 性能 ----

func _show_info(fade: bool = true) -> void:
	for i in _tabs.size():
		_tabs[i].modulate = Color.WHITE if i == index else Color(0.58, 0.64, 0.68)
		_tabs[i].add_theme_stylebox_override("normal", GameTheme.patch("button_hover" if i == index else "button_normal", 14, 12, Vector2(20, 8)))
	for c in _info.get_children():
		_info.remove_child(c)
		c.queue_free()
	var d := stage.heroes[index].data
	var k := _kit()
	var ink := d.color.lerp(Color.WHITE, 0.45)
	var head := _row(20)
	head.add_child(GameTheme.label(k.job, &"title", ink))
	var full := GameTheme.label(d.display_name if d.display_name != k.job else "", &"body", GameTheme.SUB)   # 職業名と同じなら 2 回書かない
	full.size_flags_vertical = Control.SIZE_SHRINK_END
	full.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(full)
	var stats := _row(14)
	stats.add_child(_icon(GameTheme.icon("heart"), 34, Color("FF8A78")))
	stats.add_child(GameTheme.label("HP %d" % k.max_hp, &"heading"))
	stats.add_child(_gap(26))
	stats.add_child(GameTheme.label("難易度", &"body", GameTheme.SUB))
	stats.add_child(GameTheme.label("★".repeat(k.difficulty) + "☆".repeat(3 - k.difficulty) + "　" + DIFFICULTY[clampi(k.difficulty, 0, 3)], &"body", GameTheme.HILITE))
	_text(k.play_text)
	_rule()
	_block("固有能力", k.ability.display_name, k.ability.description, ink)
	_block("必殺技", k.ultimate.display_name, k.ultimate.description, ink)
	_block("PERFECT", "", k.perfect_text, ink)
	_rule()
	var fav := _row(10)
	fav.add_child(_caption("得意絵柄"))
	for s in k.favored:
		fav.add_child(_symbol(s, 46))
	fav.add_child(_gap(8))
	fav.add_child(GameTheme.label(_power_text(k), &"note", GameTheme.SUB))
	var reel := _row(6)
	reel.add_child(_caption("初期リール"))
	for pair: Array in _reel_counts(k):
		reel.add_child(_symbol(pair[0], 46 if pair[0] in k.favored else 38))
		var n := GameTheme.label("×%d" % pair[1], &"note", GameTheme.HILITE if pair[0] in k.favored else GameTheme.SUB)
		n.custom_minimum_size.x = 44
		reel.add_child(n)
	_rule()
	_gear_row(CharacterGear.WEAPON, "武器", ink)
	_gear_row(CharacterGear.CREED, "心得", ink)
	_info.modulate.a = 1.0
	if not fade:
		return
	_info.modulate.a = 0.0
	create_tween().tween_property(_info, "modulate:a", 1.0, GameTheme.PANEL_TIME)


## 枠が伸びて下のボタンに重ならないように、入りきらない分だけ行の間を詰める。
func _fit_lines() -> void:
	var gaps := _info.get_child_count() - 1
	if gaps < 1:
		return
	var now := _info.get_theme_constant("separation")
	var need := _info.get_combined_minimum_size().y
	var frame := _panel.get_combined_minimum_size().y - need
	var room := size.y + _panel.offset_bottom - _panel.offset_top - frame
	var over := need + (LINE_GAP - now) * gaps - room
	var gap := clampi(LINE_GAP - ceili(maxf(over, 0.0) / gaps), LINE_GAP_MIN, LINE_GAP)
	if gap != now:
		_info.add_theme_constant_override("separation", gap)


func _row(gap: int) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	_info.add_child(h)
	return h


func _caption(text: String) -> Label:
	var l := GameTheme.label(text, &"note", GameTheme.GOLD)
	l.custom_minimum_size.x = 104
	return l


func _gap(width: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.x = width
	return c


func _icon(tex: Texture2D, side: float, tint: Color = Color.WHITE) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	t.custom_minimum_size = Vector2(side, side)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.modulate = tint
	return t


## リールと同じ絵柄を、丸い札で。
func _symbol(symbol: StringName, side: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(side, side)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	c.draw.connect(func() -> void: StockPanel.draw_symbol(c, _atlas, _symbols, symbol, Rect2(Vector2.ZERO, c.custom_minimum_size)))
	return c


func _text(text: String, parent: Control = null) -> Label:
	var l := GameTheme.label(text, &"body", GameTheme.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(parent if parent != null else _info).add_child(l)
	return l


func _rule() -> void:
	var r := ColorRect.new()
	r.color = Color(GameTheme.GOLD, 0.30)
	r.custom_minimum_size.y = 1
	_info.add_child(r)


## 見出し（能力の種類）、名前、説明。
func _block(kind: String, title: String, text: String, ink: Color) -> void:
	var h := _row(10)
	var c := _caption(kind)
	c.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(c)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	if title != "":
		v.add_child(GameTheme.label(title, &"heading", ink))
	_text(text, v)


## 役ごとの得手不得手（例: 盾 +20%　雷 −30%）。
func _power_text(k: CharacterKit) -> String:
	var parts := PackedStringArray()
	for s: StringName in k.role_power:
		var v: int = k.role_power[s]
		if v != 0:
			parts.append("%s %s%d%%" % [_symbols.get_symbol(s).display_name, "+" if v > 0 else "−", absi(v)])
	return "　".join(parts)


## 初期リールの絵柄の数（3 本の合計、多い順。ブランクとボーナスは数えない）。
func _reel_counts(k: CharacterKit) -> Array:
	var count := {}
	for strip in k.strips:
		for s in strip.symbols:
			if s in [&"sword", &"shield", &"bolt", &"gem", &"heart", &"skull"]:
				count[s] = int(count.get(s, 0)) + 1
	var list: Array = count.keys().map(func(s: StringName) -> Array: return [s, count[s]])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	return list


# ---- 入力 ----

func _swap_slot(step: int) -> void:
	var list: Array[StringName] = [CharacterGear.WEAPON, CharacterGear.CREED]
	if depth_picker != null:
		list.append(&"depth")
	_slot = list[posmod(list.find(_slot) + step, list.size())]
	AudioManager.play(&"ui_select")
	_show_info(false)
	_mark_depth()


## Z / C: いまの枠の中身を替える。
func _cycle(step: int) -> void:
	if _slot == &"depth":
		depth_picker.cycle(step)
	else:
		cycle_gear(_slot, step)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_pressed() or event.is_echo():
		return
	var act := Callable()
	if event is InputEventKey:
		match (event as InputEventKey).physical_keycode:
			KEY_LEFT, KEY_A: act = select.bind(index - 1)
			KEY_RIGHT, KEY_D: act = select.bind(index + 1)
			KEY_V: act = preview
			KEY_UP, KEY_W: act = _swap_slot.bind(-1)
			KEY_DOWN, KEY_S: act = _swap_slot.bind(1)
			KEY_Z: act = _cycle.bind(-1)
			KEY_C: act = _cycle.bind(1)
			KEY_ENTER, KEY_KP_ENTER: act = confirm
			KEY_BACKSPACE, KEY_ESCAPE: act = cancel
	elif event is InputEventJoypadButton:
		match (event as InputEventJoypadButton).button_index:
			JOY_BUTTON_DPAD_LEFT: act = select.bind(index - 1)
			JOY_BUTTON_DPAD_RIGHT: act = select.bind(index + 1)
			JOY_BUTTON_X: act = preview
			JOY_BUTTON_DPAD_UP: act = _swap_slot.bind(-1)
			JOY_BUTTON_DPAD_DOWN: act = _swap_slot.bind(1)
			JOY_BUTTON_LEFT_SHOULDER: act = _cycle.bind(-1)
			JOY_BUTTON_RIGHT_SHOULDER: act = _cycle.bind(1)
			JOY_BUTTON_A: act = confirm
			JOY_BUTTON_B: act = cancel
	if act.is_valid():
		get_viewport().set_input_as_handled()
		act.call()

class_name LoadoutScreen
extends Control
## 出発の準備（D-132）: 5 部位の編成を選び、足りない装備をここで作る。左の整備台の祭壇に、選んだ装備がそのまま付く。
## 編成はキャラクターごとに残るので、いつもどおりなら Enter の 1 回で出発できる。
## ↑ ↓ 部位、← → 装備、C 作る、1〜3 編成、Enter 出発、Esc もどる。ランの中では見るだけ（open_view）。

signal departed
signal canceled
## 付け替えた・作った（保存の合図）。
signal changed
## 見せる装備が変わった（整備台の祭壇へ付ける）。
signal shown(loadout: Loadout)

const WIDTH := 1010.0
const SLOT_NAMES := {&"cabinet": "筐体", &"lever": "起動核", &"button_left": "左ボタン", &"button_center": "中ボタン", &"button_right": "右ボタン", &"core_board": "魔導基板"}
const STAGE_NAMES := ["はじめから", "第 2 幕から", "第 3 幕から"]
const RARITY := {&"common": Color("c2d3d4"), &"uncommon": Color("69edc7"), &"rare": Color("85ceff"), &"epic": Color("d5adff"), &"legendary": Color("ffd87c"), &"cursed": Color("ff897b")}

var collection: Collection
var catalog: EquipmentCatalog
var rules: EquipmentRules
var hero: StringName
## 見ている装備の並び（部位ごと）と番号。持っていない物は見るだけで、編成には入らない。
var lists := {}
var at := {}
var slot: StringName = &"cabinet"
## ランの中で見ているだけか。
var viewing := false
## 真の間は操作を受けない（設定メニューが手前にあるとき）。
var blocked: Callable = func() -> bool: return false

var _run_loadout: Loadout
var _panel: OrnamentPanel
var _box: VBoxContainer
var _title: Label
var _hint: Label
var _bar: HBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_title = GameTheme.label("", &"title", GameTheme.HILITE)
	_title.position = Vector2(56, 40)
	_title.add_theme_color_override("font_outline_color", Color(0.02, 0.06, 0.08, 0.9))
	_title.add_theme_constant_override("outline_size", 8)
	add_child(_title)
	_panel = OrnamentPanel.make(&"panel", Vector2(34, 26), true)
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_panel.offset_left = -WIDTH - 40
	_panel.offset_right = -40
	_panel.offset_top = 36
	_panel.offset_bottom = -112
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 8)
	_panel.add_child(_box)
	_hint = GameTheme.label("", &"note", GameTheme.SUB)
	add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.position += Vector2(56, -34)
	_bar = HBoxContainer.new()
	_bar.add_theme_constant_override("separation", 16)
	add_child(_bar)
	_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bar.position += Vector2(-40, -30)


func open(p_hero: StringName, p_collection: Collection, p_catalog: EquipmentCatalog, p_rules: EquipmentRules, go_text: String = "出発") -> void:
	hero = p_hero
	collection = p_collection
	catalog = p_catalog
	rules = p_rules
	viewing = false
	slot = &"cabinet"
	visible = true
	_title.text = "出発の準備"
	_hint.text = "↑ ↓　部位　　← →　装備　　C　作る　　1 〜 %d　編成　　Enter　%s" % [rules.preset_count, go_text]
	_buttons([["もどる", cancel, false], [go_text, depart, true]])
	_load_lists()


## ランの途中で、付けている装備と覚醒の段階を見る。
func open_view(loadout: Loadout) -> void:
	viewing = true
	_run_loadout = loadout
	catalog = loadout.catalog
	rules = loadout.rules
	if not rules.slots.has(slot):
		slot = &"cabinet"
	visible = true
	_title.text = "いまの装備"
	_hint.text = "↑ ↓　部位　　Esc　もどる　　覚醒は幕を進めると自動で開く"
	_buttons([["もどる", cancel, true]])
	_draw_all()


func close() -> void:
	visible = false


func depart() -> void:
	close()
	departed.emit()


func cancel() -> void:
	AudioManager.play(&"ui_cancel")
	close()
	canceled.emit()


func _buttons(specs: Array) -> void:
	for c in _bar.get_children():
		c.queue_free()
	for s: Array in specs:
		var b := FantasyButton.make(s[0], s[1], s[2])
		b.focus_mode = Control.FOCUS_NONE
		_bar.add_child(b)


## 部位ごとの並び: 持っている物 → 作れる物 → 設計図だけある物。
func _load_lists() -> void:
	var worn := collection.worn(hero, catalog, rules)
	for s: StringName in _slots():
		var ids: Array[StringName] = []
		for id in catalog.ids:
			var e := catalog.get_item(id)
			if e.slot_kind == rules.slot_kind_of(s) and (collection.has_item(rules, id) or collection.blueprints.has(id)):
				ids.append(id)
		ids.sort_custom(func(a: StringName, b: StringName) -> bool: return _rank(a) < _rank(b))
		lists[s] = ids
		at[s] = maxi(ids.find(worn.get(s, &"")), 0)
	_draw_all()


func _rank(id: StringName) -> int:
	var tier := 0 if collection.has_item(rules, id) else (100 if collection.can_craft(catalog.get_item(id)) else 200)
	return tier + catalog.ids.find(id)


func _slots() -> Array[StringName]:
	var out := rules.upgradable_slots.duplicate()
	if viewing:
		if _run_loadout.equipped(&"core_board") != null:
			out.append(&"core_board")
	return out


## いま見せている装備。
func shown_id(s: StringName) -> StringName:
	if viewing:
		var e := _run_loadout.equipped(s)
		return e.id if e != null else &""
	var ids: Array = lists[s]
	return ids[at[s]] if not ids.is_empty() else &""


func _owned(id: StringName) -> bool:
	return viewing or collection.has_item(rules, id)


func pick_slot(s: StringName) -> void:
	if s == slot:
		return
	slot = s
	AudioManager.play(&"ui_select")
	_draw_all()


func move_slot(step: int) -> void:
	var all := _slots()
	pick_slot(all[posmod(all.find(slot) + step, all.size())])


## 部位の装備を替える。持っている物なら、その場で編成に入る。
func cycle(step: int) -> void:
	if viewing or (lists[slot] as Array).size() < 2:
		return
	at[slot] = posmod(int(at[slot]) + step, (lists[slot] as Array).size())
	AudioManager.play(&"ui_select")
	_wear()
	_draw_all()


func _wear() -> void:
	if collection.wear(hero, slot, shown_id(slot), catalog, rules):
		changed.emit()


## 見ている装備を作り、そのまま付ける。
func craft() -> void:
	var id := shown_id(slot)
	if viewing or id == &"" or _owned(id):
		return
	if not collection.craft(catalog.get_item(id)).ok:
		AudioManager.play(&"ui_cancel")
		return
	AudioManager.play(&"equip_upgrade")
	_wear()
	_load_lists()
	at[slot] = (lists[slot] as Array).find(id)
	changed.emit()
	_draw_all()


func use_preset(n: int) -> void:
	if viewing or n >= rules.preset_count or n == collection.preset_in_use(hero):
		return
	collection.use_preset(hero, n, rules)
	AudioManager.play(&"ui_select")
	changed.emit()
	_load_lists()


## 見せている装備を付けた Loadout（効果の説明と、整備台の祭壇の見た目に使う）。
func preview() -> Loadout:
	if viewing:
		return _run_loadout
	var lo := Loadout.new(rules, catalog)
	lo.hero = hero
	for s in rules.upgradable_slots:
		var id := shown_id(s)
		if id != &"":
			lo.equip(lo.add_item(id), s)
	return lo


# ---------------------------------------------------------------- 描画

func _draw_all() -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	var lo := preview()
	shown.emit(lo)
	if not viewing:
		var tabs := HBoxContainer.new()
		tabs.add_theme_constant_override("separation", 12)
		_box.add_child(tabs)
		for i in rules.preset_count:
			var b := FantasyButton.make("編成 %d" % (i + 1), use_preset.bind(i), i == collection.preset_in_use(hero))
			b.focus_mode = Control.FOCUS_NONE
			tabs.add_child(b)
	for s: StringName in _slots():
		_row(s)
	_detail()
	_box.add_child(_rule())
	var shape := lo.set_counts()
	var names := PackedStringArray()
	for sid: StringName in shape:
		if int(shape[sid]) >= 2:
			names.append("%s %d" % [catalog.sets[sid].display_name, int(shape[sid])])
	_text("戦い方　" + ("　＋　".join(names) if not names.is_empty() else "シリーズなし（装備ごとの力）"), GameTheme.SIZE_BODY, GameTheme.HILITE)
	for g: Dictionary in lo.growth_view():
		var on: bool = not viewing or g.open
		var head := "第 %d 段　%s" % [int(g.stage) + 1, STAGE_NAMES[int(g.stage)]] + ("" if on else "　（まだ眠っている）")
		_text(head, GameTheme.SIZE_NOTE, GameTheme.MANA if on else GameTheme.SUB)
		for l: String in g.lines:
			_text("・" + l, GameTheme.SIZE_NOTE, GameTheme.TEXT if on else GameTheme.SUB)
		if (g.lines as PackedStringArray).is_empty():
			_text("・部位の力が 1 段強くなる" if int(g.stage) > 0 else "・装備ごとの力だけ", GameTheme.SIZE_NOTE, GameTheme.SUB)


func _rule() -> Control:
	var r := HudRule.new()
	r.custom_minimum_size = Vector2(0, 14)
	return r


func _text(text: String, size_px: int, ink: Color) -> void:
	var l := GameTheme.label(text, &"body", ink)
	l.add_theme_font_size_override("font_size", size_px)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_constant_override("line_spacing", 0)
	_box.add_child(l)


## 部位の 1 行: 部位の名前 ◀ 装備 ▶ シリーズ。
func _row(s: StringName) -> void:
	var on := s == slot
	var id := shown_id(s)
	var d := catalog.describe(id)
	var own := id != &"" and _owned(id)
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 46
	b.set_meta("slot", s)
	for st: String in ["normal", "hover", "pressed"]:
		var p := StyleBoxFlat.new()
		p.bg_color = Color("174650") if on else (Color("123840") if st == "hover" else Color("0c2229"))
		p.border_color = GameTheme.HILITE if on else Color(GameTheme.GOLD, 0.35)
		p.set_border_width_all(1)
		p.border_width_left = 5 if on else 1
		p.set_corner_radius_all(6)
		b.add_theme_stylebox_override(st, p)
	b.pressed.connect(pick_slot.bind(s))
	_box.add_child(b)
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 12)
	b.add_child(h)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 18
	h.offset_right = -10
	var cap := GameTheme.label(SLOT_NAMES[s], &"note", GameTheme.SUB)
	cap.custom_minimum_size.x = 96
	h.add_child(cap)
	var many: bool = not viewing and (lists[s] as Array).size() > 1
	if many:
		h.add_child(_arrow("◀", s, -1))
	var name_label := GameTheme.label(str(d.get("label", "なし")), &"body", RARITY.get(d.get("rarity", &"common"), GameTheme.TEXT) if own else GameTheme.SUB)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if many else HORIZONTAL_ALIGNMENT_LEFT
	h.add_child(name_label)
	if many:
		h.add_child(_arrow("▶", s, 1))
	var tag := GameTheme.label(str(d.get("set_label", "")) if own else "未制作", &"note", GameTheme.GOLD if own else GameTheme.BAD)
	tag.custom_minimum_size.x = 150
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(tag)


func _arrow(text: String, s: StringName, step: int) -> Button:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(48, 40)
	b.add_theme_font_size_override("font_size", GameTheme.SIZE_BODY)
	b.add_theme_color_override("font_color", GameTheme.GOLD)
	b.add_theme_color_override("font_hover_color", GameTheme.HILITE)
	b.pressed.connect(func() -> void:
		slot = s
		cycle(step))
	return b


## 選んでいる部位の説明と、作るときの素材。
func _detail() -> void:
	var id := shown_id(slot)
	if id == &"":
		return
	var e := catalog.get_item(id)
	_text(e.description, GameTheme.SIZE_NOTE, GameTheme.TEXT)
	if _owned(id):
		return
	var need := PackedStringArray()
	for m: StringName in e.recipe:
		need.append("%s %d / %d" % [rules.material_names.get(m, String(m)), int(collection.materials.get(m, 0)), int(e.recipe[m])])
	var ok := collection.can_craft(e)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	_box.add_child(h)
	var b := FantasyButton.make("作る（C）", craft, true)
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = not ok
	h.add_child(b)
	h.add_child(GameTheme.label("素材　" + "　".join(need) + ("" if ok else "　足りない分は幕の主が落とす"), &"note", GameTheme.GOOD if ok else GameTheme.BAD))


# ---------------------------------------------------------------- 入力

func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or blocked.call() or not event.is_pressed() or event.is_echo():
		return
	var act := Callable()
	if event is InputEventKey:
		var code := (event as InputEventKey).physical_keycode
		match code:
			KEY_UP, KEY_W: act = move_slot.bind(-1)
			KEY_DOWN, KEY_S: act = move_slot.bind(1)
			KEY_LEFT, KEY_A: act = cycle.bind(-1)
			KEY_RIGHT, KEY_D: act = cycle.bind(1)
			KEY_C: act = craft
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: act = cancel if viewing else depart
			KEY_ESCAPE, KEY_BACKSPACE: act = cancel
			KEY_1, KEY_2, KEY_3: act = use_preset.bind(code - KEY_1)
	elif event is InputEventJoypadButton:
		match (event as InputEventJoypadButton).button_index:
			JOY_BUTTON_DPAD_UP: act = move_slot.bind(-1)
			JOY_BUTTON_DPAD_DOWN: act = move_slot.bind(1)
			JOY_BUTTON_DPAD_LEFT: act = cycle.bind(-1)
			JOY_BUTTON_DPAD_RIGHT: act = cycle.bind(1)
			JOY_BUTTON_X: act = craft
			JOY_BUTTON_A: act = cancel if viewing else depart
			JOY_BUTTON_B: act = cancel
	if act.is_valid():
		get_viewport().set_input_as_handled()
		act.call()

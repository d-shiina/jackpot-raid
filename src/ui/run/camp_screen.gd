class_name CampScreen
extends Control
## 野営地（休憩所）の画面。3D の焚き火を画面中央に、下に 休息・鍛錬・整備・リール調整 の 4 つのアクションを横並び。
## 選ぶと、その上に効果と回復量のプレビューが出る。カードを押す（または決定）で確定。
## 3D の情景（Diorama3D）とは「どの情景を出すか」だけでつながる。モデルを差し替えても配置は変わらない。
## 結果は決めない: 何を選んだかを signal で渡すだけ。

signal action_chosen(kind: StringName)
signal leave_requested

const NAMES := {&"heal": ["休息", "rest"], &"upgrade": ["鍛錬", "train"], &"forge": ["整備", "maintain"], &"arrange": ["リール調整", "reel"]}
const SLOT_NAMES := {&"cabinet": "筐体", &"core_board": "魔導基板", &"lever": "起動核",
	&"button_left": "左ボタン", &"button_center": "中ボタン", &"button_right": "右ボタン"}

var run: RunState

var _diorama: Diorama3D
var _hud: GameHUD
var _cards: HBoxContainer
var _preview: OrnamentPanel
var _preview_title: Label
var _preview_body: RichTextLabel
var _hp_row: HBoxContainer
var _hp_bar: HpPreview
var _hp_text: Label
var _leave: FantasyButton
var _transition: ScreenTransition
var _by_kind: Dictionary = {}
var _selected: StringName = &""
var _shown := false
const HINT := "← →　選ぶ　　　Enter / クリック　決める　　　Esc　立ち去る"
var _hint: Label
## 立ち去る確認を出しているか。
var _leaving := false
## 真を返す間はキーを受けない（設定メニューが上に出ているとき）。
var blocked := func() -> bool: return false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_diorama = Diorama3D.new()
	add_child(_diorama)
	var fade := TextureRect.new()
	fade.texture = GameTheme.texture("fade_bottom")
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.stretch_mode = TextureRect.STRETCH_SCALE
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fade)
	fade.anchor_left = 0.0
	fade.anchor_right = 1.0
	fade.anchor_top = 1.0
	fade.anchor_bottom = 1.0
	fade.offset_left = 0.0
	fade.offset_right = 0.0
	fade.offset_top = -520.0
	fade.offset_bottom = 0.0
	_hud = GameHUD.new()
	add_child(_hud)
	# 下: プレビューと 4 つのアクション（中央寄せ）
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	column.grow_vertical = Control.GROW_DIRECTION_BEGIN
	column.offset_left = 48
	column.offset_right = -48
	column.offset_bottom = -104
	column.add_theme_constant_override("separation", 24)
	column.alignment = BoxContainer.ALIGNMENT_END
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	_preview = OrnamentPanel.make(&"panel", Vector2(36, 22), true)
	_preview.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_preview.custom_minimum_size = Vector2(880, 0)
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_preview)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 10)
	_preview.add_child(pv)
	_preview_title = GameTheme.label("", &"heading", GameTheme.HILITE)
	pv.add_child(_preview_title)
	_preview_body = RichTextLabel.new()
	_preview_body.bbcode_enabled = true
	_preview_body.fit_content = true
	_preview_body.scroll_active = false
	_preview_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_body.add_theme_font_override("normal_font", GameTheme.sans())
	_preview_body.add_theme_font_override("bold_font", GameTheme.sans(true))
	_preview_body.add_theme_font_size_override("normal_font_size", GameTheme.SIZE_BODY)
	_preview_body.add_theme_font_size_override("bold_font_size", GameTheme.SIZE_BODY)
	_preview_body.add_theme_color_override("default_color", GameTheme.TEXT)
	pv.add_child(_preview_body)
	_hp_row = HBoxContainer.new()
	_hp_row.add_theme_constant_override("separation", 18)
	pv.add_child(_hp_row)
	_hp_bar = HpPreview.new()
	_hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hp_row.add_child(_hp_bar)
	_hp_text = GameTheme.label("", &"number", GameTheme.GOOD)
	_hp_row.add_child(_hp_text)
	_cards = HBoxContainer.new()
	_cards.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards.add_theme_constant_override("separation", 22)
	_cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_cards)
	# 最下段: 左に操作の案内、右に「立ち去る」
	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.offset_left = 48
	bar.offset_right = -48
	bar.offset_bottom = -22
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	_hint = GameTheme.label(HINT, &"note", GameTheme.SUB)
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.size_flags_vertical = Control.SIZE_SHRINK_END
	bar.add_child(_hint)
	_leave = FantasyButton.make("立ち去る", func() -> void: leave_requested.emit(), false, "leave")
	bar.add_child(_leave)
	_transition = ScreenTransition.new()
	add_child(_transition)


## RunState を読んで描き直す。
func show_camp(p_run: RunState) -> void:
	run = p_run
	_ask_leave(false)
	_diorama.show_theme(&"camp", true)
	_hud.set_title("焚き火の野営地", "第 %d 幕　　火のそばでできることは、ひとつだけ" % run.act)
	_hud.set_stats(run.hp, run.max_hp, run.gold)
	for c in _cards.get_children():
		_cards.remove_child(c)
		c.queue_free()
	_by_kind.clear()
	var first: ActionCard = null
	var index := 0
	for opt: Dictionary in run.rest_options():
		index += 1
		var kind: StringName = opt.kind
		var def: Array = NAMES.get(kind, [str(opt.label), "rest"])
		var on: bool = opt.get("enabled", true)
		var card := ActionCard.make(def[0], _caption(kind, on), def[1], str(index), on)
		card.custom_minimum_size = Vector2(420, 150)
		card.focused.connect(_select.bind(kind))
		card.chosen.connect(func() -> void: action_chosen.emit(kind))
		_cards.add_child(card)
		_by_kind[kind] = card
		if on and first == null:
			first = card
	_selected = &""
	if first != null:
		GameTheme.focus_later(first)
	else:
		_preview_title.text = "ここでできることは、もうない"
		_preview_body.text = "先へ進もう。"
		_hp_row.visible = false
		GameTheme.focus_later(_leave)
	if not _shown:
		_shown = true
		_transition.reveal()
		_preview.appear(0.1)


func hide_camp() -> void:
	_shown = false


## 確定の合図（光が枠線を走る）。
func flash(kind: StringName) -> void:
	if _by_kind.has(kind):
		(_by_kind[kind] as ActionCard).flash()


func _caption(kind: StringName, on: bool) -> String:
	if not on:
		return "いまは選べない"
	return {&"heal": "火のそばで傷を癒やす", &"upgrade": "コマをひとつ鍛える", &"forge": "部位をひとつ強化する", &"arrange": "コマの並びを組み直す"}.get(kind, "")


func _select(kind: StringName) -> void:
	_ask_leave(false)
	if kind == _selected:
		return
	_selected = kind
	for k: StringName in _by_kind:
		(_by_kind[k] as ActionCard).set_selected(k == kind)
	_hp_row.visible = false
	var good := "#" + GameTheme.GOOD.to_html(false)
	var hi := "#" + GameTheme.HILITE.to_html(false)
	var sub := "#" + GameTheme.SUB.to_html(false)
	match kind:
		&"heal":
			var after := mini(run.hp + run.max_hp * run.rules.rest_heal_percent / 100, run.max_hp)
			var gain := after - run.hp
			_preview_title.text = "休息"
			if gain > 0:
				_preview_body.text = "最大 HP の %d%% を回復する。" % run.rules.rest_heal_percent
			else:
				_preview_body.text = "[color=%s]HP は満タン。休んでも回復しない。[/color]" % sub
			_hp_row.visible = true
			_hp_bar.set_values(run.hp, run.max_hp, gain)
			_hp_text.text = "%d → %d　(+%d)" % [run.hp, after, gain]
			_hp_text.add_theme_color_override("font_color", GameTheme.GOOD if gain > 0 else GameTheme.SUB)
		&"upgrade":
			_preview_title.text = "鍛錬"
			_preview_body.text = "リールのコマを 1 つ選んで鍛える。そのコマの効果 [color=%s][b]+25%%[/b][/color]（1 つのコマにつき 3 段まで）。\n[color=%s]決めたあと、鍛えるコマを選ぶ。[/color]" % [good, sub]
		&"forge":
			_preview_title.text = "整備"
			_preview_body.text = _forge_text(good, hi, sub)
		&"arrange":
			_preview_title.text = "リール調整"
			_preview_body.text = "3 本のリールを見比べながら、コマを [color=%s][b]好きなだけ入れ替える[/b][/color]。自動の並べ替え（均等・連続）もできる。\n[color=%s]同じ絵柄の隣り合わせやシナジーが増えるときだけ、1 つにつき %d ゴールド。決めるまで何度でも元に戻せる。[/color]" % [good, sub, run.game.build_rules.workshop_bond_price]
		_:
			_preview_title.text = ""
			_preview_body.text = ""


## 整備で強化される部位（いちばん段階の低い部位）と、強化前後。
func _forge_text(good: String, hi: String, sub: String) -> String:
	var levels: int = run.equipment_rules.rest_upgrade_levels
	var slot: StringName = run._weakest_slot() if run.has_method(&"_weakest_slot") else &""
	for sl: Dictionary in run.equipment_view().get("slots", []):
		if sl.slot == slot and int(sl.item) >= 0:
			var now := int(sl.upgrade)
			return "%s「[color=%s]%s[/color]」を強化する（無料）。\n部位強化　+%d　→　[color=%s][b]+%d[/b][/color]\n[color=%s]いちばん強化の進んでいない部位が選ばれる。[/color]" % [
				SLOT_NAMES.get(slot, String(slot)), hi, sl.label, now, good, now + levels, sub]
	return "装備している部位を 1 つ、部位強化 [color=%s][b]+%d[/b][/color]（無料）。" % [good, levels]


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var code := (event as InputEventKey).physical_keycode
	if blocked.call() or not (code == KEY_ESCAPE or code == KEY_BACKSPACE):
		return
	get_viewport().set_input_as_handled()
	# 立ち去ると休憩は選び直せないので、押し間違いで失わないよう 2 回押して確定
	if _leaving:
		leave_requested.emit()
	else:
		AudioManager.play(&"ui_cancel")
		_ask_leave(true)


func _ask_leave(on: bool) -> void:
	_leaving = on
	_hint.text = "もう一度 Esc で、何もせずに立ち去る" if on else HINT
	_hint.add_theme_color_override("font_color", GameTheme.HILITE if on else GameTheme.SUB)

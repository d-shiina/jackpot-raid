class_name TitleScreen
extends Control
## タイトル画面。全面の 3D（TitleStage3D）の左に、ロゴと縦並びのメニュー。
## 上下で選ぶ、Enter で決める、左右で人数を替える（マウス・ゲームパッドも可）。キーは RunOverlay から受け取る。
## 選ばれたことを知らせるだけで、ランの始め方は RunOverlay と main_3d が決める。

signal start_requested
signal continue_requested
signal online_requested
signal bestiary_requested
signal practice_requested
signal settings_requested
signal party_changed(count: int)
## 隠しコマンドが入った。
signal secret_entered
## 隠しコマンドを入れたあとだけ出る「脱出ゲーム」。
signal escape_requested

const LOGO: Texture2D = preload("res://assets/art/ui/title_logo.png")
const UPDATE_TEXT := "新しい版に更新"
const LOGO_WIDTH := 640.0
const MARGIN := 92.0
const ITEM_HEIGHT := 54.0
## 項目が多いとき（MANY 個以上）の高さ。下の説明の行に重ねないため。
const ITEM_HEIGHT_MANY := 46.0
const MANY := 9

var stage: TitleStage3D
var party_size := 1
var index := 0
var items: Array[TitleMenuItem] = []

var _secret := SecretCommand.new()
var _logo: TextureRect
var _tagline: Label
var _menu: VBoxContainer
var _note: Label
var _version: Label
var update_panel: UpdatePanel
var _continue := false
var _intro: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	Updater.changed.connect(_on_update_changed)


func _build() -> void:
	stage = TitleStage3D.new()
	add_child(stage)
	_shade(Vector2(0, 0), Vector2(1, 0), Color(0.008, 0.045, 0.065, 0.84), 0.60)
	_shade(Vector2(0, 1), Vector2(0, 0), Color(0.008, 0.035, 0.050, 0.72), 0.24)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	column.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	column.offset_left = MARGIN
	column.offset_right = MARGIN + LOGO_WIDTH
	column.offset_top = 40
	column.offset_bottom = -92
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	_logo = TextureRect.new()
	_logo.texture = LOGO
	_logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.custom_minimum_size = Vector2(LOGO_WIDTH, LOGO_WIDTH * LOGO.get_height() / LOGO.get_width())
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shine := ShaderMaterial.new()
	shine.shader = preload("res://shaders/title_logo.gdshader")
	_logo.material = shine
	column.add_child(_logo)
	column.add_child(_gap(10))
	_tagline = GameTheme.label("雲海の遺跡に眠る石の筐体で、番人たちを打ち破れ", &"body", GameTheme.TEXT)
	_tagline.add_theme_font_override("font", GameTheme.serif())
	_tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_tagline)
	column.add_child(_gap(40))
	_menu = VBoxContainer.new()
	_menu.add_theme_constant_override("separation", 4)
	_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_menu)
	# 下端: 選んでいる項目の説明と、操作
	_note = GameTheme.label("", &"body", GameTheme.TEXT)
	_corner(_note, Control.PRESET_BOTTOM_LEFT, Vector2(MARGIN + 34, -34))
	var keys := GameTheme.label("↑ ↓　選ぶ　　Enter　決める", &"note", GameTheme.SUB)
	_corner(keys, Control.PRESET_BOTTOM_RIGHT, Vector2(-48, -58))
	_version = GameTheme.label("ver %s" % Updater.version(), &"note", Color(GameTheme.SUB, 0.75))
	_corner(_version, Control.PRESET_BOTTOM_RIGHT, Vector2(-48, -30))
	update_panel = UpdatePanel.new()
	add_child(update_panel)


func _corner(l: Label, preset: Control.LayoutPreset, at: Vector2) -> void:
	add_child(l)
	l.set_anchors_and_offsets_preset(preset)
	l.grow_vertical = Control.GROW_DIRECTION_BEGIN
	if preset == Control.PRESET_BOTTOM_RIGHT:
		l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	l.position += at


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## 文字を読ませるための、端から消えていく暗がり（板にはしない）。
func _shade(from: Vector2, to: Vector2, color: Color, reach: float) -> void:
	var g := Gradient.new()
	g.set_color(0, color)
	g.set_color(1, Color(color, 0.0))
	g.set_offset(1, reach)
	g.add_point(reach * 0.5, Color(color, color.a * 0.62))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill_from = from
	t.fill_to = to
	t.width = 256
	t.height = 256
	var r := TextureRect.new()
	r.texture = t
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## 出す。もう出ていれば、選んでいる場所を変えずに中身だけ合わせる。
func open(can_continue: bool, party: int) -> void:
	var fresh := not visible
	if stage == null:
		_build()
	party_size = party
	visible = true
	_fill(can_continue)
	if fresh:
		index = 0
	select(mini(index, items.size() - 1), true)
	if fresh:
		_play_intro()
		Updater.check()
		if Updater.notice != "":
			_tell(Updater.notice)
			Updater.notice = ""


## 隠して、3D を手放す（ランに入ったら使わないため）。
func release() -> void:
	visible = false
	if stage == null:
		return
	if _intro:
		_intro.kill()
	stage = null
	update_panel = null
	items.clear()
	for c in get_children():
		remove_child(c)
		c.queue_free()


## 新しい版が見つかったら、項目を足す。選んでいる項目は変えない（押そうとした項目がずれないように）。
func _on_update_changed() -> void:
	if not visible or stage == null or Updater.has_update() == _has_update_item():
		return
	var chosen := items[index].text
	_fill(_continue)
	for i in items.size():
		if items[i].text == chosen:
			select(i, true)


func _has_update_item() -> bool:
	return not items.is_empty() and items[0].text == UPDATE_TEXT


func _fill(can_continue: bool) -> void:
	_continue = can_continue
	items.clear()
	for c in _menu.get_children():
		_menu.remove_child(c)
		c.queue_free()
	if Updater.has_update():
		_item(UPDATE_TEXT, "ver %s が出ています。ここから入れ替えられる（約 %d MB）" % [Updater.info.version, UpdateInfo.megabytes(Updater.info.size)],
				update_panel.open, &"ui_open")
	if can_continue:
		_item("つづきから", "前回の続きから、ランを再開する", continue_requested.emit, &"ui_select")
	_item("はじめから" if can_continue else "はじめる", "主人公を選んで、新しいランへ出発する", start_requested.emit, &"ui_select")
	var party := _item("人数", "ひとりで挑むか、コンピューターの仲間を加えるか（最大 %d 人）" % PartyRules.MAX, change_party.bind(1), &"")
	party.value = _party_text()
	party.stepped.connect(change_party)
	_item("オンラインで遊ぶ", "部屋を作るか、友達の部屋に入って協力する", online_requested.emit, &"ui_open")
	_item("目押しの練習", "敵のいない筐体で、リールの速さを試しながら好きなだけ回す", practice_requested.emit, &"ui_open")
	if PlayerCharacter3D.secret_open:
		_item("脱出ゲーム", "石の部屋の謎を解いて、扉の外へ出る", escape_requested.emit, &"")
	_item("敵の図鑑", "これまでに出会った敵と、その能力を見る", bestiary_requested.emit, &"")
	_item("設定", "音量・演出・操作の一覧", settings_requested.emit, &"ui_open")
	_item("ゲームを終了", "デスクトップへ戻る", func() -> void: get_tree().quit(), &"")
	if items.size() >= MANY:
		for it in items:
			it.custom_minimum_size.y = ITEM_HEIGHT_MANY


func _item(caption: String, note: String, action: Callable, sound: StringName) -> TitleMenuItem:
	var b := TitleMenuItem.new()
	b.text = caption
	b.note = note
	b.custom_minimum_size = Vector2(LOGO_WIDTH - 120, ITEM_HEIGHT)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(func() -> void:
		if sound != &"":
			AudioManager.play(sound)
		action.call())
	b.mouse_entered.connect(func() -> void: select(items.find(b)))
	_menu.add_child(b)
	items.append(b)
	return b


func select(i: int, silent: bool = false) -> void:
	i = posmod(i, items.size())
	if i != index and not silent:
		AudioManager.play(&"mark_select")
	index = i
	for k in items.size():
		items[k].selected = k == index
	_note.text = items[index].note
	_note.add_theme_color_override("font_color", GameTheme.TEXT)


## 隠しコマンドが通った知らせ。項目を足して、下の 1 行で伝える（次に項目を選ぶまで残る）。
func reveal_secret(can_continue: bool, text: String) -> void:
	_fill(can_continue)
	select(mini(index, items.size() - 1), true)
	_tell(text)


## 下の 1 行で知らせる（次に項目を選ぶまで残る）。
func _tell(text: String) -> void:
	_note.text = text
	_note.add_theme_color_override("font_color", GameTheme.HILITE)
	var tw := create_tween()
	tw.tween_property(_note, "scale", Vector2(1.06, 1.06), 0.12)
	tw.tween_property(_note, "scale", Vector2.ONE, 0.25)


## 選んでいる項目を決める。
func activate() -> bool:
	if not visible or items.is_empty():
		return false
	if _updating():
		update_panel.accept()
		return true
	items[index].pressed.emit()
	return true


func change_party(step: int) -> void:
	party_size = posmod(party_size - 1 + step, PartyRules.MAX) + 1
	AudioManager.play(&"ui_select")
	for it in items:
		if it.value != "":
			it.value = _party_text()
	party_changed.emit(party_size)


func _party_text() -> String:
	return "ひとり" if party_size == 1 else "%d 人" % party_size


func _updating() -> bool:
	return update_panel != null and update_panel.visible


func press_key(code: Key) -> bool:
	if _updating():
		update_panel.press_key(code)
		return true
	if _secret_step(SecretCommand.from_key(code)):
		return true
	match code:
		KEY_UP, KEY_W: select(index - 1)
		KEY_DOWN, KEY_S: select(index + 1)
		KEY_LEFT, KEY_A: return _step(-1)
		KEY_RIGHT, KEY_D: return _step(1)
		_: return false
	return true


## 隠しコマンドを 1 つ進める。最後の B と A は、ほかの操作（図鑑・決定）に使わせない。
func _secret_step(step: StringName) -> bool:
	var got := _secret.feed(step)
	if got == SecretCommand.DONE:
		secret_entered.emit()
	return got != SecretCommand.PASS


func press_pad(button: JoyButton) -> bool:
	if _updating():
		update_panel.press_pad(button)
		return true
	if _secret_step(SecretCommand.from_pad(button)):
		return true
	match button:
		JOY_BUTTON_DPAD_UP: select(index - 1)
		JOY_BUTTON_DPAD_DOWN: select(index + 1)
		JOY_BUTTON_DPAD_LEFT: return _step(-1)
		JOY_BUTTON_DPAD_RIGHT: return _step(1)
		JOY_BUTTON_A: activate()
		_: return false
	return true


func _step(by: int) -> bool:
	if items[index].value == "":
		return false
	change_party(by)
	return true


## 出てくるときの動き。待たずに操作できる。
func _play_intro() -> void:
	if _intro:
		_intro.kill()
	_intro = create_tween().set_parallel()
	_logo.modulate.a = 0.0
	_tagline.modulate.a = 0.0
	_intro.tween_property(_logo, "modulate:a", 1.0, 0.7)
	_intro.tween_property(_tagline, "modulate:a", 1.0, 0.5).set_delay(0.35)
	for i in items.size():
		items[i].modulate.a = 0.0
		_intro.tween_property(items[i], "modulate:a", 1.0, 0.25).set_delay(0.25 + 0.05 * i)

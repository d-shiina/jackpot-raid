class_name LobbyScreen
extends Control
## オンライン協力の入口と部屋の画面。名前と主人公を決め、部屋を作るか入るかして、全員の準備がそろったら出発する。
## 部屋の状態は NetSession が持ち、ここは写して操作を渡すだけ。

signal closed

const PATH := "user://online.cfg"
const CHARACTERS: Array[String] = ["explorer", "mage", "sakai"]   # 並びは PlayerCharacter3D.ROSTER と同じ

var session: NetSession
## 部屋の主として選べる深度の上限（自分の到達段階）。
var top_depth := 0
## 自分の装備（ランの外の持ち物）。無ければ、装備の行を出さない。
var collection: Collection
var catalog: EquipmentCatalog
var rules: EquipmentRules
## 編成の画面（部屋の中で開く）。
var gear: LoadoutScreen
signal gear_changed
var _gear_back: ColorRect

var _body: VBoxContainer
var _name: LineEdit
var _code: LineEdit
var _note: Label
var _message := ""
var _character := "explorer"
var _player_name := ""
var _last_code := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var back := ColorRect.new()
	back.color = GameTheme.BG
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_body = VBoxContainer.new()
	_body.custom_minimum_size.x = 1280
	_body.add_theme_constant_override("separation", 26)
	center.add_child(_body)
	_gear_back = ColorRect.new()
	_gear_back.color = GameTheme.BG
	_gear_back.visible = false
	_gear_back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_gear_back)
	gear = LoadoutScreen.new()
	_gear_back.add_child(gear)
	gear.changed.connect(gear_changed.emit)
	gear.departed.connect(_close_gear)
	gear.canceled.connect(_close_gear)
	session.roster_changed.connect(_refresh)
	session.room_opened.connect(func(_c: String) -> void: _refresh())
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		_player_name = NetSession.clean_name(str(cfg.get_value("me", "name", "")))
		_last_code = str(cfg.get_value("me", "code", ""))
		_character = str(cfg.get_value("me", "character", "explorer"))
	if not _character in CHARACTERS.slice(0, PlayerCharacter3D.open_count()):
		_character = "explorer"


func open(message: String = "") -> void:
	_message = message
	visible = true
	_refresh()


func close() -> void:
	_close_gear()
	if visible:
		visible = false
		closed.emit()


func _open_gear() -> void:
	_gear_back.visible = true
	gear.open(StringName(_character), collection, catalog, rules, "決める")


func _close_gear() -> void:
	gear.close()
	_gear_back.visible = false
	_refresh()


## 装備の編成。部屋にいる間に、番号を押すだけで切り替えられる。待たせないよう、準備の状態は変えない。
func _gear_row() -> void:
	if collection == null:
		return
	var h := _row()
	h.add_child(GameTheme.label("装備", &"body", GameTheme.SUB))
	var now := collection.preset_in_use(StringName(_character))
	for n in rules.preset_count:
		h.add_child(FantasyButton.make("編成 %d" % (n + 1), func() -> void:
			collection.use_preset(StringName(_character), n, rules)
			AudioManager.play(&"ui_select")
			gear_changed.emit()
			_refresh(), n == now))
	h.add_child(FantasyButton.make("中を変える", _open_gear))


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("me", "name", _player_name)
	cfg.set_value("me", "code", _last_code)
	cfg.set_value("me", "character", _character)
	cfg.save(PATH)


func _refresh() -> void:
	if not visible:
		return
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	match session.state:
		NetSession.State.OFF: _build_entrance()
		NetSession.State.CONNECTING: _build_connecting()
		NetSession.State.LOBBY: _build_room()


func _text(s: String, kind: StringName, color: Color = GameTheme.TEXT) -> Label:
	var l := GameTheme.label(s, kind, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _row(gap: int = 18) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", gap)
	_body.add_child(h)
	return h


func _field(value: String, hint: String, width: float, longest: int) -> LineEdit:
	var e := LineEdit.new()
	e.text = value
	e.placeholder_text = hint
	e.max_length = longest
	e.custom_minimum_size = Vector2(width, 56)
	e.add_theme_font_override("font", GameTheme.sans(true))
	e.add_theme_font_size_override("font_size", GameTheme.SIZE_BUTTON)
	e.add_theme_color_override("font_color", GameTheme.TEXT)
	e.add_theme_color_override("font_placeholder_color", Color(GameTheme.SUB, 0.6))
	for state: String in ["normal", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.03, 0.09, 0.11)
		sb.border_color = Color(GameTheme.HILITE if state == "focus" else GameTheme.GOLD, 0.9 if state == "focus" else 0.5)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(6)
		sb.set_content_margin_all(12)
		e.add_theme_stylebox_override(state, sb)
	return e


# ---------------------------------------------------------------- 入口

func _build_entrance() -> void:
	var relay := NetSession.relay_url() != ""
	_body.add_child(_text("仲間と遊ぶ", &"title", GameTheme.HILITE))
	if _message != "":
		_body.add_child(_text(_message, &"body", GameTheme.BAD))
	var me := _row()
	me.add_child(GameTheme.label("名前", &"body", GameTheme.SUB))
	_name = _field(_player_name, "12 文字まで", 320, 12)
	_name.text_changed.connect(func(s: String) -> void: _player_name = s)
	me.add_child(_name)
	_characters()
	var doors := _row(40)
	var make := _door("部屋を作る", "仲間に合言葉を伝えて、集まったら出発する。" if relay else "自分のパソコンを部屋にする。出てきたアドレスを仲間に伝える。")
	doors.add_child(make[0])
	make[1].add_child(FantasyButton.make("部屋を作る", _host.bind(relay), true))
	if relay:
		make[1].add_child(FantasyButton.make("直接つなぐ部屋を作る", _host.bind(false)))
	var enter := _door("部屋に入る", "合言葉（5 文字）か、アドレスを入れる。" if relay else "部屋の主から聞いたアドレスを入れる。")
	doors.add_child(enter[0])
	_code = _field(_last_code, "例：ABCDE" if relay else "例：192.168.1.5:47810", 420, 80)
	_code.text_submitted.connect(func(_s: String) -> void: _join())
	enter[1].add_child(_code)
	enter[1].add_child(FantasyButton.make("入る", _join, true))
	_row().add_child(FantasyButton.make("もどる（Esc）", _leave))
	(_code if _player_name != "" else _name).grab_focus()


func _door(title: String, text: String) -> Array:
	var p := OrnamentPanel.make(&"card", Vector2(34, 28))
	p.custom_minimum_size = Vector2(540, 270)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	v.add_child(_text(title, &"heading", GameTheme.HILITE))
	var l := _text(text, &"note", GameTheme.SUB)
	l.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(l)
	return [p, v]


## 主人公を選ぶ。選んでいるほうを金の面にする。
func _characters() -> void:
	var h := _row()
	h.add_child(GameTheme.label("主人公", &"body", GameTheme.SUB))
	for id in CHARACTERS.slice(0, PlayerCharacter3D.open_count()):
		var d: CharacterData = load("res://data/characters/%s.tres" % id)
		h.add_child(FantasyButton.make(CharacterKit.load_id(d.id).job, _pick.bind(id), id == _character))
	var kit := CharacterKit.load_id(StringName(_character))
	_body.add_child(_text("HP %d　　固有能力：%s　　必殺技：%s（魔力 %d）" % [kit.max_hp, kit.ability.display_name, kit.ultimate.display_name, kit.ultimate.cost], &"note", GameTheme.SUB))


func _pick(id: String) -> void:
	_character = id
	_save()
	AudioManager.play(&"ui_select")
	if session.state == NetSession.State.LOBBY:
		session.set_character(id)
	else:
		_refresh()


func _host(relay: bool) -> void:
	_message = ""
	_remember()
	session.host(_player_name, _character, relay)
	_refresh()


func _join() -> void:
	var code := _code.text.strip_edges()
	if code == "":
		_message = "合言葉かアドレスを入れてください"
		_refresh()
		return
	_message = ""
	_last_code = code
	_remember()
	session.join(_player_name, _character, code)
	_refresh()


func _remember() -> void:
	_player_name = NetSession.clean_name(_player_name)
	_save()
	AudioManager.play(&"ui_select")


func _build_connecting() -> void:
	_body.add_child(_text("つないでいます…", &"title", GameTheme.HILITE))
	_row().add_child(FantasyButton.make("やめる（Esc）", _cancel))


func _cancel() -> void:
	session.leave()
	_message = ""
	_refresh()


# ---------------------------------------------------------------- 部屋

func _build_room() -> void:
	var direct := session.room_code.contains(".") or session.room_code.contains(":")
	_body.add_child(_text("仲間を待っている" if session.roster.size() < 2 else "出発の準備", &"title", GameTheme.HILITE))
	if session.is_host():
		var h := _row()
		h.add_child(GameTheme.label("アドレス" if direct else "合言葉", &"body", GameTheme.SUB))
		var c := GameTheme.label(session.room_code, &"title", GameTheme.TEXT)
		c.add_theme_font_size_override("font_size", 44 if direct else 64)
		h.add_child(c)
		h.add_child(FantasyButton.make("コピー", func() -> void:
			DisplayServer.clipboard_set(session.room_code)
			AudioManager.play(&"ui_select")))
		if direct and is_home_address(session.room_code):
			_body.add_child(_text("これは同じ家（同じ Wi-Fi）の中だけで通じるアドレスです。離れた人とは、ルーターの設定が要ります。", &"note", GameTheme.SUB))
	var seats := _row(20)
	for s in NetSession.MAX_SEATS:
		seats.add_child(_seat(s))
	_characters()
	_gear_row()
	if session.is_host() and top_depth > 0:
		var pick := DepthPicker.create(top_depth, session.depth)
		pick.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		pick.changed.connect(session.set_depth)
		_body.add_child(pick)
	elif session.depth > 0:
		var shown := DepthPicker.create(session.depth, session.depth, false)
		shown.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_body.add_child(shown)
	var foot := _row()
	foot.add_child(FantasyButton.make("部屋を出る", _cancel))
	if session.is_host():
		var go := FantasyButton.make("出発する", func() -> void: session.start_run(), true)
		go.disabled = not session.can_start()
		foot.add_child(go)
		_body.add_child(_text("全員の準備ができると出発できます" if go.disabled else "いつでも出発できます", &"note", GameTheme.SUB))
	else:
		var ready: bool = session.roster.get(session.my_seat, {}).get("ready", false)
		foot.add_child(FantasyButton.make("準備をやめる" if ready else "準備できた", func() -> void: session.set_ready(not ready), not ready))
		_body.add_child(_text("部屋の主の出発を待っています" if ready else "準備ができたら押してください", &"note", GameTheme.SUB))


func _seat(s: int) -> Control:
	var who: Dictionary = session.roster.get(s, {})
	var p := OrnamentPanel.make(&"card" if not who.is_empty() else &"card_disabled", Vector2(18, 20))
	p.custom_minimum_size = Vector2(290, 300)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	if who.is_empty():
		v.add_child(_text("空いている席", &"body", Color(GameTheme.SUB, 0.6)))
		return p
	var d: CharacterData = load("res://data/characters/%s.tres" % who.character)
	var face := TextureRect.new()
	face.texture = d.portrait
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.custom_minimum_size = Vector2(140, 140)
	face.modulate = NetParty.seat_tint(s)
	v.add_child(face)
	v.add_child(_text(str(who.name), &"heading"))
	var kit := CharacterKit.load_id(d.id)
	v.add_child(_text("%s　HP %d" % [kit.job, kit.max_hp], &"note", d.color.lerp(Color.WHITE, 0.45)))
	v.add_child(_text("部屋の主" if s == 0 else ("準備できた" if who.ready else "準備中"), &"note", GameTheme.MANA if who.ready else GameTheme.SUB))
	return p


## 家の中だけで通じるアドレスか。
static func is_home_address(code: String) -> bool:
	var a := code.get_slice(":", 0)
	var two := a.get_slice(".", 1).to_int()
	return a.begins_with("192.168.") or a.begins_with("10.") or a.begins_with("127.") or (a.begins_with("172.") and two >= 16 and two <= 31)


func _leave() -> void:
	_player_name = NetSession.clean_name(_player_name) if _player_name.strip_edges() != "" else ""
	_save()
	close()


func _input(event: InputEvent) -> void:
	if not visible or gear.visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if session.state == NetSession.State.OFF:
			_leave()
		else:
			_cancel()

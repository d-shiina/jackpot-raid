class_name PasswordScreen
extends Control
## タイトルの「パスワード」（D-124）。PASSWORD の下に、カナを 1 文字ずつ入れる。合うと accepted。
## 入れ方は 3 つ: 矢印と Enter（十字キーと A）で表から選ぶ、クリック、ローマ字で打つ。Esc で閉じる。
## 開いている間のキーは _input で全部受ける（文字を打っている間に、ほかの画面のキー操作を動かさないため）。

signal accepted
signal closed

const CELL := Vector2(94, 66)
const GRID_TOP := 520.0
const ACTIONS: Array[String] = ["1文字けす", "けってい", "やめる"]
const ACTION_SIZE := Vector2(300, 64)
const ENTRY_SIZE := 150
const ENTRY_GAP := 16.0
const AMBER := Color(1.0, 0.66, 0.24)

var word := SecretPassword.new()
## 選んでいる場所。y が 5 なら下の 3 つのボタン（x は 0〜2）。
var at := Vector2i.ZERO

## 下のボタンへ降りる前にいた列（戻るときに使う）。
var _column := 0
var _back: ShaderMaterial
var _page: Control
var _entry: HBoxContainer
var _title: Label
var _message: Label
var _keys: Label
var _busy := false
var _tween: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var back := ColorRect.new()
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back = ShaderMaterial.new()
	_back.shader = load("res://shaders/password_screen.gdshader")
	_back.set_shader_parameter("linear_out", RenderInfo.linear_canvas(get_viewport()))
	back.material = _back
	add_child(back)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 中身は 1920 × 1080 の決まった大きさで、画面の中央に置く
	_page = Control.new()
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_page)
	_page.set_anchors_preset(Control.PRESET_CENTER)
	_page.offset_left = -960
	_page.offset_right = 960
	_page.offset_top = -540
	_page.offset_bottom = 540
	_page.draw.connect(_draw_page)
	_title = _letter("PASSWORD", 170)
	_page.add_child(_title)
	_title.position = Vector2(0, 40)
	_title.size = Vector2(1920, 210)
	_entry = HBoxContainer.new()
	_entry.alignment = BoxContainer.ALIGNMENT_CENTER
	_entry.add_theme_constant_override("separation", int(ENTRY_GAP))
	_entry.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.add_child(_entry)
	_entry.position = Vector2(0, 245)
	_entry.size = Vector2(1920, 180)
	_message = GameTheme.label("", &"heading", GameTheme.TEXT)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page.add_child(_message)
	_message.position = Vector2(0, 452)
	_message.size = Vector2(1920, 44)
	_keys = GameTheme.label("矢印と Enter で選ぶ　／　ローマ字でも打てる　／　Backspace 1文字けす　／　Esc やめる", &"note", GameTheme.SUB)
	_keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page.add_child(_keys)
	_keys.position = Vector2(0, 1018)
	_keys.size = Vector2(1920, 30)


func _letter(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", GameTheme.sans(true))
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 14)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/entrance_letter.gdshader")
	m.set_shader_parameter("height", font_size * 1.25)
	m.set_shader_parameter("linear_out", RenderInfo.linear_canvas(get_viewport()))
	l.material = m
	return l


func open() -> void:
	word.clear()
	at = Vector2i.ZERO
	_busy = false
	visible = true
	_message.text = ""
	_keys.visible = true
	_page.modulate.a = 0.0
	_back.set_shader_parameter("wrong", 0.0)
	_refresh()
	_restart_tween()
	_tween.tween_method(func(v: float) -> void: _back.set_shader_parameter("power", v), 0.0, 1.0, 0.28)
	_tween.tween_property(_page, "modulate:a", 1.0, 0.12)


func close() -> void:
	if not visible or _busy:
		return
	AudioManager.play(&"ui_cancel")
	visible = false
	closed.emit()


func _restart_tween() -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()


# ---------------------------------------------------------------- 入れる

func put(kana: String) -> void:
	_after_add(word.add(kana))


func _after_add(ok: bool) -> void:
	if not ok:
		AudioManager.play(&"button_empty")
		return
	_message.text = ""
	AudioManager.play(&"stop_crystal")
	_refresh()
	_heat(_entry.get_child(word.text.length() - 1) as Label, 0.35)


func erase() -> void:
	if word.erase():
		AudioManager.play(&"mark_clear")
		_message.text = ""
		_refresh()


func submit() -> void:
	if _busy or word.text == "":
		return
	if word.correct():
		_accept()
	else:
		_reject()


func _reject() -> void:
	AudioManager.play(&"aim_miss")
	_message.text = "パスワードが ちがいます"
	_message.add_theme_color_override("font_color", GameTheme.BAD)
	word.clear()
	_refresh()
	_restart_tween()
	_page.modulate.a = 1.0
	_back.set_shader_parameter("power", 1.0)
	_tween.tween_method(func(v: float) -> void: _back.set_shader_parameter("wrong", v), 1.0, 0.0, 0.5)


## 合った。1 文字ずつ光らせてから、登場シーンへ渡す。
func _accept() -> void:
	_busy = true
	_keys.visible = false
	_page.queue_redraw()
	_restart_tween()
	_page.modulate.a = 1.0
	_back.set_shader_parameter("power", 1.0)
	var all: Array[Node] = _entry.get_children().filter(func(n: Node) -> bool: return (n as Label).text != "")
	for i in all.size():
		_tween.tween_callback(func() -> void:
			AudioManager.play(&"core_ring", 0.0, 1.0 + 0.12 * i)
			_heat(all[i] as Label, 0.4))
		_tween.tween_interval(0.24)
	_tween.tween_interval(0.15)
	_tween.tween_callback(func() -> void:
		visible = false
		_busy = false
		accepted.emit())


func _heat(l: Label, seconds: float) -> void:
	var m := l.material as ShaderMaterial
	l.pivot_offset = l.size * 0.5
	var tw := l.create_tween().set_parallel()
	tw.tween_method(func(v: float) -> void: m.set_shader_parameter("heat", v), 1.0, 0.0, seconds)
	tw.tween_property(l, "scale", Vector2.ONE, 0.14).from(Vector2.ONE * 1.35)


## 入っている文字を並べ直す。打ちかけのローマ字があれば、最後に出す。
func _refresh() -> void:
	var count := word.text.length() + (1 if word.pending != "" else 0)
	while _entry.get_child_count() > count:
		var last := _entry.get_child(-1)
		_entry.remove_child(last)
		last.queue_free()
	while _entry.get_child_count() < count:
		var l := _letter("", ENTRY_SIZE)
		l.custom_minimum_size = Vector2(ENTRY_SIZE, 180)
		_entry.add_child(l)
	for i in count:
		(_entry.get_child(i) as Label).text = word.text[i] if i < word.text.length() else word.pending.to_upper()
	_page.queue_redraw()


# ---------------------------------------------------------------- 選ぶ

static func kana_at(cell: Vector2i) -> String:
	var k := SecretPassword.COLUMNS[cell.x][cell.y]
	# 空いている 1 つを、のばす棒にする
	if cell == Vector2i(9, 3):
		return "ー"
	return "" if k == "　" else k


func move(step: Vector2i) -> void:
	if at.y == 5 and step.x != 0:
		at.x = posmod(at.x + step.x, ACTIONS.size())
	elif step.y != 0 and at.y == 5:
		at = Vector2i(_column, 4 if step.y < 0 else 0)
		_skip_blank(step)
	else:
		at += step
		at.x = posmod(at.x, SecretPassword.COLUMNS.size())
		at.y = posmod(at.y, 6)
		_skip_blank(step)
	AudioManager.play(&"mark_select", -6.0)
	_page.queue_redraw()


func _skip_blank(step: Vector2i) -> void:
	while at.y < 5 and kana_at(at) == "":
		at += step
		at.x = posmod(at.x, SecretPassword.COLUMNS.size())
	if at.y == 5:
		_column = at.x
		at.x = clampi(at.x / 5, 0, 2)


func press() -> void:
	if at.y < 5:
		put(kana_at(at))
	else:
		[erase, submit, close][at.x].call()


## 押した場所のます。無ければ (-1, -1)。
func cell_at(p: Vector2) -> Vector2i:
	for i in ACTIONS.size():
		if _action_rect(i).has_point(p):
			return Vector2i(i, 5)
	var c := Vector2i(((p - Vector2(_grid_left(), GRID_TOP)) / CELL).floor())
	if c.x < 0 or c.x >= SecretPassword.COLUMNS.size() or c.y < 0 or c.y > 4 or kana_at(c) == "":
		return Vector2i(-1, -1)
	return c


func _grid_left() -> float:
	return 960.0 - CELL.x * SecretPassword.COLUMNS.size() * 0.5


func _action_rect(i: int) -> Rect2:
	return Rect2(Vector2(960.0 + (i - 1.5) * (ACTION_SIZE.x + 24) + 12, 922), ACTION_SIZE)


func _gui_input(event: InputEvent) -> void:
	if _busy or not (event is InputEventMouse):
		return
	var cell := cell_at((event as InputEventMouse).position - _page.position)
	if cell.x < 0:
		return
	if cell != at:
		at = cell
		_page.queue_redraw()
	if event is InputEventMouseButton and event.is_pressed() and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		press()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventJoypadButton and event.is_pressed():
		get_viewport().set_input_as_handled()
		if not _busy:
			_press_pad((event as InputEventJoypadButton).button_index)
	elif event is InputEventKey:
		get_viewport().set_input_as_handled()
		if event.is_pressed() and not _busy:
			_press_key(event as InputEventKey)


func _press_key(event: InputEventKey) -> void:
	var code := event.physical_keycode
	match code:
		KEY_UP: move(Vector2i.UP)
		KEY_DOWN: move(Vector2i.DOWN)
		KEY_LEFT: move(Vector2i.LEFT)
		KEY_RIGHT: move(Vector2i.RIGHT)
		KEY_BACKSPACE, KEY_DELETE: erase()
		KEY_ESCAPE:
			if not event.echo:
				close()
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if not event.echo:
				press()
		_:
			# 文字は配列どおりの刻印で読む（AZERTY などでも、打った文字になる）
			var letter := event.keycode if event.keycode != KEY_NONE else code
			if event.echo or not (letter >= KEY_A and letter <= KEY_Z or letter == KEY_MINUS):
				return
			var before := word.text.length()
			word.type("-" if letter == KEY_MINUS else String.chr(letter).to_lower())
			if word.text.length() > before:
				_after_add(true)
			_message.text = ""
			_refresh()
			at = Vector2i(1, 5)   # 打ち終わったら、そのまま Enter で決められるように


func _press_pad(button: JoyButton) -> void:
	match button:
		JOY_BUTTON_DPAD_UP: move(Vector2i.UP)
		JOY_BUTTON_DPAD_DOWN: move(Vector2i.DOWN)
		JOY_BUTTON_DPAD_LEFT: move(Vector2i.LEFT)
		JOY_BUTTON_DPAD_RIGHT: move(Vector2i.RIGHT)
		JOY_BUTTON_A: press()
		JOY_BUTTON_START: submit()
		JOY_BUTTON_B:
			if word.text == "" and word.pending == "":
				close()
			else:
				erase()


# ---------------------------------------------------------------- 描く

func _draw_page() -> void:
	# 文字の下の線
	_page.draw_rect(Rect2(960 - 520, 436, 1040, 5), AMBER)
	if _busy:
		return
	var font := GameTheme.sans(true)
	for x in SecretPassword.COLUMNS.size():
		for y in 5:
			var k := kana_at(Vector2i(x, y))
			if k != "":
				_cell(Rect2(Vector2(_grid_left() + x * CELL.x, GRID_TOP + y * CELL.y), CELL).grow(-4), k, font, 40, at == Vector2i(x, y), false)
	for i in ACTIONS.size():
		_cell(_action_rect(i), ACTIONS[i], font, 30, at == Vector2i(i, 5), true)


func _cell(r: Rect2, text: String, font: Font, font_size: int, on: bool, frame: bool) -> void:
	if on:
		_page.draw_rect(r, AMBER)
	elif frame:
		_page.draw_rect(r, Color(AMBER, 0.55), false, 2.0)
	var y := r.position.y + (r.size.y + font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	_page.draw_string(font, Vector2(r.position.x, y), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, font_size, Color(0.12, 0.02, 0.03) if on else Color(1.0, 0.86, 0.66))

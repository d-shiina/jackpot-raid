class_name EscapeRoom
extends Control
## 隠し脱出ゲーム「坂井孝信の脱出」（タイトルのパスワード「キボウ」のあと、メニューから）。docs/ESCAPE_ROOM.md。
## 謎は EscapeLogic、部屋は EscapeStage3D、近くで見る窓は EscapePanel。ここは操作とせりふと、そのつなぎ。
## ラン・セーブ・抽選には関わらない。

const MAIN_SCENE := "res://scenes/main_3d.tscn"
const MEDAL_COLORS: Array[Color] = [Color("ffc94a"), Color("dfe7ee"), Color("d98548")]   # 金・銀・銅
const MEDAL_NAMES: Array[String] = ["金", "銀", "銅"]

var logic := EscapeLogic.new()
var stage: EscapeStage3D
var panel: EscapePanel
var cleared := false
## 扉が開いてからの演出中。時間も操作も止まる。
var ending := false

var _message: OrnamentPanel
var _message_label: Label
var _message_tween: Tween
var _tag: OrnamentPanel
var _tag_label: Label
var _time_label: Label
var _medal_icons: Array[Control] = []
var _hint_button: FantasyButton
var _curtain: ScreenTransition
var _keyboard := false   # 最後の操作が、キーかゲームパッドか
var _left := false
var _stick := Vector2i.ZERO
var _dials: Array[int] = EscapeLogic.DIAL_START.duplicate()
var _code: Array[int] = [0, 0, 0, 0]
var _name: Array[int] = EscapeLogic.NAME_START.duplicate()


## メダル 1 枚の印。
class Medal:
	extends Control
	var color := Color.WHITE
	var got := false:
		set(value):
			got = value
			queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var r := size.x * 0.42
		if got:
			draw_circle(c, r, color, true, -1.0, true)
			draw_arc(c, r * 0.72, 0, TAU, 40, color.darkened(0.35), 3.0, true)
			draw_circle(c, r * 0.26, color.lightened(0.45), true, -1.0, true)
		else:
			draw_circle(c, r, Color(GameTheme.BG, 0.85), true, -1.0, true)
		draw_arc(c, r, 0, TAU, 48, color.darkened(0.25 if got else 0.45), 3.0, true)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = load("res://ui/theme.tres")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	PauseMenu.load_settings()
	stage = EscapeStage3D.new()
	add_child(stage)
	stage.setup()
	stage.arrived.connect(use)
	_build_hud()
	_curtain = ScreenTransition.new()
	add_child(_curtain)
	_curtain.reveal()
	AudioManager.set_bgm.call_deferred(&"bgm_escape", 1.2)
	say("……ん？　どこだ、ここ。\nあの丸い扉から出られそうだな。くぼみが 3 つあるぞ。", 9.0)


# ---- 画面の部品 ----

func _build_hud() -> void:
	var head := OrnamentPanel.make(&"chip", Vector2(22, 12))
	add_child(head)
	head.position = Vector2(32, 28)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	head.add_child(row)
	row.add_child(GameTheme.label(EscapeLogic.HERO_NAME + "の脱出", &"heading", GameTheme.HILITE))
	for i in 3:
		var m := Medal.new()
		m.color = MEDAL_COLORS[i]
		m.custom_minimum_size = Vector2(44, 44)
		m.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(m)
		_medal_icons.append(m)
	_time_label = GameTheme.label("0:00", &"body", GameTheme.SUB)
	_time_label.custom_minimum_size.x = 64
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_time_label)
	var right := HBoxContainer.new()
	right.add_theme_constant_override("separation", 14)
	add_child(right)
	right.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 28)
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hint_button = FantasyButton.make("ヒント（H）", show_hint)
	right.add_child(_hint_button)
	var back := FantasyButton.make("タイトルへ（Esc）", leave)
	right.add_child(back)
	for b: FantasyButton in [_hint_button, back]:
		b.focus_mode = Control.FOCUS_NONE
	_tag = OrnamentPanel.make(&"chip", Vector2(16, 8))
	_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tag.visible = false
	add_child(_tag)
	_tag_label = GameTheme.label("", &"body", GameTheme.HILITE)
	_tag.add_child(_tag_label)
	_message = OrnamentPanel.make(&"panel", Vector2(40, 24))
	_message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_message.modulate.a = 0.0
	add_child(_message)
	_message_label = GameTheme.label("", &"body")
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message_label.custom_minimum_size.x = 720
	_message_label.add_theme_constant_override("line_spacing", 8)
	_message.add_child(_message_label)
	_message.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 34)
	_message.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_message.grow_vertical = Control.GROW_DIRECTION_BEGIN


## せりふ。seconds のあと消える。
func say(text: String, seconds: float = 6.0) -> void:
	_message_label.text = text
	_message.reset_size()
	_message.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 34)
	if _message_tween:
		_message_tween.kill()
	_message_tween = create_tween()
	_message_tween.tween_property(_message, "modulate:a", 1.0, 0.15)
	_message_tween.tween_interval(seconds)
	_message_tween.tween_property(_message, "modulate:a", 0.0, 0.4)


func message() -> String:
	return _message_label.text


func _process(delta: float) -> void:
	if not ending:
		logic.seconds += delta
		_time_label.text = logic.time_text()
	if panel != null or ending:
		stage.steer(Vector2.ZERO)
		stage.hover = &""
		_tag.visible = false
		return
	var dir := _direction()
	stage.steer(dir)
	if dir != Vector2.ZERO:
		_keyboard = true
	if _keyboard:
		stage.hover = stage.nearest()
	var id := stage.hover
	_tag.visible = id != &""
	if id != &"":
		var tag := stage.spots[id].name as String
		_tag_label.text = tag + ("（Enter）" if _keyboard else "")
		_tag.reset_size()
		var r := stage.screen_rect(id)
		_tag.position = Vector2(clampf(r.get_center().x - _tag.size.x * 0.5, 16, size.x - _tag.size.x - 16), clampf(r.position.y - _tag.size.y - 10, 110, size.y - 220))


# ---- 操作 ----

func _direction() -> Vector2:
	var d := Vector2.ZERO
	for k: Array in [[KEY_LEFT, KEY_A, Vector2.LEFT], [KEY_RIGHT, KEY_D, Vector2.RIGHT], [KEY_UP, KEY_W, Vector2.UP], [KEY_DOWN, KEY_S, Vector2.DOWN]]:
		if Input.is_physical_key_pressed(k[0]) or Input.is_physical_key_pressed(k[1]):
			d += k[2]
	for k: Array in [[JOY_BUTTON_DPAD_LEFT, Vector2.LEFT], [JOY_BUTTON_DPAD_RIGHT, Vector2.RIGHT], [JOY_BUTTON_DPAD_UP, Vector2.UP], [JOY_BUTTON_DPAD_DOWN, Vector2.DOWN]]:
		if Input.is_joy_button_pressed(0, k[0]):
			d += k[1]
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if stick.length() > 0.35:
		d += stick
	return d.limit_length(1.0)


func _unhandled_input(event: InputEvent) -> void:
	if _left:
		return
	if event is InputEventMouseMotion and panel == null and not ending:
		_keyboard = false
		stage.hover = stage.pick(event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if panel == null and not ending:
			_keyboard = false
			var id := stage.pick(event.position)
			if id != &"":
				stage.go_to(id)
			else:
				stage.go_to_point(event.position)
	elif event is InputEventKey and event.pressed:
		var code := (event as InputEventKey).physical_keycode
		var dir: Vector2i = {KEY_LEFT: Vector2i.LEFT, KEY_A: Vector2i.LEFT, KEY_RIGHT: Vector2i.RIGHT, KEY_D: Vector2i.RIGHT,
			KEY_UP: Vector2i.UP, KEY_W: Vector2i.UP, KEY_DOWN: Vector2i.DOWN, KEY_S: Vector2i.DOWN}.get(code, Vector2i.ZERO)
		if dir != Vector2i.ZERO:
			if panel != null:
				panel.press(dir)
		elif event.echo:
			return
		elif code in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_E]:
			_accept()
		elif code == KEY_ESCAPE:
			_cancel()
		elif code == KEY_H:
			show_hint()
		else:
			return
	elif event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_A: _accept()
			JOY_BUTTON_B: _cancel()
			JOY_BUTTON_Y: show_hint()
			JOY_BUTTON_DPAD_LEFT: _pad_dir(Vector2i.LEFT)
			JOY_BUTTON_DPAD_RIGHT: _pad_dir(Vector2i.RIGHT)
			JOY_BUTTON_DPAD_UP: _pad_dir(Vector2i.UP)
			JOY_BUTTON_DPAD_DOWN: _pad_dir(Vector2i.DOWN)
	elif event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		var s := Vector2i(roundi(Input.get_joy_axis(0, JOY_AXIS_LEFT_X)), roundi(Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)))
		if s != _stick:
			_stick = s
			_pad_dir(s)
	else:
		return
	if is_inside_tree():   # タイトルへ戻ると、もう場面から外れている
		get_viewport().set_input_as_handled()


func _pad_dir(dir: Vector2i) -> void:
	if panel != null:
		panel.press(dir)


func _accept() -> void:
	if panel != null:
		panel.confirm()
	elif not ending:
		_keyboard = true
		var id := stage.nearest()
		if id != &"":
			stage.face_spot(id)
			use(id)


## 窓が開いていれば閉じ、なければタイトルへ戻る。
func _cancel() -> void:
	if panel != null:
		panel.close()
	else:
		leave()


func leave() -> void:
	if _left:
		return
	_left = true
	AudioManager.play(&"ui_cancel")
	get_tree().change_scene_to_file(MAIN_SCENE)


# ---- 調べる ----

func use(id: StringName) -> void:
	if panel != null or ending or not stage.spots.has(id):
		return
	match id:
		&"stele":
			_open("石碑", "ui_open")
			panel.add_text("朝は　剣を取り\n昼は　盾に隠れ\n夜は　心を休めた", &"heading")
			panel.add_buttons("閉じる", false)
		&"memo":
			_open("メモ", "ui_open")
			panel.add_text("宝箱の番号を忘れたときのために。\nこの部屋にある数を、この順で。", &"body")
			panel.add_text("　→　".join(EscapeLogic.COUNT_ORDER.map(func(k: StringName) -> String: return EscapeLogic.COUNT_NAMES[k])), &"heading")
			panel.add_buttons("閉じる", false)
		&"mural":
			_use_mural()
		&"lantern":
			logic.take_lantern()
			stage.take_lantern()
			AudioManager.play(&"relic_gain")
			say("ランタンを拾った。火は消えてるな。")
		&"brazier_l", &"brazier_r":
			if logic.light_lantern():
				stage.light_lantern()
				AudioManager.play(&"battle_buff")
				say("ランタンに火をもらった。これで暗い所も見えるぞ。")
			elif logic.lantern == EscapeLogic.Lantern.LIT:
				say("あったかいなぁ。")
			else:
				say("よく燃えてる。何かに火を移せそうだ。")
		EscapeLogic.DIALS:
			_use_dials()
		EscapeLogic.CHEST:
			_use_chest()
		EscapeLogic.DOOR:
			_use_door()
		_:
			_touch(String(id).trim_prefix("crystal_").to_int())


func _open(title: String, sound: StringName = &"ui_open") -> void:
	AudioManager.play(sound)
	panel = EscapePanel.make(title)
	add_child(panel)
	move_child(_curtain, -1)
	_message.modulate.a = 0.0
	if _message_tween:
		_message_tween.kill()
	var p := panel
	panel.tree_exited.connect(func() -> void:
		if panel == p:
			panel = null)


func _use_mural() -> void:
	if logic.light_mural():
		stage.light_mural()
		_open("壁画")
		panel.add_mural()
		panel.add_buttons("閉じる", false)
	elif logic.lantern == EscapeLogic.Lantern.DARK:
		say("絵が描いてあるけど、暗くて見えない。\nこのランタンに火がつけばなぁ。")
	else:
		say("絵が描いてあるけど、暗くて見えない。明かりがほしいな。")


func _use_dials() -> void:
	if logic.is_solved(EscapeLogic.DIALS):
		say("ハート・剣・盾。もう何も出てこない。")
		return
	_open("古いスロット機")
	panel.add_text("レバーは重いが、まだ動きそうだ。窓は手で回せる。", &"note")
	var w := EscapeWheels.make(_dials, EscapeLogic.DIAL_LABELS, EscapeLogic.DIAL_SYMBOLS, [])
	w.changed.connect(func() -> void:
		_dials = w.values.duplicate()
		stage.set_reels(_dials))
	panel.add_wheels(w)
	panel.add_buttons("レバーを引く", true)
	panel.submitted.connect(func() -> void:
		AudioManager.play(&"lever")
		if logic.try_dials(w.values):
			_win_medal(0, "ガコン！　受け皿に金のメダルが落ちてきた。")
		else:
			_wrong(w))


func _use_chest() -> void:
	if logic.is_solved(EscapeLogic.CHEST):
		say("空っぽだ。おやつは入ってなかった。")
		return
	_open("数字錠の宝箱")
	panel.add_text("4 けたの数字を合わせる錠前だ。", &"note")
	var digits: Array[String] = []
	for i in 10:
		digits.append(str(i))
	var w := EscapeWheels.make(_code, [], [], digits)
	w.changed.connect(func() -> void: _code = w.values.duplicate())
	panel.add_wheels(w)
	panel.add_buttons("開ける", true)
	panel.submitted.connect(func() -> void:
		if logic.try_code(w.values):
			stage.open_chest()
			_win_medal(1, "開いた！　中に銀のメダルが入っていた。")
		else:
			_wrong(w))


func _touch(i: int) -> void:
	match logic.touch_crystal(i):
		-1:
			say("水晶はもう静かに光っている。")
		0:
			AudioManager.play(&"mark_clear")
			stage.reset_crystals()
			say("光が消えた。順番があるみたいだ。")
		1:
			AudioManager.play(StringName("synergy_tick_%d" % logic.crystal_step))
			stage.light_crystal(i)
		2:
			stage.light_crystal(i)
			_win_medal(2, "4 つの光がひとつになって、銅のメダルになった！")


func _use_door() -> void:
	if not logic.medals_in:
		if not logic.insert_medals():
			say("扉に丸いくぼみが 3 つある。メダルが %d 枚足りない。" % (3 - logic.medals()))
			return
		stage.put_medals()
		AudioManager.play(&"equip_upgrade")
	_open("丸い扉")
	panel.add_text("扉に文字が浮かんだ。", &"note")
	panel.add_text("「汝の名を刻め」", &"heading")
	var chars: Array[String] = []
	for c in EscapeLogic.HERO_NAME:
		chars.append(c)
	var w := EscapeWheels.make(_name, [], [], chars)
	w.changed.connect(func() -> void: _name = w.values.duplicate())
	panel.add_wheels(w)
	panel.add_buttons("刻む", true)
	panel.submitted.connect(func() -> void:
		if logic.try_name(w.values):
			panel.finish()
			_escape()
		else:
			_wrong(w))


func _wrong(w: EscapeWheels) -> void:
	AudioManager.play(&"mark_clear")
	w.shake()


func _win_medal(i: int, text: String) -> void:
	if panel != null:
		panel.finish()
	AudioManager.play(&"relic_gain")
	_medal_icons[i].got = true
	stage.cheer()
	var left := 3 - logic.medals()
	say(text + ("\nあと %d 枚！" % left if left > 0 else "\n3 枚そろった。扉へ行こう！"), 7.0)
	await get_tree().create_timer(2.2).timeout
	if not ending:
		stage.calm()


func show_hint() -> void:
	if ending or panel != null and panel.wheels == null:
		return
	AudioManager.play(&"mark_select")
	say("ヒント：" + logic.hint(), 9.0)
	if panel != null:
		move_child(_message, -1)
	move_child(_curtain, -1)


# ---- クリア ----

func _escape() -> void:
	ending = true
	_message.modulate.a = 0.0
	AudioManager.play(&"battle_smash")
	await get_tree().create_timer(0.5).timeout
	AudioManager.play(&"altar_awaken")
	await stage.play_escape()
	_curtain.color = Color(1.0, 0.96, 0.86, 0.0)
	var tw := create_tween()
	tw.tween_property(_curtain, "color:a", 1.0, 0.5)
	await tw.finished
	cleared = true
	_open("脱出成功！", &"equip_upgrade")
	panel.add_text("%sは、無事に外へ出られた。\n「はぁ〜、腹へったなぁ。ラーメン食って帰ろ。」" % EscapeLogic.HERO_NAME)
	panel.add_text("時間　%s　　ヒント　%d 回" % [logic.time_text(), logic.hints_used], &"heading")
	panel.add_buttons("タイトルへ", false)
	panel.closed.connect(leave)
	create_tween().tween_property(_curtain, "color:a", 0.0, 0.8)

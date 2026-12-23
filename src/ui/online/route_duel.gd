class_name RouteDuel
extends Control
## 行き先の票が並んだときのじゃんけん（オンライン）。NetSession.duel を写し、自分の手を渡すだけ。
## 手は、勝負する全員が出しそろうまで誰にも見えない。勝敗は部屋の主が決める。

const HANDS: Array[String] = ["グー", "チョキ", "パー"]
const HAND_ICONS: Array[String] = ["hand_rock", "hand_scissors", "hand_paper"]
const CARD := Vector2(270.0, 330.0)
const GAP := 28.0

var online: OnlineRun
var duel: Dictionary = {}

var _left := 0.0
var _age := 0.0
var _mine := -1
var _buttons: HBoxContainer
var _hand_buttons: Array[FantasyButton] = []


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	_buttons = HBoxContainer.new()
	_buttons.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_buttons.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_buttons.offset_top = 236.0
	_buttons.offset_bottom = 316.0
	_buttons.add_theme_constant_override("separation", 20)
	add_child(_buttons)
	for i in HANDS.size():
		var b := FantasyButton.make("%d　%s" % [i + 1, HANDS[i]], throw_hand.bind(i), false, HAND_ICONS[i])
		b.custom_minimum_size = Vector2(230, 80)
		_buttons.add_child(b)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_constant_override("icon_max_width", 52)
		_hand_buttons.append(b)


## 部屋の知らせに合わせる。
func sync() -> void:
	var before := duel
	duel = online.session.duel
	visible = not duel.is_empty()
	if not visible:
		return
	if before.get("phase", "") != duel.phase or before.get("round", 0) != duel.round:
		_age = 0.0
		if duel.phase == "pick":
			_left = NetSession.HAND_TIME
			_mine = -1
			AudioManager.play(&"ui_open")
		else:
			AudioManager.play(&"win_normal" if duel.node >= 0 else &"hit")
	_buttons.visible = duel.phase == "pick" and duel.seats.has(online.session.my_seat)
	for i in _hand_buttons.size():
		_hand_buttons[i].disabled = _mine >= 0
	queue_redraw()


func throw_hand(i: int) -> void:
	if not _buttons.visible or _mine >= 0:
		return
	_mine = i
	online.session.throw_hand(i)
	AudioManager.play(&"ui_select")
	sync()


func _process(delta: float) -> void:
	if not visible:
		return
	_age += delta
	_left = maxf(_left - delta, 0.0)
	queue_redraw()


## 数字キー 1〜3 と、ゲームパッドの X・A・B。後ろのマップへは渡さない（票の入れ直しを防ぐ）。
func _input(event: InputEvent) -> void:
	if not visible or online.main.pause_menu.visible:
		return
	var hand := -1
	if event is InputEventKey:
		var code: Key = event.physical_keycode
		if code == KEY_ESCAPE:
			return
		if event.pressed and not event.echo and code >= KEY_1 and code <= KEY_3:
			hand = code - KEY_1
	elif event is InputEventJoypadButton:
		if event.pressed:
			hand = [JOY_BUTTON_X, JOY_BUTTON_A, JOY_BUTTON_B].find(event.button_index)
	else:
		return
	get_viewport().set_input_as_handled()
	if hand >= 0:
		throw_hand(hand)


func _draw() -> void:
	if duel.is_empty():
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.03, 0.04, 0.72))
	var mid := size * 0.5
	_center(GameTheme.serif(), "行き先をかけて、じゃんけん！", mid.y - 330.0, 46, GameTheme.HILITE)
	_center(GameTheme.sans(true), _status(), mid.y - 274.0, 26, GameTheme.TEXT)
	var seats: Array = duel.seats
	var w := seats.size() * CARD.x + (seats.size() - 1) * GAP
	for i in seats.size():
		_card(int(seats[i]), Rect2(Vector2(mid.x - w * 0.5 + i * (CARD.x + GAP), mid.y - 226.0), CARD))
	if duel.phase == "pick":
		var full := 520.0
		var bar := Rect2(mid.x - full * 0.5, mid.y + 132.0, full, 10.0)
		draw_rect(bar, Color(GameTheme.PANEL, 0.95))
		draw_rect(Rect2(bar.position, Vector2(full * _left / NetSession.HAND_TIME, bar.size.y)), GameTheme.BAD if _left < 3.0 else GameTheme.MANA)
		_center(GameTheme.sans(true), "あと %d 秒" % ceili(_left), bar.position.y + 42.0, 22, GameTheme.SUB)


func _status() -> String:
	var n: int = duel.round
	if duel.phase == "pick":
		var again := "" if n == 1 else "%d 回戦　　" % n
		if not duel.seats.has(online.session.my_seat):
			return again + "勝った人の行き先へ進む"
		return again + ("相手を待っている" if _mine >= 0 else "手を選ぼう（時間切れなら自動で決まる）")
	if duel.lot >= 0:
		return "決着がつかないので、くじ引きで %s の行き先に決定！" % _name(duel.lot)
	if duel.node >= 0:
		return "%s の勝ち！　「%s」へ進む" % ["・".join(duel.win.map(_name)), online.main.run_overlay.node_text(duel.node)]
	return "あいこ！　もう一度" if duel.win.size() == duel.seats.size() else "%s が勝ち残り　もう一度" % "・".join(duel.win.map(_name))


func _name(seat: int) -> String:
	return str(online.session.roster.get(seat, {}).get("name", "仲間"))


func _card(seat: int, r: Rect2) -> void:
	var who: Dictionary = online.session.roster.get(seat, {})
	var show: bool = duel.phase == "show"
	var won: bool = show and (duel.win.has(seat) if duel.lot < 0 else duel.lot == seat)
	var a := 0.4 if show and not won else 1.0
	draw_rect(r, Color(GameTheme.BG, 0.94))
	draw_rect(r, Color(GameTheme.HILITE if won else GameTheme.GOLD, a if won else 0.45 * a), false, 3.5 if won else 1.5)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 5.0)), Color(MapInk.ink_of(seat), a))
	draw_texture_rect(OnlineHud.portrait_of(who.get("character", "explorer")), Rect2(r.position + Vector2(16, 20), Vector2(56, 56)), false, NetParty.seat_tint(seat) * Color(1, 1, 1, a))
	var sans := GameTheme.sans(true)
	var title := _name(seat) + ("（あなた）" if seat == online.session.my_seat else "")
	OrnateDraw.text(self, GameTheme.serif(), r.position + Vector2(84, 44), title, OrnateDraw.fit(GameTheme.serif(), title, 22, r.size.x - 96), Color(GameTheme.TEXT, a))
	var goal: String = online.main.run_overlay.node_text(int(online.session.votes.get(seat, -1)))
	OrnateDraw.text(self, sans, r.position + Vector2(84, 72), goal, OrnateDraw.fit(sans, goal, 19, r.size.x - 96), Color(GameTheme.GOLD, a))
	var c := r.position + Vector2(r.size.x * 0.5, 188.0)
	var hand := int(duel.hands[seat]) if show else (_mine if seat == online.session.my_seat else -1)
	var word := ""
	if hand >= 0:
		# 見せるときは大きく出てから収まる
		var pop := 1.0 + 0.5 * maxf(1.0 - _age / 0.22, 0.0) if show else 1.0
		var s := Vector2.ONE * 150.0 * pop
		draw_texture_rect(GameTheme.icon(HAND_ICONS[hand]), Rect2(c - s * 0.5, s), false, Color(GameTheme.HILITE if won else GameTheme.TEXT, a))
		word = HANDS[hand] + ("（時間切れ）" if show and duel.auto.has(seat) else "")
	else:
		var ready: bool = duel.done.has(seat)
		var f := GameTheme.serif()
		var mark := "！" if ready else "？"
		var mw := f.get_string_size(mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x
		OrnateDraw.text(self, f, c + Vector2(-mw * 0.5, 34.0 + (0.0 if ready else 5.0 * sin(_age * 5.0 + seat))), mark, 96, GameTheme.MANA if ready else Color(GameTheme.SUB, 0.7))
		word = "手を決めた" if ready else "考え中"
	var ww := sans.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
	OrnateDraw.text(self, sans, Vector2(c.x - ww * 0.5, r.end.y - 24.0), word, 22, Color(GameTheme.TEXT, a))


func _center(f: Font, text: String, y: float, font_size: int, color: Color) -> void:
	font_size = OrnateDraw.fit(f, text, font_size, size.x - 80.0)
	OrnateDraw.text(self, f, Vector2((size.x - f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x) * 0.5, y), text, font_size, color)

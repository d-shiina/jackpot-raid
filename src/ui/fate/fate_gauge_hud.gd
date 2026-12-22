class_name FateGaugeHud
extends Control
## 魔力ゲージ（FATE GAUGE）の表示と、運命解放の操作。右下、祭壇の上に置く。数は円環の中心に出す。
## 魔法陣と同じ意匠の円環に、魔力 1 つごとの結晶が灯る。状態は SlotGame.mana_changed をそのまま写すだけ。

signal release_pressed

const SIZE := Vector2(400, 190)
const RING := Vector2(306, 95)     # 円環の中心
const R_GEM := 68.0

## 表示している魔力（吸収の演出が届いてから増やすため、実際の値と分けて持つ）。
var shown_mana := 0.0
var snap: Dictionary = {"mana": 0, "max": 10, "streak": 0, "ready": false, "active": false, "release_left": 0, "release_spins": 3}
## いま発動の操作を受け付けられるか（自分のターンのレバーオン前）。
var usable := false:
	set(v):
		if usable != v:
			usable = v
			_refresh()

## 狙う絵柄（刻印）が決まっていないので魔力が貯まらない状態か。
var needs_mark := false:
	set(v):
		if needs_mark != v:
			needs_mark = v
			_refresh()

var _hold := false                 # 魔力が飛んでいる間は表示を増やさない
var _time := 0.0
var _pulse := 0.0
var _tween: Tween
var _title: Label
var _value: Label
var _note: Label
var _action: Label


func _ready() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title = _make_label(&"note", GameTheme.SUB, 36.0)
	_title.text = "魔力"
	_value = _make_label(&"heading", GameTheme.TEXT, 0.0)
	_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_value.position = RING - Vector2(60, 22)
	_value.size = Vector2(120, 40)
	_note = _make_label(&"note", GameTheme.MANA, 64.0)
	_action = _make_label(&"body", GameTheme.HILITE, 96.0)
	_refresh()


func _make_label(kind: StringName, color: Color, y: float) -> Label:
	var l := GameTheme.label("", kind, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.position = Vector2(8, y)
	l.size = Vector2(206, 30)
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.08, 0.09, 0.92))
	l.add_theme_constant_override("outline_size", 7)
	add_child(l)
	return l


## 円環の中心（画面座標）。魔力の粒の行き先。
func ring_position() -> Vector2:
	return get_global_transform() * RING


## hold: 増えたぶんは absorb() が呼ばれるまで見せない。
func apply(s: Dictionary, hold: bool = false) -> void:
	snap = s
	_hold = hold
	if not hold:
		_fill_to(float(s.mana))
	_refresh()


## 魔力が届いた。
func absorb() -> void:
	_hold = false
	_pulse = 1.0
	_fill_to(float(snap.mana))
	_refresh()


func _fill_to(v: float) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_property(self, "shown_mana", v, 0.25 if v > shown_mana else 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _refresh() -> void:
	if _value == null:
		return
	var full: bool = snap.ready and not _hold
	if snap.active:
		_title.text = "運命解放"
		_value.text = "%d" % snap.release_left
		_note.text = "残り %d 回転、通常役アップ" % snap.release_left
		_action.text = ""
	else:
		_title.text = "魔力"
		_value.text = "%d / %d" % [int(snap.max) if full else mini(int(snap.mana), int(round(shown_mana)) if _hold else int(snap.mana)), snap.max]
		_note.text = "ALL PERFECT %d 連続" % snap.streak if int(snap.streak) > 0 and not _hold else ""
		_action.text = "F：運命解放" if full else ""
		if needs_mark and not full:
			_note.text = "刻印した絵柄で貯まる"
	_title.add_theme_color_override("font_color", GameTheme.HILITE if snap.active else GameTheme.SUB)
	_action.modulate.a = 1.0 if usable else 0.45
	mouse_filter = Control.MOUSE_FILTER_STOP if full and usable else Control.MOUSE_FILTER_IGNORE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		release_pressed.emit()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_pulse = move_toward(_pulse, 0.0, delta * 2.2)
	queue_redraw()


func _draw() -> void:
	var c := RING
	var n := int(snap.max)
	var active: bool = snap.active
	var full: bool = snap.ready and not _hold
	var breathe := 0.5 + 0.5 * sin(_time * (1.2 if FxSettings.reduce_flashing else 2.4))
	var gold := GameTheme.GOLD
	var mana := GameTheme.MANA
	# 台座
	draw_circle(c, 88.0, Color(0.03, 0.09, 0.11, 0.78), true, -1.0, true)
	var glow := (0.35 + 0.35 * breathe) if full else (0.55 if active else 0.0)
	glow = maxf(glow, _pulse * 0.8)
	if glow > 0.0:
		for i in 4:
			draw_arc(c, 90.0 + i * 3.0, 0.0, TAU, 72, Color(mana, glow * (0.34 - 0.07 * i)), 5.0, true)
	draw_arc(c, 88.0, 0.0, TAU, 72, gold.darkened(0.15), 3.0, true)
	draw_arc(c, 82.0, 0.0, TAU, 72, Color(gold, 0.45), 1.2, true)
	draw_arc(c, 50.0, 0.0, TAU, 60, Color(gold, 0.65), 1.6, true)
	# 外周の目盛り（ゆっくり回る。解放中は速く）
	var spin := _time * (0.9 if active else 0.12)
	for i in 40:
		var a := spin + TAU * i / 40.0
		var d := Vector2.from_angle(a)
		draw_line(c + d * 82.0, c + d * (86.0 if i % 4 else 78.0), Color(gold, 0.55), 1.2, true)
	# 結晶
	for i in n:
		var a := -PI * 0.5 + TAU * i / float(n)
		var lit := clampf(shown_mana - i, 0.0, 1.0)
		if active:
			lit = 1.0 if i < ceili(float(n) * int(snap.release_left) / maxf(int(snap.release_spins), 1.0)) else 0.0
		_crystal(c + Vector2.from_angle(a) * R_GEM * 0.98, a, lit, breathe if full or active else 0.0)
	# 中央: 二つの三角（六芒星）。魔力が溜まるほど明るい。上に数を重ねるので薄めに描く
	var fill := 1.0 if active else clampf(shown_mana / maxf(n, 1.0), 0.0, 1.0)
	var star := Color(gold.lerp(GameTheme.HILITE, fill), 0.22 + 0.3 * fill)
	for k in 2:
		var pts := PackedVector2Array()
		for i in 4:
			pts.append(c + Vector2.from_angle(-spin * 0.7 + PI * k / 3.0 + TAU * i / 3.0 - PI * 0.5) * 42.0)
		draw_polyline(pts, star, 1.8, true)
	draw_circle(c, 40.0, Color(mana, 0.05 + 0.22 * fill + 0.3 * _pulse), true, -1.0, true)


func _crystal(at: Vector2, angle: float, lit: float, breathe: float) -> void:
	var u := Vector2.from_angle(angle)
	var v := u.orthogonal()
	var body := PackedVector2Array([at + u * 12.0, at + v * 7.0, at - u * 12.0, at - v * 7.0])
	draw_colored_polygon(body, Color(0.07, 0.17, 0.19, 0.95).lerp(Color(GameTheme.MANA).lerp(Color.WHITE, 0.18 * breathe), lit))
	if lit > 0.02:
		draw_colored_polygon(PackedVector2Array([at + u * 12.0, at + v * 7.0, at]), Color(1, 1, 1, 0.38 * lit))
	body.append(body[0])
	draw_polyline(body, GameTheme.GOLD.darkened(0.25).lerp(GameTheme.HILITE, lit), 1.6, true)

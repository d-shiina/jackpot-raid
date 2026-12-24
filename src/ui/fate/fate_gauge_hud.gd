class_name FateGaugeHud
extends Control
## 魔力ゲージ（FATE GAUGE）の状態と、運命解放の操作。状態は SlotGame.mana_changed をそのまま写すだけ。
## 円環と数は、祭壇の右の円盤にはまった計器（ManaDial3D、文字盤は FateGaugeFace）に出る。
## 画面に重ねるのは、伝えることがあるときの短い案内（刻印・連続・F で解放）だけ。

signal release_pressed

const SIZE := Vector2(420, 150)
const HIT := Vector2(190, 130)     # 円盤を押せる範囲

## 計器の文字盤と、その中心が画面のどこに見えるか（main_3d が渡す）。
var face: FateGaugeFace
var dial_point: Callable

## 表示している魔力（吸収の演出が届いてから増やすため、実際の値と分けて持つ）。
var shown_mana := 0.0
var snap: Dictionary = {"mana": 0, "max": 10, "cost": 6, "streak": 0, "ready": false, "active": false, "release_left": 0, "release_spins": 3, "power_percent": 200}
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
var _tween: Tween
var _note: Label
var _action: Label


func _ready() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_note = _make_label(&"note", GameTheme.MANA, 34.0)
	_action = _make_label(&"body", GameTheme.HILITE, 0.0)
	_refresh()


func _make_label(kind: StringName, color: Color, y: float) -> Label:
	var l := GameTheme.label("", kind, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.position = Vector2(0, y)
	l.size = Vector2(SIZE.x, 30)
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.08, 0.09, 0.92))
	l.add_theme_constant_override("outline_size", 7)
	add_child(l)
	return l


## 円環の中心（画面座標）。魔力の粒の行き先。
func ring_position() -> Vector2:
	return dial_point.call() if dial_point.is_valid() else get_global_transform() * SIZE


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
	if face != null:
		face.pulse = 1.0
	_fill_to(float(snap.mana))
	_refresh()


func _fill_to(v: float) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_property(self, "shown_mana", v, 0.25 if v > shown_mana else 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _refresh() -> void:
	if _note == null:
		return
	var full: bool = snap.ready and not _hold
	var text := ""
	if snap.active:
		text = "%d" % snap.release_left
		_note.text = "運命解放　残り %d 回転、通常役 %d%%" % [snap.release_left, snap.power_percent]
		_action.text = ""
	else:
		text = "%d/%d" % [mini(int(snap.mana), int(round(shown_mana))) if _hold else int(snap.mana), snap.max]
		_note.text = "ALL PERFECT %d 連続" % snap.streak if int(snap.streak) > 0 and not _hold else ""
		_action.text = "F：運命解放（魔力 %d）" % snap.cost if full else ""
		if needs_mark and not full:   # 固有能力や共鳴の魔力は、刻印がなくても貯まる
			_note.text = "刻印すると ALL PERFECT でも貯まる"
	if face != null:
		face.text = text
	_action.modulate.a = 1.0 if usable else 0.45
	mouse_filter = Control.MOUSE_FILTER_STOP if full and usable else Control.MOUSE_FILTER_IGNORE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		release_pressed.emit()


## 案内は計器のすぐ上に置く。
func _process(_delta: float) -> void:
	if face == null or not is_visible_in_tree():
		return
	face.snap = snap
	face.shown_mana = shown_mana
	face.holding = _hold
	if dial_point.is_valid():
		var at: Vector2 = dial_point.call()
		position = Vector2(minf(at.x + 110.0, get_viewport_rect().size.x - 24.0) - SIZE.x, at.y - 100.0 - 68.0)


## 押せるのは計器の上（この Control の外にはみ出すので、自前で判定する）。
func _has_point(point: Vector2) -> bool:
	if not dial_point.is_valid():
		return false
	var d: Vector2 = get_global_transform() * point - dial_point.call()
	return absf(d.x) < HIT.x * 0.5 and absf(d.y) < HIT.y * 0.5

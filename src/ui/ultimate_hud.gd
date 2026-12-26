class_name UltimateHud
extends Control
## 必殺技の札と、固有能力の段階。主人公の顔と HP の上に置く。状態は SlotGame.character_changed をそのまま写すだけ。
## 押す（V・ゲームパッド）と必殺技を予約し、もう 1 度押すと取り消す。予約した技は、戦闘の最後に放たれる。

signal pressed

const SIZE := Vector2(332, 118)

var snap: Dictionary = {}
## いま操作を受け付けられるか。
var usable := false:
	set(v):
		if usable != v:
			usable = v
			_refresh()
var mana := 0:
	set(v):
		if mana != v:
			mana = v
			_refresh()
## 操作の画面を見せているか。
var shown := true:
	set(v):
		shown = v
		_refresh()
## キャラクターの色と、必殺技の種類（&"blade" / &"meteor" / &"gun"）。
var color := GameTheme.MANA
var style: StringName = &"blade"

var _time := 0.0
var _pulse := 0.0
var _gained := 0
var _tell: Tween
var _ability: Label
var _name: Label
var _note: Label


func _ready() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_ability = _label(&"note", Vector2(16, 6), Vector2(222, 26))
	_name = _label(&"body", Vector2(98, 42), Vector2(226, 34))
	_note = _label(&"note", Vector2(98, 76), Vector2(226, 28))
	visible = false


func _label(kind: StringName, at: Vector2, s: Vector2) -> Label:
	var l := GameTheme.label("", kind)
	l.position = at
	l.size = s
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.08, 0.09, 0.92))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func apply(s: Dictionary) -> void:
	if int(s.get("chain", 0)) > int(snap.get("chain", 0)) or int(s.get("resonance", 0)) > int(snap.get("resonance", 0)):
		_pulse = 1.0
	snap = s
	_refresh()


## 固有能力が働いた。段階の粒を光らせ、得た魔力をしばらく見せる。
func trigger(info: Dictionary) -> void:
	_pulse = 1.0
	_gained = int(info.get("mana", 0))
	_refresh()
	if _gained > 0:
		if _tell:
			_tell.kill()
		_tell = create_tween().set_ignore_time_scale(true)
		_tell.tween_interval(1.6)
		_tell.tween_callback(func() -> void:
			_gained = 0
			_refresh())


func _refresh() -> void:
	if _ability == null:
		return
	visible = shown and not snap.is_empty() and str(snap.get("name", "")) != ""
	if not visible:
		return
	if int(snap.chain_max) > 0:
		_ability.text = "%s　攻撃力 +%d%%" % [snap.ability, snap.chain_percent] if _gained == 0 and int(snap.chain_percent) > 0 else str(snap.ability)
	else:
		_ability.text = "%s　%d / %d" % [snap.ability, snap.resonance, snap.resonance_max]
	if _gained > 0:
		_ability.text += "　魔力 +%d" % _gained
	_ability.add_theme_color_override("font_color", GameTheme.HILITE if _gained > 0 else color.lerp(Color.WHITE, 0.5))
	_name.text = str(snap.name)
	var lack: int = int(snap.cost) - mana
	if snap.reserved:
		_note.text = "予約中　V：取消"
	elif snap.ready:
		_note.text = "V：発動　魔力 %d" % snap.cost if int(snap.get("blood", 0)) == 0 else "V：発動　魔力 %d と HP %d" % [mana, snap.blood]
	else:
		_note.text = "魔力 %d（あと %d）" % [snap.cost, lack] if lack > 0 else "魔力 %d" % snap.cost
	var lit: bool = snap.reserved or snap.ready
	_name.add_theme_color_override("font_color", GameTheme.HILITE if lit else GameTheme.SUB)
	_note.add_theme_color_override("font_color", GameTheme.TEXT if lit else GameTheme.SUB)
	_name.modulate.a = 1.0 if usable or snap.reserved else 0.6
	mouse_filter = Control.MOUSE_FILTER_STOP if lit and usable else Control.MOUSE_FILTER_IGNORE


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		pressed.emit()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_pulse = move_toward(_pulse, 0.0, delta * 1.8)
	queue_redraw()


func _draw() -> void:
	if snap.is_empty():
		return
	var ready: bool = snap.ready
	var reserved: bool = snap.reserved
	var breathe := 0.5 + 0.5 * sin(_time * (1.2 if FxSettings.reduce_flashing else 2.6))
	draw_rect(Rect2(8, 4, SIZE.x - 14, 30), Color(0.02, 0.065, 0.08, 0.90))
	# 段階の粒（右上）
	var chain := int(snap.chain_max) > 0
	var n := int(snap.chain_max if chain else snap.resonance_max)
	var on := int(snap.chain if chain else snap.resonance)
	for i in n:
		var at := Vector2(SIZE.x - 24 - (n - 1 - i) * 24.0, 19)
		var r := 8.0 + (3.0 * _pulse if i == on - 1 else 0.0)
		var pts := PackedVector2Array([at + Vector2(0, -r * 1.25), at + Vector2(r * 0.8, 0), at + Vector2(0, r * 1.25), at + Vector2(-r * 0.8, 0)])
		draw_colored_polygon(pts, color.lerp(Color.WHITE, 0.6 * _pulse) if i < on else Color(0.07, 0.15, 0.17, 0.92))
		pts.append(pts[0])
		draw_polyline(pts, GameTheme.GOLD if i < on else GameTheme.GOLD.darkened(0.4), 1.5, true)
	# 札
	var box := Rect2(0, 36, SIZE.x, 76)
	var body := PackedVector2Array([box.position + Vector2(38, 0), box.position + Vector2(box.size.x - 14, 0), Vector2(box.end.x, box.position.y + 14),
		Vector2(box.end.x, box.end.y - 14), box.end - Vector2(14, 0), Vector2(box.position.x + 38, box.end.y), Vector2(box.position.x, box.get_center().y)])
	draw_colored_polygon(body, Color(0.02, 0.065, 0.08, 0.92).lerp(color.darkened(0.62), 0.55 if reserved else (0.25 * breathe if ready else 0.0)))
	body.append(body[0])
	if ready or reserved:
		draw_polyline(body, Color(color, 0.25 + 0.25 * breathe), 8.0, true)
	draw_polyline(body, GameTheme.HILITE if reserved else (GameTheme.GOLD if ready else GameTheme.GOLD.darkened(0.45)), 2.0, true)
	# 技の印
	var c := Vector2(56, box.get_center().y)
	var ink := color.lerp(Color.WHITE, 0.35) if ready or reserved else color.darkened(0.45)
	draw_circle(c, 29.0, Color(0.02, 0.05, 0.07, 0.9), true, -1.0, true)
	draw_arc(c, 29.0, 0.0, TAU, 48, GameTheme.GOLD if ready or reserved else GameTheme.GOLD.darkened(0.45), 1.6, true)
	if style == &"meteor":
		var rock := c + Vector2(-7, 8)
		for k in 3:
			var off := Vector2(k - 1, k - 1) * 5.0
			draw_line(rock + off, rock + off + Vector2(20, -22) * (1.0 if k == 1 else 0.72), ink, 3.0 if k == 1 else 1.8, true)
		draw_circle(rock, 9.0, ink, true, -1.0, true)
		draw_circle(rock, 5.0, Color(1.0, 0.62, 0.28) if ready or reserved else ink.darkened(0.3), true, -1.0, true)
	elif style == &"gun":   # 弾が 3 発
		for k in 3:
			var x := c.x + 13.0 * (k - 1)
			draw_rect(Rect2(x - 4.0, c.y - 4.0, 8.0, 20.0), ink)
			draw_colored_polygon(PackedVector2Array([Vector2(x - 4, c.y - 6), Vector2(x - 2.6, c.y - 14), Vector2(x, c.y - 19), Vector2(x + 2.6, c.y - 14), Vector2(x + 4, c.y - 6)]),
				Color(1.0, 0.62, 0.28) if ready or reserved else ink.darkened(0.3))
	else:
		for k in 3:
			var turn := [-0.9, 0.0, 0.9][k] as float
			var tip := c + Vector2.from_angle(-PI * 0.5 + turn * 0.62) * 24.0
			var root := c + Vector2(0, 17)
			var side := (tip - root).orthogonal().normalized() * (4.0 if k == 1 else 2.6)
			draw_colored_polygon(PackedVector2Array([root, root.lerp(tip, 0.62) + side, tip, root.lerp(tip, 0.62) - side]), ink)

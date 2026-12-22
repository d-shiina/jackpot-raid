class_name EnemyPlate
extends Control
## 敵の頭の上に付く小さな表示（複数の敵がいるとき）。名前・HP・ブレイク・次の行動と、狙っている印。
## 押すとその敵を狙う。位置は BattleHud が毎コマ、映している場所に合わせる。

signal picked(index: int)
signal hovered(index: int, on: bool)

const SIZE := Vector2(188, 96)

var index := 0
var view := {}
var targeted := false
var _hover := false
var _shown := 0.0      # バーの長さ（なめらかに追いかける）
var _shown_break := 0.0
var _clock := 0.0
var _icon: TextureRect


func _init() -> void:
	size = SIZE
	_icon = BattleHud._icon(&"sword", 24)
	add_child(_icon)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(func() -> void:
		_hover = true
		hovered.emit(index, true))
	mouse_exited.connect(func() -> void:
		_hover = false
		hovered.emit(index, false))


func put(v: Dictionary, p_targeted: bool, instant: bool = false) -> void:
	view = v
	targeted = p_targeted
	var path := BattleHud.ICONS % view.intent.icon
	_icon.texture = load(path) if ResourceLoader.exists(path) else null
	if instant:
		_shown = _hp_rate()
		_shown_break = _break_rate()
	queue_redraw()


func _hp_rate() -> float:
	return clampf(float(view.get("hp", 0)) / maxf(view.get("max_hp", 1), 1.0), 0.0, 1.0)


func _break_rate() -> float:
	return 1.0 if view.get("broken", false) else clampf(float(view.get("break", 0)) / maxf(view.get("break_max", 1), 1.0), 0.0, 1.0)


func _process(delta: float) -> void:
	if view.is_empty() or not is_visible_in_tree():
		return
	_clock += delta
	_shown = lerpf(_shown, _hp_rate(), 1.0 - exp(-delta * 9.0))
	_shown_break = lerpf(_shown_break, _break_rate(), 1.0 - exp(-delta * 9.0))
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		picked.emit(index)
		accept_event()


func _draw() -> void:
	if view.is_empty():
		return
	var sans := GameTheme.sans(true)
	var mid := size.x * 0.5
	var it: Dictionary = view.intent
	# 次の行動の札
	var fs := 20
	var word: String = it.short + ("　→ %s" % view.aims if view.get("aims", "") != "" else "")
	if word.length() > 14:
		word = it.short + "　→ %d 人" % (str(view.aims).count("・") + 1)
	var w := sans.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 42.0
	var chip := Rect2(mid - w * 0.5, 0, w, 30)
	draw_style_box(_chip(it.color), chip)
	_icon.position = chip.position + Vector2(6, 3)
	OrnateDraw.text(self, sans, chip.position + Vector2(33, 22), word, fs, Color.WHITE)
	# 名前と HP、ブレイク
	var name_px := OrnateDraw.fit(GameTheme.serif(), view.name, 19, size.x - 8)
	var nw := GameTheme.serif().get_string_size(view.name, HORIZONTAL_ALIGNMENT_LEFT, -1, name_px).x
	OrnateDraw.text(self, GameTheme.serif(), Vector2(mid - nw * 0.5, 50), view.name, name_px, GameTheme.HILITE if targeted or _hover else GameTheme.TEXT)
	var bar := Rect2(14, 57, size.x - 28, 12)
	draw_rect(bar.grow(2), Color(0.02, 0.05, 0.06, 0.92))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * _shown, bar.size.y)), Color(0.84, 0.26, 0.22))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * _shown, 4)), Color(0.96, 0.46, 0.38))
	if int(view.barrier) > 0:   # バリアは HP の上に青く重ねる
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * minf(float(view.barrier) / maxf(view.max_hp, 1.0), 1.0), 5)), Color(0.55, 0.78, 1.0))
	draw_rect(bar.grow(2), Color(GameTheme.GOLD, 1.0 if targeted else 0.55), false, 1.5)
	if int(view.break_max) > 0:
		var b := Rect2(14, 73, size.x - 28, 5)
		draw_rect(b.grow(1), Color(0.02, 0.05, 0.06, 0.9))
		var c := Color(1.0, 0.72, 0.24)
		if view.broken:
			c = Color(1.0, 0.86, 0.5).lerp(Color(1.0, 0.45, 0.2), 0.5 + 0.5 * sin(_clock * 7.0))
		draw_rect(Rect2(b.position, Vector2(b.size.x * _shown_break, b.size.y)), c)
	OrnateDraw.text(self, sans, Vector2(16, 94), "%d" % view.hp + _guard_text(), 16, GameTheme.TEXT)
	if view.broken:
		OrnateDraw.text_right(self, sans, Vector2(size.x - 14, 94), "BREAK", 16, Color(1.0, 0.76, 0.34))
	# 狙っている印: 左右のかぎ括弧
	if targeted or _hover:
		var g := Color(GameTheme.MANA if targeted else GameTheme.GOLD, 0.95)
		var k := 3.0 * sin(_clock * 4.0) if targeted else 0.0
		for s: float in [-1.0, 1.0]:
			var x := mid + s * (size.x * 0.5 - 2.0 + k)
			draw_polyline(PackedVector2Array([Vector2(x - s * 9, 38), Vector2(x, 38), Vector2(x, 80), Vector2(x - s * 9, 80)]), g, 2.5, true)


func _guard_text() -> String:
	var s := ""
	if int(view.block) > 0:
		s += "　盾 %d" % view.block
	if int(view.barrier) > 0:
		s += "　壁 %d" % view.barrier
	if int(view.flee) > 0:
		s += "　逃走 %d" % view.flee
	return s


func _chip(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(color.darkened(0.35), 0.94)
	sb.border_color = color.lightened(0.35)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(15)
	return sb


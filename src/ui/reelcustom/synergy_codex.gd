class_name SynergyCodex
extends Control
## シナジー図鑑。全シナジーの並び・効果・いまの発動数・足りない絵柄。「あと 1 枚」を先に並べる。
## 札を押すと目標になり、リールの画面で必要な絵柄と場所を強調する（もう一度押すと外す）。

signal goal_chosen(id: StringName)

const COLS := 3

var cards: Array[CodexCard] = []
var _grid: GridContainer
var _cursor := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(GameTheme.BG, 0.985)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 18)
	add_child(col)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.add_child(_center("シナジー図鑑", &"title", GameTheme.HILITE))
	col.add_child(_center("同じリールの中で、並びが隣り合うと常に効く。端と端もつながっていて、逆順でもよい。札を押すと目標になる。", &"note", GameTheme.TEXT))
	var mid := CenterContainer.new()
	col.add_child(mid)
	_grid = GridContainer.new()
	_grid.columns = COLS
	_grid.add_theme_constant_override("h_separation", 18)
	_grid.add_theme_constant_override("v_separation", 18)
	mid.add_child(_grid)
	var foot := CenterContainer.new()
	col.add_child(foot)
	var b := FantasyButton.make("閉じる（C）", close)
	foot.add_child(b)
	b.focus_mode = Control.FOCUS_NONE


func _center(text: String, kind: StringName, color: Color) -> Label:
	var l := GameTheme.label(text, kind, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## rows: SynergyProgress.list()。holding: いま持っている絵柄（それで成立するものに印を付ける）。
func open(rows: Array[Dictionary], catalog: ReelCatalog, goal: StringName, holding: StringName) -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	cards.clear()
	for r in rows:
		var card := CodexCard.make(r, catalog, r.data.id == goal, holding != &"" and r.missing == [catalog.role_of(holding)])
		card.pressed.connect(_choose.bind(r.data.id if r.data.id != goal else &""))
		_grid.add_child(card)
		cards.append(card)
	_cursor = 0
	_move(0)
	visible = true


func close() -> void:
	visible = false
	AudioManager.play(&"ui_cancel")


func _choose(id: StringName) -> void:
	AudioManager.play(&"ui_select")
	visible = false
	goal_chosen.emit(id)


func _move(d: int) -> void:
	_cursor = clampi(_cursor + d, 0, cards.size() - 1)
	for i in cards.size():
		cards[i].set_cursor(i == _cursor)


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed:
		return
	match (event as InputEventKey).physical_keycode:
		KEY_LEFT: _move(-1)
		KEY_RIGHT: _move(1)
		KEY_UP: _move(-COLS)
		KEY_DOWN: _move(COLS)
		KEY_ENTER, KEY_KP_ENTER: cards[_cursor].pressed.emit()
		KEY_C, KEY_BACKSPACE, KEY_ESCAPE: close()
	get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventJoypadButton) or not event.pressed:
		return
	match (event as InputEventJoypadButton).button_index:
		JOY_BUTTON_DPAD_LEFT: _move(-1)
		JOY_BUTTON_DPAD_RIGHT: _move(1)
		JOY_BUTTON_DPAD_UP: _move(-COLS)
		JOY_BUTTON_DPAD_DOWN: _move(COLS)
		JOY_BUTTON_A: cards[_cursor].pressed.emit()
		JOY_BUTTON_B, JOY_BUTTON_Y: close()
	get_viewport().set_input_as_handled()

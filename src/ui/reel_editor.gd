class_name ReelEditor
extends Control
## リール編集画面（試作）。3 本のリール配列を俯瞰し、コマ同士の入れ替えをドラッグ＆ドロップで試して、確定かキャンセルを選ぶ。
## いま出来るのは「入れ替え」だけ。追加・削除・変換・強化・エンチャント、費用、制限の判定は、
## 改造処理（ロジック側）の入口が出来てからつなぐ。この画面は配列を直接は書き換えず、
## 確定時に confirmed シグナルで「入れ替えた後の配列」を渡す。

signal confirmed(strips: Array)
signal cancelled

const SLATE := Color(0.07, 0.10, 0.12, 0.94)
const GOLD := Color(0.86, 0.70, 0.36)
const INK := Color(0.97, 0.94, 0.84)
const CHANGED := Color(0.45, 0.95, 0.75)
const CELL := Vector2(150, 44)

var _symbol_set: SymbolSet
var _before: Array = []     # Array[Array[StringName]]
var _after: Array = []
var _columns: Array[VBoxContainer] = []
var _stats: Array[Label] = []
var _detail: Label
var _confirm: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = SLATE
	sb.border_color = GOLD
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", sb)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 60
	panel.offset_top = 40
	panel.offset_right = -60
	panel.offset_bottom = -40
	add_child(panel)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	panel.add_child(root)
	var title := _label("リール編集（試作）　コマをドラッグして、同じリールの別のコマへ落とすと入れ替わります", 24)
	title.add_theme_color_override("font_color", GOLD.lightened(0.25))
	root.add_child(title)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 26)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	for r in 3:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		body.add_child(col)
		col.add_child(_label(["左リール", "中リール", "右リール"][r], 22))
		var scroll := ScrollContainer.new()
		scroll.custom_minimum_size = Vector2(CELL.x * 2 + 30, 0)
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		col.add_child(scroll)
		var list := VBoxContainer.new()
		list.add_theme_constant_override("separation", 3)
		scroll.add_child(list)
		_columns.append(list)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 10)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(side)
	side.add_child(_label("絵柄の枚数と構成比", 22))
	var note := _label("構成比は配列に占める割合で、役の成立確率ではありません（成立確率は滑りと 5 ラインで変わります）。", 16)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.modulate.a = 0.75
	side.add_child(note)
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 22)
	side.add_child(srow)
	for r in 3:
		var l := _label("", 17)
		_stats.append(l)
		srow.add_child(l)
	_detail = _label("", 18)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(_detail)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 16)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	side.add_child(buttons)
	var cancel := Button.new()
	cancel.text = "キャンセル（Esc）"
	cancel.add_theme_font_size_override("font_size", 22)
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.pressed.connect(close)
	buttons.add_child(cancel)
	_confirm = Button.new()
	_confirm.text = "確定"
	_confirm.add_theme_font_size_override("font_size", 22)
	_confirm.focus_mode = Control.FOCUS_NONE
	_confirm.pressed.connect(_on_confirm)
	buttons.add_child(_confirm)


## 編集を始める。strips は ReelStrip の配列（読むだけ。書き換えない）。
func open(strips: Array, symbol_set: SymbolSet) -> void:
	_symbol_set = symbol_set
	_before.clear()
	_after.clear()
	for s: ReelStrip in strips:
		_before.append(s.symbols.duplicate())
		_after.append(s.symbols.duplicate())
	visible = true
	_refresh()


func close() -> void:
	if visible:
		visible = false
		cancelled.emit()


## 同じリールの 2 コマを入れ替える（確定までは画面の中だけ）。
func swap(reel: int, a: int, b: int) -> void:
	if a == b or reel < 0 or reel >= _after.size():
		return
	var arr: Array = _after[reel]
	var tmp: StringName = arr[a]
	arr[a] = arr[b]
	arr[b] = tmp
	_refresh()


func changed_count() -> int:
	var n := 0
	for r in _after.size():
		for i in _after[r].size():
			if _after[r][i] != _before[r][i]:
				n += 1
	return n


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_pressed() and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


func _on_confirm() -> void:
	visible = false
	confirmed.emit(_after.duplicate(true))


func _name(id: StringName) -> String:
	var d := _symbol_set.get_symbol(id)
	return d.display_name if d and d.display_name != "" else String(id)


func _refresh() -> void:
	for r in _columns.size():
		var list := _columns[r]
		for c in list.get_children():
			list.remove_child(c)
			c.queue_free()
		if r >= _after.size():
			continue
		var arr: Array = _after[r]
		# 配列は index の大きい方が上（回すと上から降りてくる順）
		for i in range(arr.size() - 1, -1, -1):
			var cell := KomaCell.new()
			cell.editor = self
			cell.reel = r
			cell.index = i
			var data := _symbol_set.get_symbol(arr[i])
			cell.setup(i, _name(arr[i]), data.texture if data else null, arr[i] != _before[r][i])
			list.add_child(cell)
		# 枚数と構成比
		var counts := {}
		for id: StringName in arr:
			counts[id] = counts.get(id, 0) + 1
		var ids := counts.keys()
		ids.sort_custom(func(x: StringName, y: StringName) -> bool: return counts[x] > counts[y])
		var lines := PackedStringArray(["%s（%d コマ）" % [["左", "中", "右"][r], arr.size()]])
		for id: StringName in ids:
			lines.append("%s　%d　%d%%" % [_name(id), counts[id], roundi(100.0 * counts[id] / arr.size())])
		_stats[r].text = "\n".join(lines)
	var n := changed_count()
	_confirm.disabled = n == 0
	_detail.text = "変更なし" if n == 0 else "変更したコマ：%d（緑の枠が改造後）\n追加・削除・変換・強化・エンチャントと、必要な素材・費用の表示は未実装です。" % n


func show_detail(reel: int, index: int) -> void:
	var id: StringName = _after[reel][index]
	var was: StringName = _before[reel][index]
	var text := "%s　%d 番：%s" % [["左リール", "中リール", "右リール"][reel], index, _name(id)]
	if was != id:
		text += "　（改造前：%s）" % _name(was)
	_detail.text = text


func _label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", INK)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## 配列の 1 コマ。ドラッグ元にも落とし先にもなる。
class KomaCell extends PanelContainer:
	var editor: ReelEditor
	var reel := 0
	var index := 0

	func setup(p_index: int, p_name: String, tex: Texture2D, changed: bool) -> void:
		custom_minimum_size = Vector2(ReelEditor.CELL.x * 2, ReelEditor.CELL.y)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.87, 0.85, 0.79)
		sb.border_color = ReelEditor.CHANGED if changed else Color(0.66, 0.50, 0.24)
		sb.set_border_width_all(3 if changed else 2)
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		add_theme_stylebox_override("panel", sb)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(row)
		var num := Label.new()
		num.text = "%02d" % p_index
		num.add_theme_color_override("font_color", Color(0.35, 0.30, 0.24))
		num.add_theme_font_size_override("font_size", 16)
		row.add_child(num)
		var pic := TextureRect.new()
		pic.texture = tex
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.custom_minimum_size = Vector2(40, 40)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(pic)
		var l := Label.new()
		l.text = p_name
		l.add_theme_color_override("font_color", Color(0.20, 0.16, 0.12))
		l.add_theme_font_size_override("font_size", 20)
		row.add_child(l)
		mouse_entered.connect(func() -> void: editor.show_detail(reel, index))

	func _get_drag_data(_at: Vector2) -> Variant:
		var preview := Label.new()
		preview.text = "入れ替え"
		set_drag_preview(preview)
		return {"reel": reel, "index": index}

	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		return data is Dictionary and data.get("reel", -1) == reel and data.get("index", -1) != index

	func _drop_data(_at: Vector2, data: Variant) -> void:
		editor.swap(reel, data.index, index)

class_name RelicList
extends Control
## 持っているレリックの一覧。名前・レア度・効果の文をまとめて読める（Tab かレリックの札を押して開く）。
## 見た目だけで、結果には関わらない。開いている間もゲームの入力は止めない。

signal closed

const RARITY := {
	"common": ["コモン", "C2D3D4"], "uncommon": ["アンコモン", "69EDC7"], "rare": ["レア", "85CEFF"],
	"epic": ["エピック", "D5ADFF"], "legendary": ["レジェンダリー", "FFD87C"], "cursed": ["呪い", "FF897B"],
}

var _panel: OrnamentPanel
var _count: Label
var _rows: VBoxContainer
var _scroll: ScrollContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(GameTheme.BG, 0.62)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = OrnamentPanel.make(&"panel", Vector2(36, 28), true)
	_panel.custom_minimum_size.x = 1040
	center.add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	_panel.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 18)
	col.add_child(head)
	head.add_child(GameTheme.label("所持レリック", &"title", GameTheme.HILITE))
	_count = GameTheme.label("", &"body", GameTheme.SUB)
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(_count)
	var rule := HudRule.new()
	rule.custom_minimum_size = Vector2(300, 12)
	col.add_child(rule)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(_scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 10)
	_scroll.add_child(_rows)
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_theme_constant_override("separation", 20)
	col.add_child(foot)
	var hint := GameTheme.label("Tab / Esc / 外側をクリックで閉じる", &"note", GameTheme.SUB)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(hint)
	var b := FantasyButton.make("閉じる", close)
	b.focus_mode = Control.FOCUS_NONE
	foot.add_child(b)


func is_open() -> bool:
	return visible


## growth は Loadout.growth_view()。いま開いている装備の力を、レリックの下に添える。
func toggle(relics: Array, growth: Array = []) -> void:
	if visible:
		close()
	else:
		open(relics, growth)


func open(relics: Array, growth: Array = []) -> void:
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	_count.text = "%d 個" % relics.size()
	if relics.is_empty():
		var none := GameTheme.label("まだレリックを持っていません。宝物庫・強敵・行商人から手に入ります。", &"body", GameTheme.SUB)
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_rows.add_child(none)
	for rl: Dictionary in relics:
		_rows.add_child(_row(rl))
	var power := PackedStringArray()
	for g: Dictionary in growth:
		if g.open:
			power.append_array(g.lines)
	if not power.is_empty():
		_rows.add_child(_row({"label": "装備の力", "description": "\n".join(power), "rarity": "legendary"}, ""))
	# 行が多いときだけスクロールする（画面の 6 割まで）
	_scroll.custom_minimum_size.y = 0
	visible = true
	_fit.call_deferred()
	_panel.appear()


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func _fit() -> void:
	var limit := size.y * 0.6
	_scroll.custom_minimum_size.y = minf(_rows.get_combined_minimum_size().y, limit)


func _row(rl: Dictionary, note: String = "-") -> Control:
	var rarity: Array = RARITY.get(str(rl.get("rarity", "common")), RARITY["common"])
	var accent := Color(str(rarity[1]))
	var plate := OrnamentPanel.make(&"chip", Vector2(22, 14))
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	plate.add_child(box)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	box.add_child(top)
	top.add_child(GameTheme.label(str(rl.get("label", "")), &"heading", accent))
	var tag := GameTheme.label(str(rarity[0]) if note == "-" else note, &"note", Color(accent, 0.85))
	tag.size_flags_vertical = Control.SIZE_SHRINK_END
	top.add_child(tag)
	var desc := GameTheme.label(str(rl.get("description", "")), &"body", GameTheme.TEXT)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size.x = 900
	box.add_child(desc)
	return plate


func _gui_input(event: InputEvent) -> void:
	# パネルの外側をクリックしたら閉じる
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not _panel.get_global_rect().has_point((event as InputEventMouseButton).global_position):
			close()
			accept_event()

class_name MarkingTooltip
extends PanelContainer
## 絵柄の説明（名前・基本効果・いまの倍率・リールごとの枚数・関連する装備やレリック）。
## 中身は SymbolMarkInfo.describe() の結果をそのまま出す。

const WIDTH := 460.0
const RELATED_MAX := 3
const REEL_NAMES: Array[String] = ["左", "中", "右"]

var _name: Label
var _percent: Label
var _effect: Label
var _counts: Array[Label] = []
var _related: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(GameTheme.BG, 0.94)
	sb.border_color = GameTheme.GOLD
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.shadow_color = Color(0, 0, 0, 0.4)
	sb.shadow_size = 10
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 10
	sb.content_margin_bottom = 12
	add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(head)
	_name = GameTheme.label("", &"heading", GameTheme.HILITE)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_name)
	_percent = GameTheme.label("", &"body", GameTheme.MANA)
	head.add_child(_percent)
	_effect = _wrapped(&"body", GameTheme.TEXT)
	v.add_child(_effect)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(row)
	for r in REEL_NAMES.size():
		var l := GameTheme.label("", &"note", GameTheme.SUB)
		row.add_child(l)
		_counts.append(l)
	_related = _wrapped(&"note", GameTheme.GOLD)
	v.add_child(_related)
	visible = false


func _wrapped(kind: StringName, color: Color) -> Label:
	var l := GameTheme.label("", kind, color)
	l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	l.custom_minimum_size.x = WIDTH - 40.0
	return l


## anchor_top: 一覧のアイコンの上端の中央（親の座標）。
func show_info(info: Dictionary, anchor_top: Vector2) -> void:
	_name.text = info.name
	_percent.text = "倍率 —" if int(info.percent) < 0 else "現在の倍率 ×%.2f" % (int(info.percent) / 100.0)
	_effect.text = info.effect
	for r in _counts.size():
		_counts[r].text = "%sリール %d 枚" % [REEL_NAMES[r], info.counts[r] if r < info.counts.size() else 0]
	var related: PackedStringArray = info.related
	_related.visible = not related.is_empty()
	var text := "\n".join(related.slice(0, RELATED_MAX))
	if related.size() > RELATED_MAX:
		text += "\nほか %d 件" % (related.size() - RELATED_MAX)
	_related.text = text
	visible = true
	reset_size()
	var limit := (get_parent() as Control).size.x
	position = Vector2(clampf(anchor_top.x - size.x * 0.5, 0.0, maxf(limit - size.x, 0.0)), anchor_top.y - size.y - 14.0)

class_name DepthPicker
extends OrnamentPanel
## 深度（D-090）を選ぶ札。◀ 深度 n ▶ と、その深度で変わること。主人公を選ぶ画面と、オンラインの部屋で使う。
## 選べるのは 0 から top まで。決まりの文は RunState.depth_laws_text から作る。

signal changed(depth: int)

const WIDTH := 620.0

var depth := 0
var top := 0
## 変えられるか（オンラインでは部屋の主だけ）。
var editable := true
## 十字キーで選んでいる枠か（見出しに印を付ける）。
var focused := false

var _title: Label
var _force: Label
var _laws: Label
var _arrows: Array[Button] = []
var _rules: RunRules


static func create(p_top: int, p_depth: int, p_editable: bool = true) -> DepthPicker:
	var p := DepthPicker.new()
	p.style = &"card"
	p.content = Vector2(22, 14)
	p.top = p_top
	p.depth = clampi(p_depth, 0, p_top)
	p.editable = p_editable
	p._build()
	return p


func _build() -> void:
	_rules = load("res://data/run_rules.tres")
	custom_minimum_size.x = WIDTH
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	add_child(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	v.add_child(h)
	for step: int in [-1, 1]:
		var b := Button.new()
		b.text = "◀" if step < 0 else "▶"
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_color_override("font_color", GameTheme.GOLD)
		b.custom_minimum_size = Vector2(38, 34)
		b.pressed.connect(cycle.bind(step))
		b.visible = editable
		h.add_child(b)
		_arrows.append(b)
		if step < 0:
			_title = GameTheme.label("", &"heading", GameTheme.HILITE)
			_title.custom_minimum_size.x = 150
			_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			h.add_child(_title)
	_force = GameTheme.label("", &"note", GameTheme.TEXT)
	h.add_child(_force)
	_laws = GameTheme.label("", &"note", GameTheme.SUB)
	_laws.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_laws.custom_minimum_size = Vector2(WIDTH - 60.0, 50)
	v.add_child(_laws)
	refresh()


func cycle(step: int) -> void:
	var next := clampi(depth + step, 0, top)
	if not editable or next == depth:
		AudioManager.play(&"ui_cancel")
		return
	depth = next
	AudioManager.play(&"ui_select")
	refresh()
	changed.emit(depth)


func refresh() -> void:
	_title.text = ("▸ " if focused else "") + "深度 %d" % depth
	_force.text = "敵の HP +%d%%　攻撃 +%d%%" % [_rules.depth_hp_percent * depth, _rules.depth_attack_percent * depth] if depth > 0 else "ふつうの難しさ"
	var laws := PackedStringArray()
	for l in RunState.depth_laws_text(_rules, depth):
		laws.append(l.text)
	if not laws.is_empty():
		_laws.text = "・".join(laws)
	elif top < _rules.depth_max:
		_laws.text = "深度 %d を踏破すると、深度 %d が開く" % [top, top + 1]
	else:
		_laws.text = "すべての深度が開いている"
	_arrows[0].modulate.a = 1.0 if depth > 0 else 0.3
	_arrows[1].modulate.a = 1.0 if depth < top else 0.3

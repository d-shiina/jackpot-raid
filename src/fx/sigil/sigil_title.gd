class_name SigilTitle
extends Control
## 「ALL PERFECT」の専用文字。10 の文字が魔法陣の円周から飛んできて、1 行に噛み合う。

const TEXT := "ALL PERFECT"
const SHADER := preload("res://shaders/sigil/sigil_title.gdshader")

@export var font: Font
@export var font_size: int = 138
@export var spacing: float = 6.0
## 行の中心の高さ（画面の高さに対する割合）。リールの出目と戦闘の数字に重ねない。
@export_range(0.0, 1.0) var center_y: float = 0.315
## 文字が飛び始める円の半径（画面の高さに対する割合）。
@export var ring: float = 0.62

var _letters: Array[Label] = []
var _mats: Array[ShaderMaterial] = []
var _x: PackedFloat32Array = []
var _w: PackedFloat32Array = []
var _width := 0.0
var _line := 0.0            # 飾り線の伸び
var _alpha := 0.0
var _heat := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for ch in TEXT:
		var w := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		if ch != " ":
			var l := Label.new()
			l.text = ch
			l.add_theme_font_override("font", font)
			l.add_theme_font_size_override("font_size", font_size)
			l.add_theme_color_override("font_color", Color.WHITE)
			l.add_theme_color_override("font_outline_color", Color(0.03, 0.14, 0.15))
			l.add_theme_constant_override("outline_size", 22)
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var m := ShaderMaterial.new()
			m.shader = SHADER
			m.set_shader_parameter("height", font.get_height(font_size))
			m.set_shader_parameter("offset_x", _width)
			l.material = m
			add_child(l)
			_letters.append(l)
			_mats.append(m)
			_x.append(_width)
			_w.append(w)
		_width += w * (0.62 if ch == " " else 1.0) + spacing
	_width -= spacing
	visible = false


## age: 飛び始めてからの秒数。land: 着地までの秒数。out: 消えていく割合（0〜1）。
func apply(age: float, land: float, out: float) -> void:
	visible = age >= 0.0 and out < 1.0
	if not visible:
		return
	var view := get_viewport_rect().size
	var linear := RenderInfo.linear_canvas(get_viewport())
	var fit := minf(1.0, view.x * 0.86 / _width)
	var h := font.get_height(font_size)
	var c := Vector2(view.x * 0.5, view.y * center_y)
	var after := maxf(age - land, 0.0)
	_heat = 0.85 * exp(-after * 9.0) if age >= land else 0.0
	for i in _letters.size():
		var f := float(i) / (_letters.size() - 1)
		# 両端の文字から順に出て、同時に着地する
		var from := land * 0.45 * (1.0 - absf(f * 2.0 - 1.0))
		var k := clampf((age - from) / maxf(land - from, 0.01), 0.0, 1.0)
		var e := k * k * (3.0 - 2.0 * k)
		e = e * e
		var a := (f - 0.5) * TAU * 0.92
		var start := Vector2(view.x * 0.5, view.y * 0.5) + Vector2(sin(a), -cos(a)) * view.y * ring
		var goal := c + Vector2((_x[i] + _w[i] * 0.5 - _width * 0.5) * fit * (1.0 + 0.16 * out * out), -26.0 * out)
		var size := lerpf(1.9, 1.0, e) * fit
		if age >= land:
			size *= 1.0 + 0.20 * exp(-after * 11.0) * cos(after * 26.0)
		var l := _letters[i]
		l.pivot_offset = Vector2(_w[i] * 0.5, h * 0.5)
		l.position = start.lerp(goal, e) - l.pivot_offset
		l.rotation = lerp_angle(a, 0.0, e)
		l.scale = Vector2.ONE * size
		l.modulate.a = smoothstep(0.0, 0.35, k) * (1.0 - out)
		_mats[i].set_shader_parameter("linear_canvas", linear)
		_mats[i].set_shader_parameter("heat", _heat)
		_mats[i].set_shader_parameter("glint", -200.0 + (_width + 500.0) * clampf((after - 0.10) / 0.42, 0.0, 1.0))
	_line = 1.0 - pow(1.0 - clampf(after / 0.22, 0.0, 1.0), 3.0)
	_alpha = 1.0 - out
	queue_redraw()


## 上下の細い飾り線と、中央・両端の菱形。
func _draw() -> void:
	if _line < 0.05:
		return
	var view := get_viewport_rect().size
	var fit := minf(1.0, view.x * 0.86 / _width)
	var half := _width * 0.5 * fit * _line * 1.04
	var gold := Color(1.0, 0.82, 0.42, _alpha)
	var clear := Color(gold, 0.0)
	var h := font.get_height(font_size) * 0.40 * fit
	for s: float in [-1.0, 1.0]:
		var y := view.y * center_y + s * h + (6.0 if s > 0.0 else -2.0)
		for lr: float in [-1.0, 1.0]:
			var a := Vector2(view.x * 0.5 + lr * 22.0, y)
			var b := Vector2(view.x * 0.5 + lr * half, y)
			draw_polyline_colors(PackedVector2Array([a, a.lerp(b, 0.6), b]), PackedColorArray([gold, gold, clear]), 3.0, true)
			draw_polyline_colors(PackedVector2Array([a + Vector2(0, s * 7.0), a.lerp(b, 0.45) + Vector2(0, s * 7.0)]), PackedColorArray([Color(0.35, 0.95, 0.88, _alpha), Color(0.35, 0.95, 0.88, 0.0)]), 2.0, true)
		var d := 9.0 * _line
		var m := Vector2(view.x * 0.5, y)
		draw_colored_polygon(PackedVector2Array([m + Vector2(0, -d), m + Vector2(d, 0), m + Vector2(0, d), m + Vector2(-d, 0)]), gold)

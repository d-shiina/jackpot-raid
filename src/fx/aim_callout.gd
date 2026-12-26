class_name AimCallout
extends Control
## 「〇〇を狙え！」の表示。告知済みのボーナスを持ち越した回転（SlotGame.aim_prompt）で、
## リールの上へ絵柄と文字の帯が飛び込み、そのあと小さな札になって全リールが止まるまで残る。
## 見た目だけ。リール窓には重ねず、判定ラインの通過や押す瞬間には反応しない（停止の合図にしない）。

const CONFIG := preload("res://data/aim_callout.tres")
const NAMES := {&"seven": "紅の環", &"rainbow_seven": "虹の環", &"bar": "紺の三角"}

var symbol: StringName = &""

var _atlas: SymbolAtlas
var _index := 0
var _color := GameTheme.HILITE
var _t := 0.0
var _leaving := -1.0


func setup(cabinet: Cabinet3D) -> void:
	_atlas = cabinet.symbol_atlas
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	visible = false
	cabinet.machine.all_reels_stopped.connect(func(_i: PackedInt32Array) -> void: finish())


func play(p_symbol: StringName, index: int) -> void:
	symbol = p_symbol
	_index = maxi(index, 0)
	_color = Cabinet3D.WIN_LINE.color_of(p_symbol)
	_t = 0.0
	_leaving = -1.0
	visible = true
	queue_redraw()


func is_showing() -> bool:
	return visible and _leaving < 0.0


func finish() -> void:
	if is_showing():
		_leaving = 0.0


func _process(delta: float) -> void:
	if not visible:
		return
	var real := delta / maxf(Engine.time_scale, 0.01)
	_t += real
	if _leaving >= 0.0:
		_leaving += real / 0.18
		if _leaving >= 1.0:
			visible = false
			return
	queue_redraw()


func _draw() -> void:
	var c := CONFIG
	var slam := clampf(_t / c.slam_time, 0.0, 1.0)
	var settle := smoothstep(0.0, 1.0, clampf((_t - c.slam_time - c.hold_time) / c.settle_time, 0.0, 1.0))
	var alpha := 1.0 - clampf(_leaving, 0.0, 1.0)
	var k := lerpf(1.0, c.badge_scale, settle)
	var center := Vector2(size.x * 0.5, size.y * lerpf(c.band_y, c.badge_y, settle))
	var h := size.y * c.band_height * k
	var pulse := 0.0 if FxSettings.reduce_flashing else (0.5 - 0.5 * cos(_t * TAU / c.pulse_time)) * c.pulse_amount
	_draw_band(center, h, slam, settle, alpha, pulse)
	# 絵柄は左から、文字は右から飛び込む
	var text: String = "%s を狙え！" % NAMES.get(symbol, String(symbol))
	var font := GameTheme.serif()
	var fs := int(h * 0.52)
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var icon := h * 1.02
	var gap := h * 0.14
	var total := icon + gap + tw
	var ease_in := 1.0 - pow(1.0 - slam, 3.0)
	var off := (1.0 - ease_in) * size.x * 0.6
	var left := center.x - total * 0.5
	var at := Vector2(left + icon * 0.5 - off, center.y)
	var pop := 1.0 + 0.14 * sin(PI * clampf((_t - c.slam_time) / 0.18, 0.0, 1.0))
	var glow := Color(_color.lerp(GameTheme.HILITE, 0.35), alpha * (0.55 + pulse))
	draw_circle(at, icon * 0.56 * pop, Color(glow, glow.a * 0.45))
	draw_circle(at, icon * 0.5 * pop, Color(0.96, 0.92, 0.80, alpha))
	draw_arc(at, icon * 0.5 * pop, 0.0, TAU, 64, Color(GameTheme.GOLD, alpha), maxf(h * 0.03, 2.0), true)
	var cell := Vector2(SymbolAtlas.CELL, SymbolAtlas.CELL)
	var src := Rect2(Vector2(_index % _atlas.grid.x, _index / _atlas.grid.x) * cell, cell).grow(-10.0)
	var s := icon * 0.74 * pop
	draw_texture_rect_region(_atlas.texture, Rect2(at - Vector2(s, s) * 0.5, Vector2(s, s)), src, Color(1, 1, 1, alpha))
	var base := Vector2(left + icon + gap + off, center.y + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5)
	draw_string_outline(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(maxf(h * 0.11, 6.0)), Color(0.13, 0.03, 0.03, alpha))
	draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.95, 0.78, alpha).lerp(Color(1, 1, 1, alpha), pulse))


## 両端が消えていく帯。縁は金、地は絵柄の色を沈めた色。
func _draw_band(center: Vector2, h: float, slam: float, settle: float, alpha: float, pulse: float) -> void:
	var half := lerpf(size.x * 0.5, size.y * 0.30, settle)
	var tall := h * 0.5 * slam
	var core := Color(_color.r * 0.36, _color.g * 0.20, _color.b * 0.22).lerp(Color(0.16, 0.03, 0.04), 0.45)
	core.a = 0.93 * alpha
	_strip(center, half, -tall, tall, core)
	var edge := Color(GameTheme.HILITE.lerp(_color, 0.25), alpha * (0.8 + pulse * 0.5))
	var w := maxf(h * 0.03, 2.0)
	_strip(center, half, -tall - w, -tall, edge)
	_strip(center, half, tall, tall + w, edge)
	# 飛び込みの間だけ、帯の上を光が走る
	if settle <= 0.0 and not FxSettings.reduce_flashing:
		var run := clampf((_t - CONFIG.slam_time) / 0.45, 0.0, 1.0)
		if run > 0.0 and run < 1.0:
			var x := lerpf(-0.8, 0.8, run) * half
			_strip(center + Vector2(x, 0), half * 0.22, -tall, tall, Color(1.0, 0.92, 0.70, 0.40 * alpha * (1.0 - run)))


func _strip(center: Vector2, half: float, top: float, bottom: float, color: Color) -> void:
	var none := Color(color, 0.0)
	var xs := [-half, -half * 0.62, half * 0.62, half]
	var cs := [none, color, color, none]
	for i in 3:
		var a: Vector2 = center + Vector2(xs[i], 0.0)
		var b: Vector2 = center + Vector2(xs[i + 1], 0.0)
		draw_polygon(PackedVector2Array([a + Vector2(0, top), b + Vector2(0, top), b + Vector2(0, bottom), a + Vector2(0, bottom)]),
			PackedColorArray([cs[i], cs[i + 1], cs[i + 1], cs[i]]))

class_name ResonanceFullStage
extends CanvasLayer
## FULL BOARD（9 マスすべて同じ絵柄）の全画面演出。暗転 → 静寂 → 十字と X の魔法陣（GRAND CROSS）→ カットイン → 大爆発。
## 爆発の瞬間に exploded を出し、結果の表示はそこから始まる。Enter・右クリックで爆発まで飛ばせる。
## 結果はもう確定しているので、途中でやめても何も変わらない。

signal exploded

const BAND := 300.0

var _config: ResonanceFxConfig
var _color: Color
var _symbol: StringName
var _portrait: Texture2D
var _short := false
var _rect: ColorRect
var _mat: ShaderMaterial
var _band: Control
var _title: Label
var _t := 0.0
var _boom := 0.0          # 爆発の時刻
var _cues := 0
var _done := false
var _stage: SlotStage3D
var _k := 1.0
var _hushed := false


func setup(stage: SlotStage3D, config: ResonanceFxConfig, color: Color, symbol: StringName, portrait: Texture2D, short: bool) -> void:
	_stage = stage
	_config = config
	_color = color
	_symbol = symbol
	_portrait = portrait
	_short = short
	_k = config.full_short_scale if short else 1.0
	_boom = config.full_dark * _k + config.full_hush + config.full_cross * _k + (0.0 if short else config.full_cut_in)


func _ready() -> void:
	layer = 14   # HUD より上、設定メニュー（20）より下
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/resonance_full.gdshader")
	_mat.set_shader_parameter("linear_out", RenderInfo.linear_canvas(get_viewport()))
	_mat.set_shader_parameter("color", Vector3(_color.r, _color.g, _color.b))
	_rect.material = _mat
	add_child(_rect)
	_band = Control.new()
	_band.set_anchors_preset(Control.PRESET_FULL_RECT)
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band.clip_contents = true
	_band.draw.connect(_draw_band)
	add_child(_band)
	_title = Label.new()
	_title.add_theme_font_override("font", GameTheme.serif())
	_title.add_theme_font_size_override("font_size", 104)
	_title.add_theme_color_override("font_color", Color(1.0, 0.95, 0.80))
	_title.add_theme_color_override("font_outline_color", _color.darkened(0.75))
	_title.add_theme_constant_override("outline_size", 20)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.visible = false
	add_child(_title)
	_update_window()
	AudioManager.pause_bgm(0.06)
	_hushed = true


func _update_window() -> void:
	var view := get_viewport().get_visible_rect().size
	var cab := _stage.cabinet
	var cam := _stage.camera
	var a := cam.unproject_position(cab.cell_position(0, -1))
	var b := cam.unproject_position(cab.cell_position(2, 1))
	var cell := (cam.unproject_position(cab.cell_position(1, 0)) - cam.unproject_position(cab.cell_position(1, -1))).y * 0.5
	_mat.set_shader_parameter("view", view)
	_mat.set_shader_parameter("focus", cam.unproject_position(cab.cell_position(1, 0)))
	_mat.set_shader_parameter("window", Vector4(a.x - cell, a.y - cell, b.x + cell, b.y + cell))


func _unhandled_input(event: InputEvent) -> void:
	var skip: bool = event is InputEventKey and event.pressed and not event.echo and (event.physical_keycode == KEY_ENTER or event.physical_keycode == KEY_KP_ENTER)
	skip = skip or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT)
	if skip and _t < _boom:
		_t = _boom
		_cues = 3
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_t += delta / maxf(Engine.time_scale, 0.01)
	var c := _config
	var dark := c.full_dark * _k
	var cross_at := dark + c.full_hush
	var cut_at := cross_at + c.full_cross * _k
	var len := c.full_cross * _k
	if _cues < 1 and _t >= cross_at:
		_cues = 1
		AudioManager.play(&"full_charge_short" if _short else &"full_charge")
		_show_title("GRAND CROSS")
	if _cues < 2 and _t >= cut_at:
		_cues = 2
		if not _short:
			_title.visible = false
			AudioManager.play(&"full_cut_in")
	if not _done and _t >= _boom:
		_explode()
	var after := _t - _boom
	var run := clampf((_t - cross_at) / len, 0.0, 1.0)
	var out := clampf(after / c.full_fade, 0.0, 1.0)
	var hold := 1.0 if after < 0.0 else maxf(1.0 - after * 5.0, 0.0)
	_mat.set_shader_parameter("dark", smoothstep(0.0, dark, _t) * hold)
	_mat.set_shader_parameter("cross_open", ease(clampf(run / 0.35, 0.0, 1.0), 0.3) * hold)
	_mat.set_shader_parameter("x_open", ease(clampf((run - 0.35) / 0.35, 0.0, 1.0), 0.3) * hold)
	_mat.set_shader_parameter("ring_open", ease(clampf((run - 0.15) / 0.7, 0.0, 1.0), 0.6) * hold)
	_mat.set_shader_parameter("gather", clampf((_t - cross_at) / maxf(_boom - cross_at, 0.1), 0.0, 1.0) * hold)
	_mat.set_shader_parameter("burst", out if after >= 0.0 else -1.0)
	_mat.set_shader_parameter("flash", FxSettings.flash_amount(0.95) * exp(-after * 7.0) if after >= 0.0 else 0.0)
	_mat.set_shader_parameter("time_sec", _t)
	_band.queue_redraw()
	if out >= 1.0:
		queue_free()


func _explode() -> void:
	_done = true
	_title.visible = false
	AudioManager.play(&"full_burst")
	_hushed = false
	AudioManager.restore_bgm(1.2)
	_stage.camera.shake(FxSettings.shake_amount(1.1), 0.7)
	_stage.cabinet.flash_gems(3.0)
	exploded.emit()


## 途中でやめる。止めていた BGM は戻す。
func stop() -> void:
	if _hushed:
		_hushed = false
		AudioManager.restore_bgm(0.3)
	queue_free()


func _exit_tree() -> void:
	if _hushed:
		AudioManager.restore_bgm(0.3)


func _show_title(text: String) -> void:
	var view := get_viewport().get_visible_rect().size
	_title.text = text
	_title.reset_size()
	_title.pivot_offset = _title.size * 0.5
	_title.position = Vector2(view.x * 0.5, view.y * 0.16) - _title.size * 0.5
	_title.visible = true
	_title.modulate.a = 0.0
	_title.scale = Vector2(1.5, 1.0)
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_property(_title, "modulate:a", 1.0, 0.25)
	tw.parallel().tween_property(_title, "scale", Vector2.ONE, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


## カットイン: 斜めの帯にキャラクターの顔と、覚醒した絵柄の名前。
func _draw_band() -> void:
	if _short or _portrait == null:
		return
	var t := _t - (_boom - _config.full_cut_in)
	if t < 0.0 or _done:
		return
	var size := _band.size
	var open := ease(clampf(t / 0.16, 0.0, 1.0), 0.25)
	var h := BAND * open
	var w := size.x + 500.0
	_band.draw_set_transform(size * Vector2(0.5, 0.52), deg_to_rad(-6.0))
	_band.draw_rect(Rect2(-w * 0.5, -h * 0.5, w, h), _color.darkened(0.82))
	for i in 26:
		var y := -h * 0.5 + h * fposmod(i * 0.381, 1.0)
		var x := w * 0.5 - fposmod(i * 317.0 + _t * (1900.0 + 200.0 * (i % 5)), w + 600.0)
		_band.draw_line(Vector2(x, y), Vector2(x + 380.0 + 60.0 * (i % 4), y), Color(_color.lerp(Color.WHITE, 0.4), 0.22), 3.0)
	# 顔: 帯の高さで切り取る（目のあたりを中心に）
	var slide := 130.0 * (1.0 - ease(clampf(t / 0.30, 0.0, 1.0), 0.2)) - t * 26.0
	var pw := 620.0
	var tex := Vector2(_portrait.get_size())
	var part := tex.y * h / pw
	_band.draw_texture_rect_region(_portrait, Rect2(-w * 0.5 + 330.0 - slide, -h * 0.5, pw, h), Rect2(0.0, tex.y * 0.56 - part * 0.5, tex.x, part))
	for s: float in [-1.0, 1.0]:
		_band.draw_line(Vector2(-w * 0.5, s * h * 0.5), Vector2(w * 0.5, s * h * 0.5), _color.lerp(Color.WHITE, 0.35), 6.0, true)
	var ink := clampf((t - 0.12) / 0.12, 0.0, 1.0)
	var serif := GameTheme.serif()
	OrnateDraw.text(_band, serif, Vector2(-120.0 + slide, 18.0), str(SpinAction.NAMES.get(_symbol, "")) + "の極致", 104, Color(1.0, 0.96, 0.86, ink))
	OrnateDraw.text(_band, GameTheme.sans(true), Vector2(-112.0 + slide, 76.0), "9 マスの共鳴が 1 つになる", 30, Color(_color.lerp(Color.WHITE, 0.6), ink))

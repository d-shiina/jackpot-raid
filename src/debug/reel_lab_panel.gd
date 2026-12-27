class_name ReelLabPanel
extends PanelContainer
## 刻印の見せ方（A・B・C）・リールの速さ・帯の素材を、その場で切り替えて比べるための開発用の小さな板（F8）。
## 本番の戦闘と練習モードの両方で使う。絵柄・配列・判定の幅はどちらも変えないので、同じ条件で比べられる。
## 出している数字は計算（1 コマの時間・判定の幅）と、この端末での実測（fps・押してから止まるまで）。人の感じ方は測っていない。

var cabinet: Cabinet3D
var rules: GameRules
## 回転中でも速さをすぐ変えるか（開発用。ふだんの設定からの変更は次の回転から効く）。
var at_once := true

var _styles: Array[Button] = []
var _speeds: Array[Button] = []
var _surfaces: Array[Button] = []
var _text: Label
var _pressed := {}
var _last_stop := -1.0
var _wait := 0.0


## 速さ koma_per_sec のときの時間の一覧（ミリ秒）。止まるまでは、滑り 0 の最短と、最大まで滑った最長。
static func timing(koma_per_sec: float, strip_len: int, windows_mk: PackedInt32Array, max_slip: int, fps: float = 60.0) -> Dictionary:
	var koma := 1000.0 / koma_per_sec
	var win := PackedFloat32Array()
	for w in windows_mk:
		win.append(koma * w / 1000.0)
	return {"koma_ms": koma, "turn_ms": koma * strip_len, "frames": fps / koma_per_sec, "windows_ms": win, "stop_max_ms": koma * (max_slip + 1)}


func setup(p_cabinet: Cabinet3D, p_rules: GameRules) -> void:
	cabinet = p_cabinet
	rules = p_rules
	add_theme_stylebox_override("panel", UiSkin.panel(16))
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	grow_vertical = Control.GROW_DIRECTION_BOTH
	position.x += 20
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	box.add_child(GameTheme.label("リールの比較（F8 で閉じる）", &"note", GameTheme.HILITE))
	_styles = _row(box, FxSettings.MARK_STYLE_NAMES, func(i: int) -> void: FxSettings.mark_style = i)
	var names := []
	for v in SlotConfig.SPEED_MODES:
		names.append("%d" % v)
	_speeds = _row(box, names, _set_speed)
	_surfaces = _row(box, ReelFxConfig.SURFACE_NAMES, _set_surface)
	_text = GameTheme.label("", &"note", GameTheme.TEXT)
	box.add_child(_text)
	cabinet.machine.reel_stop_accepted.connect(func(reel: int, _info: Dictionary) -> void: _pressed[reel] = Time.get_ticks_usec())
	cabinet.machine.reel_stopped.connect(_on_stopped)
	FxSettings.changed.connect(_refresh)
	visible = false
	_refresh()


func toggle() -> void:
	visible = not visible
	_refresh()


func _row(box: Node, names: Array, pick: Callable) -> Array[Button]:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	box.add_child(row)
	var list: Array[Button] = []
	for i in names.size():
		var b := UiKit.button(row, names[i], pick.bind(i))
		b.toggle_mode = true
		list.append(b)
	return list


func _set_speed(i: int) -> void:
	FxSettings.reel_speed_mode = i
	if at_once:
		cabinet.machine.apply_base_speed(cabinet.seen_usec())


## 帯の素材（保存しない。決めた素材は data/reel_fx_config.tres に書く）。
func _set_surface(i: int) -> void:
	cabinet.fx_config.surface = i as ReelFxConfig.Surface
	cabinet.apply_fx_config()
	_refresh()


func _on_stopped(reel: int, _index: int) -> void:
	if _pressed.has(reel):
		_last_stop = (Time.get_ticks_usec() - int(_pressed[reel])) / 1000.0
		_pressed.erase(reel)
		_refresh()


func _process(delta: float) -> void:
	_wait -= delta
	if visible and _wait <= 0.0:
		_wait = 0.5
		_refresh()


func _refresh() -> void:
	if not visible or _text == null:
		return
	for i in _styles.size():
		_styles[i].set_pressed_no_signal(i == FxSettings.mark_style)
	for i in _surfaces.size():
		_surfaces[i].set_pressed_no_signal(i == cabinet.fx_config.surface)
	for i in _speeds.size():
		_speeds[i].set_pressed_no_signal(i == FxSettings.reel_speed_mode)
	var speed := SlotConfig.SPEED_MODES[FxSettings.reel_speed_mode]
	var t := timing(speed, cabinet.config.strips[0].length(), rules.aim_windows(false, FxSettings.aim_window_percent), cabinet.config.max_slip)
	var w: PackedFloat32Array = t.windows_ms
	_text.text = "%d コマ/秒　1 コマ %.1fms　1 周 %.2f 秒\n60fps で 1 コマ %.1f フレーム\nPERFECT ±%.1fms　GREAT ±%.1fms\nGOOD ±%.1fms（刻印あり）\n押してから止まるまで 0〜%.0fms（計算）\n　直前の停止 %s（実測）\nいまの描画 %d fps" % [speed, t.koma_ms, t.turn_ms / 1000.0, t.frames,
		w[0], w[1], w[2], t.stop_max_ms, "%.0fms" % _last_stop if _last_stop >= 0.0 else "—", Engine.get_frames_per_second()]

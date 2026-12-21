class_name DebugPanel
extends PanelContainer
## デバッグ表示と調整。F1 で表示切り替え。
## Phase 1A: 停止位置・押下位置・滑りコマ数の表示、リール速度・ブラー・滑りの調整。

## 2D の SlotCabinet でも 3D の Cabinet3D でもよい。
var cabinet: Node

var _info: Label


func _ready() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.02, 0.025, 0.88)
	style.border_color = Palette.GOLD_DARK
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(16)
	add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	_info = Label.new()
	_info.add_theme_font_size_override("font_size", 18)
	box.add_child(_info)
	box.add_child(HSeparator.new())
	UiKit.slider(box, "リール速度 ×", 0.25, 2.0, 0.05, cabinet.machine.speed_scale, func(v: float) -> void: cabinet.machine.speed_scale = v)
	UiKit.slider(box, "ブラー ×", 0.0, 2.0, 0.05, FxSettings.motion_blur_scale, func(v: float) -> void: FxSettings.motion_blur_scale = v)
	UiKit.option(box, "滑り強制", ["なし（0コマ）", "1コマ", "2コマ", "3コマ", "4コマ"], 0, func(i: int) -> void: cabinet.forced_slip = i if i > 0 else -1)
	UiKit.check(box, "画面振動", FxSettings.shake_enabled, func(on: bool) -> void: FxSettings.shake_enabled = on)
	UiKit.check(box, "点滅軽減", FxSettings.reduce_flashing, func(on: bool) -> void: FxSettings.reduce_flashing = on)


func _process(_delta: float) -> void:
	if not visible or cabinet == null:
		return
	var m: SlotMachine = cabinet.machine
	var states := ["待機", "始動中", "回転中（停止可）"]
	var lines := PackedStringArray()
	lines.append("FPS %d    状態: %s" % [Engine.get_frames_per_second(), states[m.state]])
	lines.append("速度 %.1f コマ/秒（1コマ %.1f ms）" % [cabinet.config.reel_speed * m.speed_scale, 1000.0 / (cabinet.config.reel_speed * m.speed_scale)])
	var names := ["左", "中", "右"]
	for i in 3:
		var info: Dictionary = cabinet.last_stop_info[i]
		var strip: ReelStrip = cabinet.config.strips[i]
		var idx: int = m.reels[i].stopped_index()
		var sym: String = "回転中" if m.is_reel_spinning(i) else "%2d %s" % [idx, cabinet.symbol_set.get_symbol(strip.symbol_at(idx)).display_name]
		if info.is_empty():
			lines.append("%s: %s" % [names[i], sym])
		else:
			lines.append("%s: %s  押下 %.2f → 基準 %d + 滑り %d" % [names[i], sym, info.press_pos_mk / 1000.0, info.base_index, info.slip])
	_info.text = "\n".join(lines)

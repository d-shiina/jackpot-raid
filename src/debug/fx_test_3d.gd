extends Node
## 演出テストシーン。実装済みの演出をボタン一つで再生し、速度・強度・継続時間を調整できる。
## 通常のゲーム画面と同じ SlotStage3D を使うので、ここで確認した見た目がそのまま本編になる。
## キー操作（SPACE / J / K / L）もそのまま使える。F2 でゲーム画面へ戻る。

const MAIN_SCENE := "res://scenes/main_3d.tscn"

@onready var stage: SlotStage3D = $SlotStage

var _status: Label


func _ready() -> void:
	var cab := stage.cabinet
	var dir := stage.director
	var hud := CanvasLayer.new()
	hud.layer = 10
	add_child(hud)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.02, 0.025, 0.92)
	style.border_color = Palette.GOLD_DARK
	style.set_border_width_all(2)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", style)
	panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	panel.offset_left = -600
	panel.offset_right = -16
	panel.offset_top = 16
	panel.offset_bottom = -16
	hud.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)

	var title := UiKit.heading(box, "演出テスト　（F2：ゲーム画面へ）")
	title.add_theme_font_size_override("font_size", 26)

	UiKit.heading(box, "共通パラメータ")
	UiKit.slider(box, "速度", 0.25, 3.0, 0.05, dir.speed, func(v: float) -> void: dir.speed = v)
	UiKit.slider(box, "強度", 0.0, 2.0, 0.05, dir.intensity, func(v: float) -> void: dir.intensity = v)
	UiKit.slider(box, "継続時間 ×", 0.2, 3.0, 0.05, dir.duration_scale, func(v: float) -> void: dir.duration_scale = v)

	UiKit.heading(box, "リール")
	var g1 := _grid(box, 3)
	UiKit.button(g1, "通常回転", func() -> void: cab.pull_lever())
	UiKit.button(g1, "逆回転", func() -> void: cab.pull_lever(&"reverse", dir.start_fx_duration(&"reverse")))
	UiKit.button(g1, "フリーズ", func() -> void: cab.pull_lever(&"freeze", dir.start_fx_duration(&"freeze")))
	UiKit.button(g1, "左停止", func() -> void: _stop(0, -1))
	UiKit.button(g1, "中停止", func() -> void: _stop(1, -1))
	UiKit.button(g1, "右停止", func() -> void: _stop(2, -1))
	UiKit.button(g1, "左 滑り4コマ", func() -> void: _stop(0, 4))
	UiKit.button(g1, "中 滑り4コマ", func() -> void: _stop(1, 4))
	UiKit.button(g1, "右 滑り4コマ", func() -> void: _stop(2, 4))

	UiKit.heading(box, "発光・ライン・バックライト")
	var g2 := _grid(box, 3)
	UiKit.button(g2, "絵柄発光", func() -> void: dir.play(&"glow"))
	UiKit.button(g2, "ライン1本", func() -> void: dir.play(&"line"))
	UiKit.button(g2, "複数ライン成立", func() -> void: dir.play(&"lines"))
	UiKit.button(g2, "5ライン成立", func() -> void: dir.play_lines([0, 1, 2, 3, 4]))
	UiKit.button(g2, "全画面フラッシュ", func() -> void: dir.play(&"flash"))
	UiKit.button(g2, "バックライト点滅", func() -> void: dir.play(&"backlight_blink"))
	UiKit.button(g2, "バックライト消灯", func() -> void: dir.play(&"backlight_off"))
	UiKit.button(g2, "空間の覚醒（簡易）", func() -> void: dir.play(&"awaken"))

	UiKit.heading(box, "画面・パーティクル・数字")
	var g3 := _grid(box, 3)
	UiKit.button(g3, "画面振動", func() -> void: dir.play(&"shake"))
	UiKit.button(g3, "パーティクル", func() -> void: dir.play(&"sparks"))
	UiKit.button(g3, "ダメージ表示", func() -> void: dir.play(&"damage"))

	UiKit.heading(box, "カメラ")
	var gc := _grid(box, 4)
	UiKit.button(gc, "ズーム", func() -> void: dir.play(&"cam_zoom"))
	UiKit.button(gc, "ドリーイン", func() -> void: dir.play(&"cam_dolly"))
	UiKit.button(gc, "スロー", func() -> void: dir.play(&"cam_slow"))
	UiKit.button(gc, "被写界深度", func() -> void: dir.play(&"cam_dof"))

	UiKit.heading(box, "リールの調整")
	var fx := cab.fx_config
	UiKit.slider(box, "リール速度 ×", 0.25, 2.0, 0.05, cab.machine.speed_scale, func(v: float) -> void: cab.machine.speed_scale = v)
	UiKit.slider(box, "ブラー", 0.0, 2.0, 0.05, fx.blur_strength, func(v: float) -> void: fx.blur_strength = v)
	UiKit.slider(box, "上下の陰影", 0.0, 1.0, 0.01, fx.edge_shadow, func(v: float) -> void:
		fx.edge_shadow = v
		cab.apply_fx_config())
	UiKit.slider(box, "バックライト", 0.0, 2.0, 0.01, fx.backlight_strength, func(v: float) -> void:
		fx.backlight_strength = v
		cab.apply_fx_config())
	UiKit.slider(box, "停止バウンド", 0.0, 0.4, 0.005, fx.bounce_amplitude, func(v: float) -> void: fx.bounce_amplitude = v)
	UiKit.slider(box, "停止時の振動", 0.0, 12.0, 0.1, fx.stop_shake_px, func(v: float) -> void: fx.stop_shake_px = v)

	UiKit.heading(box, "設定・サウンド")
	var g4 := _grid(box, 2)
	UiKit.check(g4, "モーションブラー", FxSettings.motion_blur_enabled, func(on: bool) -> void: FxSettings.motion_blur_enabled = on)
	UiKit.check(g4, "画面振動", FxSettings.shake_enabled, func(on: bool) -> void: FxSettings.shake_enabled = on)
	UiKit.check(g4, "点滅軽減", FxSettings.reduce_flashing, func(on: bool) -> void: FxSettings.reduce_flashing = on)
	UiKit.check(g4, "演出スキップ", FxSettings.skip_long_fx, func(on: bool) -> void: FxSettings.skip_long_fx = on)
	var g5 := _grid(box, 4)
	UiKit.button(g5, "BGM再生", func() -> void: AudioManager.play_bgm(&"bgm_placeholder"))
	UiKit.button(g5, "音量低下", func() -> void: AudioManager.duck_bgm())
	UiKit.button(g5, "復帰", func() -> void: AudioManager.restore_bgm())
	UiKit.button(g5, "停止", func() -> void: AudioManager.stop_bgm())
	for bus: StringName in AudioManager.BUSES:
		UiKit.slider(box, "音量 %s" % bus, 0.0, 1.0, 0.01, AudioManager.get_bus_volume(bus), func(v: float) -> void: AudioManager.set_bus_volume(bus, v))

	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 18)
	_status.position = Vector2(20, 16)
	_status.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_status.add_theme_constant_override("outline_size", 6)
	hud.add_child(_status)


func _stop(reel: int, slip: int) -> void:
	var cab := stage.cabinet
	var before := cab.forced_slip
	cab.forced_slip = slip
	cab.press_stop(reel)
	cab.forced_slip = before


func _grid(parent: Node, columns: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(g)
	return g


func _process(_delta: float) -> void:
	var cab := stage.cabinet
	var parts := PackedStringArray(["FPS %d" % Engine.get_frames_per_second()])
	var names := ["左", "中", "右"]
	for i in 3:
		var info := cab.last_stop_info[i]
		if cab.machine.is_reel_spinning(i):
			parts.append("%s: 回転中" % names[i])
		elif not info.is_empty():
			parts.append("%s: %d（滑り %d）" % [names[i], info.target_index, info.slip])
	_status.text = "   ".join(parts)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_fx_test"):
		AudioManager.stop_loop(&"reel_loop")
		get_tree().change_scene_to_file(MAIN_SCENE)

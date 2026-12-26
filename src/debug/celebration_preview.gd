class_name CelebrationPreview
extends Node
## 祝福演出（大当たり・RUSH 突入・上位 RUSH）のプレビュー画面。F4 で開き、F4 か Esc でゲームへ戻る。
## 本編と同じ舞台・同じ進行役（CelebrationDirector）を使うので、ここで見聞きしたものがそのまま本編になる。
## 段階の選択、一時停止・コマ送り・スロー、レイヤーの単独再生と音量・時刻のずれ、フェーズの長さを試せる。
## 「調整を保存」した値だけが本編に効く。抽選や判定は動いていない。

const MAIN_SCENE := "res://scenes/main_3d.tscn"
const PANEL_WIDTH := 600.0
## ボタンの並び: [表示, 段階, 予感〜解放を受け持つ段階, RUSH のランク（-1 は RUSH でない）]
const ENTRIES: Array[Array] = [
	["通常当たり", &"normal", &"", -1],
	["紺の三角", &"bar", &"", -1],
	["紅の環", &"seven", &"", -1],
	["虹の環", &"rainbow", &"", -1],
	["RUSH 突入", &"rush", &"", 0],
	["紅の環 → RUSH 突入", &"rush", &"seven", 0],
	["上位 RUSH", &"upper", &"", 1],
	["虹の環 → 上位 RUSH", &"upper", &"rainbow", 1],
	["最上位 RUSH", &"top", &"", 2],
]
const SPEEDS: Array[float] = [1.0, 0.5, 0.25, 0.1]
const FRAME := 1.0 / 60.0

@onready var stage: SlotStage3D = $SlotStage

var director: CelebrationDirector
var world: RushWorldFx
var current := 5
var looping := false

var _ui: CanvasLayer
var _timeline: Timeline
var _status: Label
var _play_button: Button
var _entry_buttons: Array[Button] = []
var _speed_buttons: Array[Button] = []
var _phase_sliders: Array[HSlider] = []
var _layer_rows: Dictionary = {}          # 層 → {solo, mute, db, ms}
var _strips: Array[ReelStrip] = []        # リールの元の配列
var _syncing := false                     # スライダーへ値を書き戻している間
var _dirty := false                       # 音を作り直す必要がある（スライダーを離すまで待つ）
var _dirty_wait := 0.0


func _ready() -> void:
	stage.cabinet.input_enabled = false
	stage.cabinet.lever_gate = func() -> bool: return false
	var time := TimeDirector.new()
	add_child(time)
	time.register(TimeDirector.WORLD, stage.boss)
	time.register(TimeDirector.WORLD, stage.backdrop)
	var equip := EquipVfx.new()
	stage.add_child(equip)
	equip.setup(stage.cabinet)
	time.register(TimeDirector.VFX, equip)
	world = RushWorldFx.new()
	stage.add_child(world)
	world.setup(stage, equip, time)
	time.register(TimeDirector.WORLD, world)
	director = CelebrationDirector.new()
	add_child(director)
	director.setup(stage, world, time)
	director.finished.connect(_on_finished)
	PauseMenu.load_settings()
	AudioManager.set_bgm(&"bgm_battle", 0.5)
	_build_ui()
	for v in stage.cabinet.reel_views:
		_strips.append(v.strip)
	select(current)


## 段階に合う絵柄を中段にそろえて見せる（配列の写しを書き換えるので、本編には影響しない）。
func _show_symbols() -> void:
	var cab := stage.cabinet
	var symbol: StringName = {&"rainbow": &"rainbow_seven", &"bar": &"bar", &"normal": &"sword"}.get(director.score.lead_tier, &"seven")
	for i in cab.reel_views.size():
		var strip: ReelStrip = _strips[i].duplicate(true)
		strip.symbols[cab.strip_index_at(i, 0)] = symbol
		cab.reel_views[i].strip = strip
		cab.reel_views[i].clear_highlights()


## 段階を選ぶ（再生はしない）。
func select(index: int) -> void:
	director.stop()
	current = index
	director.score = CelebrationScore.build(ENTRIES[current][1], ENTRIES[current][2], FxSettings.skip_long_fx)
	director.time = 0.0
	_show_symbols()
	_sync_world()
	_sync_ui()


## 選んだ段階を from 秒から流す。
func play(from: float = 0.0) -> void:
	director.stop()
	_sync_world(from)
	director.start_score(CelebrationScore.build(ENTRIES[current][1], ENTRIES[current][2], FxSettings.skip_long_fx), from)


## 再生・一時停止の切り替え。
func toggle() -> void:
	if not director.is_playing():
		play(0.0 if director.time >= director.score.end - 0.01 else director.time)
	else:
		director.set_paused(not director.paused)


## 指定の時刻の画面で止めて見る。
func scrub(t: float) -> void:
	if not director.is_playing():
		play(t)
	director.set_paused(true)
	director.seek(t)
	_sync_world()


func step(frames: int) -> void:
	scrub(director.time + FRAME * frames)


func _process(delta: float) -> void:
	_sync_world()
	_timeline.score = director.score
	_timeline.time = director.time
	_timeline.queue_redraw()
	var s := director.score
	_status.text = "%s　%.3f 秒 / %.2f 秒　フェーズ：%s　%s" % [ENTRIES[current][0], director.time, s.end,
			CelebrationScore.PHASE_NAMES[s.phase_at(director.time)] if s.tier != &"normal" else "—",
			"一時停止" if director.paused and director.is_playing() else ("再生中 ×%.2f" % director.rate if director.is_playing() else "停止")]
	_play_button.text = "一時停止（SPACE）" if director.is_playing() and not director.paused else "再生（SPACE）"
	if _dirty:
		_dirty_wait -= delta
		if _dirty_wait <= 0.0 and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_dirty = false
			_rebuild()


## 世界の見た目を時刻に合わせる（本編では解放の合図で切り替わる）。巻き戻しても食い違わない。
func _sync_world(at: float = -1.0) -> void:
	var rank: int = ENTRIES[current][3]
	var t := at if at >= 0.0 else director.time
	var on := rank >= 0 and director.score != null and t >= director.score.release
	var want := world.stage_for(0, rank) if on else 0
	world.domain = rank if on else 0
	if world.current_stage != want:
		world.set_stage(want, 0.15 if want > 0 and not director.paused else 0.0)


func _on_finished() -> void:
	if looping:
		play.call_deferred()


## フェーズの長さや層のずれを変えた: 時刻表と音を作り直し、いまの続きから。
func _rebuild() -> void:
	var was_playing := director.is_playing() and not director.paused
	var at := director.time
	select(current)
	if was_playing:
		play()
	else:
		director.time = minf(at, director.score.end)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	match key.physical_keycode:
		KEY_SPACE: if not key.echo: toggle()
		KEY_LEFT: step(-1)
		KEY_RIGHT: step(1)
		KEY_ENTER: play()
		KEY_H: _ui.visible = not _ui.visible
		KEY_F4, KEY_ESCAPE:
			if not key.echo:
				_leave()
		_:
			var i := key.physical_keycode - KEY_1
			if i >= 0 and i < ENTRIES.size() and not key.echo:
				select(i)
				play()
	get_viewport().set_input_as_handled()


func _leave() -> void:
	director.stop()
	director.voices.clear_solo()
	PauseMenu.save_settings()
	get_tree().change_scene_to_file(MAIN_SCENE)


# ---------------------------------------------------------------- 画面

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 30
	add_child(_ui)
	var side := _panel()
	side.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	side.offset_left = -PANEL_WIDTH - 16
	side.offset_right = -16
	side.offset_top = 16
	side.offset_bottom = -16
	_ui.add_child(side)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 7)
	scroll.add_child(box)
	UiKit.heading(box, "祝福演出プレビュー　F4 戻る／H パネルを隠す").add_theme_font_size_override("font_size", 26)

	UiKit.heading(box, "演出（押すと再生。数字キー 1〜9 でも同じ）")
	var grid := _grid(box, 3)
	for i in ENTRIES.size():
		var b := UiKit.button(grid, ENTRIES[i][0], func() -> void:
			select(i)
			play())
		b.add_theme_font_size_override("font_size", 17)
		b.toggle_mode = true
		_mark_pressed(b)
		_entry_buttons.append(b)

	UiKit.heading(box, "レイヤー（単独＝その音だけ聞く。ずれは＋で遅く）")
	for layer in CelebrationScore.layers():
		_layer_row(box, layer)
	var g2 := _grid(box, 2)
	UiKit.button(g2, "単独・消音を解除", func() -> void:
		director.voices.clear_solo()
		_sync_ui())
	UiKit.button(g2, "音量とずれを 0 に戻す", func() -> void:
		CelebrationTuning.layer_db.clear()
		CelebrationTuning.layer_ms.clear()
		_touch()
		_sync_ui())

	UiKit.heading(box, "タイミング（いまの演出のフェーズの長さ・秒）")
	for p in CelebrationScore.PHASE_NAMES.size():
		var low := CelebrationTuning.MIN_STILL if p == CelebrationScore.Phase.STILL else 0.1
		_phase_sliders.append(UiKit.slider(box, CelebrationScore.PHASE_NAMES[p], low, 4.0 if p >= 4 else 2.0, 0.01, 1.0, _on_phase.bind(p)))
	UiKit.button(box, "この演出の長さを標準に戻す", func() -> void:
		CelebrationTuning.phases.erase(director.score.tier)
		select(current))
	UiKit.slider(box, "映像の遅れ(ms)", -200.0, 200.0, 1.0, CelebrationTuning.video_ms, func(v: float) -> void: CelebrationTuning.video_ms = v)

	UiKit.heading(box, "設定（本編と共通）")
	var g3 := _grid(box, 2)
	UiKit.check(g3, "点滅を弱める", FxSettings.reduce_flashing, func(on: bool) -> void: FxSettings.reduce_flashing = on)
	UiKit.check(g3, "画面の揺れ", FxSettings.shake_enabled, func(on: bool) -> void: FxSettings.shake_enabled = on)
	UiKit.check(g3, "長い演出を短くする", FxSettings.skip_long_fx, func(on: bool) -> void:
		FxSettings.skip_long_fx = on
		select(current))
	UiKit.slider(box, "揺れの強さ", 0.0, 1.5, 0.05, FxSettings.shake_scale, func(v: float) -> void: FxSettings.shake_scale = v)
	for row: Array in [["演出の音量", &"Celebration"], ["衝撃（バス）", &"CelImpact"], ["低音（バス）", &"CelLow"], ["高音（バス）", &"CelHigh"],
			["楽音（バス）", &"CelTone"], ["残響（バス）", &"CelReverb"], ["BGM", &"BGM"]]:
		UiKit.slider(box, row[0], 0.0, 1.0, 0.01, AudioManager.get_bus_volume(row[1]), func(v: float) -> void: AudioManager.set_bus_volume(row[1], v))

	var g4 := _grid(box, 2)
	UiKit.button(g4, "調整を保存（本編に反映）", func() -> void:
		CelebrationTuning.save()
		PauseMenu.save_settings()
		_status.text = "保存しました")
	UiKit.button(g4, "調整をすべて標準に戻す", func() -> void:
		CelebrationTuning.reset()
		CelebrationTuning.save()
		select(current))

	# 下: 時間の帯と再生の操作
	var bottom := _panel()
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 16
	bottom.offset_right = -PANEL_WIDTH - 32
	bottom.offset_top = -196
	bottom.offset_bottom = -16
	_ui.add_child(bottom)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	bottom.add_child(col)
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 20)
	col.add_child(_status)
	_timeline = Timeline.new()
	_timeline.custom_minimum_size = Vector2(0, 56)
	_timeline.scrubbed.connect(scrub)
	col.add_child(_timeline)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	col.add_child(row)
	UiKit.button(row, "頭から（Enter）", play)
	_play_button = UiKit.button(row, "再生（SPACE）", toggle)
	UiKit.button(row, "◀ 1コマ", step.bind(-1))
	UiKit.button(row, "1コマ ▶", step.bind(1))
	for v in SPEEDS:
		var b := UiKit.button(row, "×%s" % v, func() -> void:
			director.set_rate(v)
			_sync_ui())
		b.toggle_mode = true
		_mark_pressed(b)
		_speed_buttons.append(b)
	UiKit.check(row, "繰り返す", looping, func(on: bool) -> void: looping = on)


func _layer_row(parent: Node, layer: StringName) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var name_label := Label.new()
	# 長い説明は、名前にマウスを重ねると出す
	name_label.text = CelebrationScore.layer_label(layer).get_slice("（", 0)
	name_label.tooltip_text = CelebrationScore.layer_label(layer)
	name_label.mouse_filter = Control.MOUSE_FILTER_STOP
	name_label.custom_minimum_size.x = 190
	name_label.clip_text = true
	name_label.add_theme_font_size_override("font_size", 16)
	row.add_child(name_label)
	var solo := _toggle(row, "単独", func(on: bool) -> void: director.voices.set_solo(layer, on))
	var mute := _toggle(row, "消音", func(on: bool) -> void: director.voices.set_mute(layer, on))
	var db := _value_slider(row, -24.0, 12.0, 0.5, "%+.1fdB", func(v: float) -> void:
		CelebrationTuning.layer_db[layer] = v
		director.voices.refresh_gains())
	var ms := _value_slider(row, -100.0, 100.0, 1.0, "%+.0fms", func(v: float) -> void:
		CelebrationTuning.layer_ms[layer] = v
		_touch())
	_layer_rows[layer] = {"solo": solo, "mute": mute, "db": db, "ms": ms}


func _toggle(parent: Node, text: String, on_toggle: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 15)
	_mark_pressed(b)
	b.toggled.connect(on_toggle)
	parent.add_child(b)
	return b


## 選んでいるボタンを、金の地と濃い文字ではっきり見せる。
func _mark_pressed(b: Button) -> void:
	var on := StyleBoxFlat.new()
	on.bg_color = Palette.GOLD_LIGHT
	on.set_corner_radius_all(5)
	on.set_content_margin_all(4)
	b.add_theme_stylebox_override("pressed", on)
	b.add_theme_stylebox_override("hover_pressed", on)
	b.add_theme_color_override("font_pressed_color", Color(0.10, 0.07, 0.03))
	b.add_theme_color_override("font_hover_pressed_color", Color(0.10, 0.07, 0.03))


func _value_slider(parent: Node, low: float, high: float, by: float, format: String, on_change: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = low
	s.max_value = high
	s.step = by
	s.value = 0.0
	s.focus_mode = Control.FOCUS_NONE
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(s)
	var l := Label.new()
	l.text = format % 0.0
	l.custom_minimum_size.x = 62
	l.add_theme_font_size_override("font_size", 14)
	parent.add_child(l)
	s.value_changed.connect(func(v: float) -> void:
		l.text = format % v
		if not _syncing:
			on_change.call(v))
	return s


func _on_phase(v: float, p: int) -> void:
	if _syncing or director.score.tier == &"normal":
		return
	var ph := director.score.phases.duplicate()
	ph[p] = v
	CelebrationTuning.phases[director.score.tier] = ph
	director.score.phases = ph
	_touch()


func _touch() -> void:
	_dirty = true
	_dirty_wait = 0.15


## スライダーやボタンの見た目を、いまの値へ合わせる。
func _sync_ui() -> void:
	if _status == null:
		return
	_syncing = true
	for i in _entry_buttons.size():
		_entry_buttons[i].set_pressed_no_signal(i == current)
	for i in _speed_buttons.size():
		_speed_buttons[i].set_pressed_no_signal(is_equal_approx(SPEEDS[i], director.rate))
	for p in _phase_sliders.size():
		# 通常当たりはフェーズを持たない。短縮版の長さは固定
		_phase_sliders[p].editable = director.score.tier != &"normal" and not director.score.short
		if director.score.tier != &"normal":
			_phase_sliders[p].value = director.score.phases[p]
	for layer: StringName in _layer_rows:
		var r: Dictionary = _layer_rows[layer]
		(r.db as HSlider).value = float(CelebrationTuning.layer_db.get(layer, 0.0))
		(r.ms as HSlider).value = float(CelebrationTuning.layer_ms.get(layer, 0.0))
		(r.solo as Button).set_pressed_no_signal(director.voices.is_solo(layer))
		(r.mute as Button).set_pressed_no_signal(director.voices.is_muted(layer))
	_syncing = false


func _panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.05, 0.045, 0.97)
	style.border_color = Palette.GOLD_DARK
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _grid(parent: Node, columns: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	parent.add_child(g)
	return g


## 時間の帯。フェーズを色分けし、着地（◆）と BGM の入り（♪）を示す。押した位置へ移る。
class Timeline extends Control:
	signal scrubbed(t: float)
	const COLORS: Array[Color] = [Color(0.20, 0.36, 0.38), Color(0.42, 0.33, 0.14), Color(0.05, 0.05, 0.05),
			Color(0.95, 0.80, 0.42), Color(0.72, 0.52, 0.20), Color(0.26, 0.30, 0.40)]
	var score: CelebrationScore
	var time := 0.0

	func _gui_input(event: InputEvent) -> void:
		var drag := event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT
		var press := event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
		if (drag or press) and score != null:
			scrubbed.emit(clampf((event as InputEventMouse).position.x / size.x, 0.0, 1.0) * score.end)
			accept_event()

	func _draw() -> void:
		if score == null:
			return
		var font := get_theme_default_font()
		var h := 30.0
		if score.tier == &"normal":
			draw_rect(Rect2(0, 0, size.x, h), COLORS[4])
		else:
			var from := 0.0
			for p in 6:
				var w := score.phases[p] / score.end * size.x
				draw_rect(Rect2(from, 0, w, h), COLORS[p])
				if w > 50.0:
					draw_string(font, Vector2(from + 6, 21), CelebrationScore.PHASE_NAMES[p], HORIZONTAL_ALIGNMENT_LEFT, w - 8, 16, Color.BLACK if p == 3 else Color.WHITE)
				from += w
			for t in score.hits:
				draw_string(font, Vector2(t / score.end * size.x - 6, 48), "◆", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1.0, 0.85, 0.45))
			if score.bgm_at >= 0.0:
				draw_string(font, Vector2(score.bgm_at / score.end * size.x - 5, 50), "♪", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.55, 1.0, 0.95))
		var x := time / score.end * size.x
		draw_line(Vector2(x, 0), Vector2(x, size.y), Color.WHITE, 2.0)

class_name PauseMenu
extends Control
## 設定とメニュー（画面の「メニュー」ボタンか、ほかに閉じるものがないときの Esc）。音量・演出の強さ（点滅・揺れ・長い演出・VFX 品質）を変え、user://settings.cfg に保存する。
## 見た目と音だけの設定で、ゲームの結果には関与しない。リールが回っている間は開かない（呼ぶ側で守る）。

signal closed
signal new_run_requested
signal practice_requested

const PATH := "user://settings.cfg"
const VOLUME_BUSES: Array[String] = ["Master", "BGM", "Celebration"]
const GOLD := Color(0.86, 0.70, 0.36)
const INK := Color(0.97, 0.94, 0.84)

## 起動してから戦闘で止めたぶんの記録（保存しない）。入力の補正を勧めるためだけに使う。
static var aim_book := AimStats.new()

## 「新しいランを始める」を出すか（1 戦だけのモードでは出さない）。
var show_new_run := true
## 「目押しの練習」を出すか（戦闘の外だけ。画面を移るため）。
var show_practice := false
## オンラインのランの途中か（「新しいラン」のかわりに「部屋を出る」を出す）。
var online := false
var _confirm_new := false
var _new_button: Button


## 保存してある設定を読み込んで反映する（起動時に 1 回）。
static func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	for bus: String in VOLUME_BUSES:
		var idx := AudioServer.get_bus_index(bus)
		if idx >= 0:
			var v := float(cfg.get_value("audio", bus, 1.0))
			AudioServer.set_bus_volume_db(idx, linear_to_db(clampf(v, 0.0001, 1.0)))
			AudioServer.set_bus_mute(idx, v <= 0.001)
	FxSettings.reduce_flashing = bool(cfg.get_value("fx", "reduce_flashing", false))
	FxSettings.shake_enabled = bool(cfg.get_value("fx", "shake_enabled", true))
	FxSettings.shake_scale = clampf(float(cfg.get_value("fx", "shake_scale", 1.0)), 0.0, 1.5)
	FxSettings.skip_long_fx = bool(cfg.get_value("fx", "skip_long_fx", false))
	FxSettings.vfx_quality = int(cfg.get_value("fx", "vfx_quality", 2))
	FxSettings.battle_tempo = int(cfg.get_value("fx", "battle_tempo", FxSettings.BattleTempo.STANDARD))
	FxSettings.special_mode = int(cfg.get_value("fx", "special_mode", FxSettings.SpecialMode.ALWAYS))
	FxSettings.damage_number_scale = float(cfg.get_value("fx", "damage_number_scale", 1.0))
	FxSettings.boss_intro = bool(cfg.get_value("fx", "boss_intro", true))
	FxSettings.reactions = bool(cfg.get_value("fx", "reactions", true))
	FxSettings.dof_enabled = bool(cfg.get_value("fx", "dof_enabled", true))
	FxSettings.aim_guide = bool(cfg.get_value("aim", "guide", true))
	FxSettings.mark_style = int(cfg.get_value("aim", "mark_look", FxSettings.MarkStyle.FRAME))
	FxSettings.auto_mark = bool(cfg.get_value("aim", "auto_mark", true))
	# 以前の "error_text" は既定がオンで、触っていなくても true が保存されている。通常は EARLY / LATE だけの短い表示にするため、新しい名前にした（D-136）
	FxSettings.aim_detail = bool(cfg.get_value("aim", "ms_text", false))
	FxSettings.reel_speed_mode = int(cfg.get_value("aim", "reel_speed_mode", SlotConfig.SPEED_DEFAULT))
	FxSettings.input_offset_ms = int(cfg.get_value("aim", "input_offset_ms", 0))
	FxSettings.aim_window_percent = int(cfg.get_value("aim", "window_percent", 150 if cfg.get_value("aim", "relaxed", false) else 100))
	FxSettings.aim_chain = bool(cfg.get_value("aim", "chain", false))
	FxSettings.aim_visual = bool(cfg.get_value("aim", "visual", true))
	FxSettings.aim_cue = int(cfg.get_value("aim", "cue", FxSettings.AimCue.APPROACH))
	FxSettings.aim_cue_lead_ms = int(cfg.get_value("aim", "cue_lead_ms", 250))
	FxSettings.aim_cue_volume = float(cfg.get_value("aim", "cue_volume", 0.7))


static func save_settings() -> void:
	var cfg := ConfigFile.new()
	for bus: String in VOLUME_BUSES:
		cfg.set_value("audio", bus, _bus_linear(bus))
	cfg.set_value("fx", "reduce_flashing", FxSettings.reduce_flashing)
	cfg.set_value("fx", "shake_enabled", FxSettings.shake_enabled)
	cfg.set_value("fx", "shake_scale", FxSettings.shake_scale)
	cfg.set_value("fx", "skip_long_fx", FxSettings.skip_long_fx)
	cfg.set_value("fx", "vfx_quality", FxSettings.vfx_quality)
	cfg.set_value("fx", "battle_tempo", FxSettings.battle_tempo)
	cfg.set_value("fx", "special_mode", FxSettings.special_mode)
	cfg.set_value("fx", "damage_number_scale", FxSettings.damage_number_scale)
	cfg.set_value("fx", "boss_intro", FxSettings.boss_intro)
	cfg.set_value("fx", "reactions", FxSettings.reactions)
	cfg.set_value("fx", "dof_enabled", FxSettings.dof_enabled)
	cfg.set_value("aim", "guide", FxSettings.aim_guide)
	cfg.set_value("aim", "mark_look", FxSettings.mark_style)
	cfg.set_value("aim", "auto_mark", FxSettings.auto_mark)
	cfg.set_value("aim", "ms_text", FxSettings.aim_detail)
	cfg.set_value("aim", "reel_speed_mode", FxSettings.reel_speed_mode)
	cfg.set_value("aim", "input_offset_ms", FxSettings.input_offset_ms)
	cfg.set_value("aim", "window_percent", FxSettings.aim_window_percent)
	cfg.set_value("aim", "chain", FxSettings.aim_chain)
	cfg.set_value("aim", "visual", FxSettings.aim_visual)
	cfg.set_value("aim", "cue", FxSettings.aim_cue)
	cfg.set_value("aim", "cue_lead_ms", FxSettings.aim_cue_lead_ms)
	cfg.set_value("aim", "cue_volume", FxSettings.aim_cue_volume)
	cfg.save(PATH)


static func _bus_linear(bus: String) -> float:
	var idx := AudioServer.get_bus_index(bus)
	if idx < 0 or AudioServer.is_bus_mute(idx):
		return 0.0
	return clampf(db_to_linear(AudioServer.get_bus_volume_db(idx)), 0.0, 1.0)


static func _set_bus(bus: String, v: float) -> void:
	var idx := AudioServer.get_bus_index(bus)
	if idx < 0:
		return
	AudioServer.set_bus_volume_db(idx, linear_to_db(clampf(v, 0.0001, 1.0)))
	AudioServer.set_bus_mute(idx, v <= 0.001)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func open() -> void:
	_confirm_new = false
	_build()
	visible = true


func close() -> void:
	if not visible:
		return
	visible = false
	save_settings()
	closed.emit()


func _build() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiSkin.panel())
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(1720, 0)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	panel.add_child(root)
	var title := Label.new()
	title.text = "設定とメニュー"
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_color_override("font_color", GOLD.lightened(0.3))
	root.add_child(title)
	root.add_child(UiSkin.rule())
	# 3 列に分ける（1 列では画面の高さに収まらない）
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 40)
	root.add_child(columns)
	var left := VBoxContainer.new()
	var middle := VBoxContainer.new()
	var right := VBoxContainer.new()
	for column: VBoxContainer in [left, middle, right]:
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 12)
		columns.add_child(column)
	UiKit.heading(left, "音量")
	UiKit.slider(left, "全体", 0.0, 1.0, 0.05, _bus_linear("Master"), func(v: float) -> void: _set_bus("Master", v))
	UiKit.slider(left, "BGM", 0.0, 1.0, 0.05, _bus_linear("BGM"), func(v: float) -> void: _set_bus("BGM", v))
	UiKit.slider(left, "大当たり・RUSH の演出", 0.0, 1.0, 0.05, _bus_linear("Celebration"), func(v: float) -> void: _set_bus("Celebration", v))
	UiKit.heading(left, "戦闘")
	UiKit.option(left, "演出の速さ", ["じっくり", "標準", "速い", "最短"], FxSettings.battle_tempo, func(i: int) -> void: FxSettings.battle_tempo = i)
	UiKit.option(left, "必殺技の演出", ["毎回", "初回だけ", "出さない"], FxSettings.special_mode, func(i: int) -> void: FxSettings.special_mode = i)
	UiKit.check(left, "ボスの登場演出", FxSettings.boss_intro, func(on: bool) -> void: FxSettings.boss_intro = on)
	UiKit.slider(left, "ダメージの数字", 0.6, 1.5, 0.05, FxSettings.damage_number_scale, func(v: float) -> void: FxSettings.damage_number_scale = v)
	UiKit.heading(middle, "目押し")
	aim_options(middle)
	UiKit.heading(right, "演出")
	UiKit.check(right, "画面の点滅を弱める", FxSettings.reduce_flashing, func(on: bool) -> void: FxSettings.reduce_flashing = on)
	UiKit.check(right, "画面の揺れ", FxSettings.shake_enabled, func(on: bool) -> void: FxSettings.shake_enabled = on)
	UiKit.slider(right, "揺れの強さ", 0.0, 1.5, 0.05, FxSettings.shake_scale, func(v: float) -> void: FxSettings.shake_scale = v)
	UiKit.check(right, "長い演出を短くする", FxSettings.skip_long_fx, func(on: bool) -> void: FxSettings.skip_long_fx = on)
	UiKit.option(right, "VFX の品質", ["低", "中", "高"], FxSettings.vfx_quality, func(i: int) -> void: FxSettings.vfx_quality = i)
	UiKit.check(right, "キャラの吹き出し", FxSettings.reactions, func(on: bool) -> void: FxSettings.reactions = on)
	UiKit.check(right, "背景のぼかし", FxSettings.dof_enabled, func(on: bool) -> void: FxSettings.dof_enabled = on)
	UiKit.heading(root, "操作")
	var help := Label.new()
	help.text = "SPACE：起動核　　Shift+SPACE：防御回転　　J / K / L：左・中・右リールの停止　　← → ↑（Z X S）：刻印（回転中も可）　　T：ターンを終える　　F：運命解放　　C：協力の支援先\nY：役の一覧　　数字キー：マップや報酬の選択　　Enter：先へ進む　　Esc：取り消し・このメニュー"
	help.add_theme_font_size_override("font_size", 20)
	help.add_theme_color_override("font_color", INK)
	root.add_child(help)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	root.add_child(buttons)
	root.add_child(UiSkin.glyph_strip(0.38))
	UiSkin.style_button(UiKit.button(buttons, "閉じる（Esc）", close))
	if show_practice:
		UiSkin.style_button(UiKit.button(buttons, "目押しの練習", func() -> void:
			save_settings()
			practice_requested.emit()))
	if show_new_run:
		_new_button = UiKit.button(buttons, "部屋を出る" if online else "新しいランを始める", _on_new_run)
		UiSkin.style_button(_new_button)
	UiSkin.style_button(UiKit.button(buttons, "ゲームを終了", func() -> void:
		save_settings()
		get_tree().quit()))


## 目押しの設定の並び。練習モードも同じものを使う（at_once: 速さがすぐ変わる）。
static func aim_options(box: Node, at_once: bool = false) -> void:
	var speeds := []
	for i in SlotConfig.SPEED_MODES.size():
		speeds.append("%s（%d コマ/秒）" % [SlotConfig.SPEED_NAMES[i], SlotConfig.SPEED_MODES[i]])
	UiKit.option(box, "リールの速さ", speeds, FxSettings.reel_speed_mode, func(i: int) -> void: FxSettings.reel_speed_mode = i)
	_note(box, ("すぐに変わる。" if at_once else "次の回転から変わる。") + "どの速さでも報酬は同じ。")
	UiKit.option(box, "刻印の見せ方", FxSettings.MARK_STYLE_NAMES, FxSettings.mark_style, func(i: int) -> void: FxSettings.mark_style = i)
	assist_options(box)
	var offset := UiKit.slider(box, "入力の補正", -FxSettings.OFFSET_LIMIT, FxSettings.OFFSET_LIMIT, FxSettings.OFFSET_STEP, FxSettings.input_offset_ms,
		func(v: float) -> void:
			FxSettings.input_offset_ms = int(v)
			aim_book = AimStats.new())   # 補正が変わると、前のずれとは比べられない
	var value := offset.get_parent().get_child(-1) as Label
	var show_ms := func(v: float) -> void: value.text = ("%+dms" if v != 0.0 else "%dms") % int(v)
	value.custom_minimum_size.x = 72
	offset.value_changed.connect(show_ms)
	show_ms.call(offset.value)
	_note(box, "いつも LATE なら ＋、EARLY なら − へ。\n評価だけを直し、リールの止まる位置は変わらない。")
	if not at_once:
		var to := aim_book.suggested_offset_ms(FxSettings.input_offset_ms)
		if to != FxSettings.input_offset_ms:
			UiSkin.style_button(UiKit.button(box, "さっきまでの停止から：%+dms にする" % to, func() -> void: offset.value = to), 10)
	if not at_once:   # 練習には「狙え！」が無い
		UiKit.check(box, "「狙え！」の絵柄を自動で刻印", FxSettings.auto_mark, func(on: bool) -> void: FxSettings.auto_mark = on)
	UiKit.check(box, "判定ラインの照準を出す", FxSettings.aim_guide, func(on: bool) -> void: FxSettings.aim_guide = on)
	if not at_once:   # 練習ではいつもミリ秒まで出す
		UiKit.check(box, "ずれをミリ秒で出す", FxSettings.aim_detail, func(on: bool) -> void: FxSettings.aim_detail = on)


## 目押しの補助（D-136）。判定の幅・目で追う光・予兆音。
static func assist_options(box: Node) -> void:
	var rules: GameRules = load("res://data/game_rules.tres")
	var widths := rules.aim_window_choices
	UiKit.option(box, "PERFECT の幅", Array(widths).map(func(w: int) -> String: return "現行" if w == 100 else "%.1f 倍" % (w / 100.0)), widths.find(FxSettings.aim_window_percent),
		func(i: int) -> void: FxSettings.aim_window_percent = widths[i])
	UiKit.option(box, "予兆音", FxSettings.AIM_CUE_NAMES, FxSettings.aim_cue, func(i: int) -> void: FxSettings.aim_cue = i)
	UiKit.slider(box, "予兆音の音量", 0.0, 1.0, 0.05, FxSettings.aim_cue_volume, func(v: float) -> void: FxSettings.aim_cue_volume = v)
	UiKit.check(box, "刻印を目で追いやすくする", FxSettings.aim_visual, func(on: bool) -> void: FxSettings.aim_visual = on)


static func _note(box: Node, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", GameTheme.SUB)
	box.add_child(l)


func _on_new_run() -> void:
	# 押し間違いでランを失わないよう、2 回押して確定
	if not _confirm_new:
		_confirm_new = true
		_new_button.text = "部屋を出てランを捨てる（もう一度押す）" if online else "いまのランを捨てる（もう一度押す）"
		return
	close()
	new_run_requested.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()

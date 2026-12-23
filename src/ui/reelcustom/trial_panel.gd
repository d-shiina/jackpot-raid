class_name TrialPanel
extends Control
## 試し打ち。仮のリールを、本番と同じ速さ・目押し判定・引き込みで回す（TrialPlay が本番とは別の SlotGame を持つ）。
## 本物の HP・ゴールド・ストック・フラグ・乱数・マーキングには触れない。終わると全部捨てる。

const STOPS: Array[StringName] = [&"stop_left", &"stop_center", &"stop_right"]

var trial: TrialPlay
## 試し打ち専用のマーキング（本番の指定を写して始める。ここで変えても本番には戻さない）。
var marking := SymbolMarking.new()

var _reels: TrialReels
var _chips: HFlowContainer
var _stats: RichTextLabel
var _result: RichTextLabel
var _estimate: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = GameTheme.BG
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var head := VBoxContainer.new()
	head.position = Vector2(36, 18)
	head.add_theme_constant_override("separation", -2)
	add_child(head)
	head.add_child(GameTheme.label("試し打ち", &"title", GameTheme.HILITE))
	head.add_child(GameTheme.label("仮のリールで自由に回せる。HP・ゴールド・本番の抽選には影響しない。", &"note"))
	# 左: マーキング
	var left := OrnamentPanel.make(&"chip", Vector2(18, 14))
	add_child(left)
	left.position = Vector2(32, 112)
	left.custom_minimum_size = Vector2(384, 0)
	var lc := VBoxContainer.new()
	lc.add_theme_constant_override("separation", 10)
	left.add_child(lc)
	lc.add_child(GameTheme.label("狙う絵柄のマーキング", &"body", GameTheme.GOLD))
	_chips = HFlowContainer.new()
	_chips.add_theme_constant_override("h_separation", 8)
	_chips.add_theme_constant_override("v_separation", 8)
	lc.add_child(_chips)
	_result = _rich()
	_result.fit_content = true
	_result.scroll_active = false
	_result.custom_minimum_size = Vector2(340, 180)
	lc.add_child(_result)
	# 中央: リール
	_reels = TrialReels.new()
	add_child(_reels)
	_reels.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_reels.offset_left = 440
	_reels.offset_right = -440
	_reels.offset_top = 112
	_reels.offset_bottom = -112
	_reels.stop_pressed.connect(press_stop)
	# 右: 集計
	var right := OrnamentPanel.make(&"chip", Vector2(18, 14))
	add_child(right)
	right.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	right.offset_left = -416
	right.offset_right = -32
	right.offset_top = 112
	right.offset_bottom = -112
	_stats = _rich()
	right.add_child(_stats)
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 14)
	add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -92
	bar.offset_bottom = -32
	for d: Array in [["起動核（SPACE）", press_lever, true], ["集計をやり直す（R）", reset, false], ["編集に戻る（T）", close, false]]:
		var b := FantasyButton.make(d[0], d[1], d[2])
		bar.add_child(b)
		b.focus_mode = Control.FOCUS_NONE


func _rich() -> RichTextLabel:
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.add_theme_font_override("normal_font", GameTheme.sans())
	t.add_theme_font_override("bold_font", GameTheme.sans(true))
	t.add_theme_font_size_override("normal_font_size", GameTheme.SIZE_NOTE)
	t.add_theme_font_size_override("bold_font_size", GameTheme.SIZE_NOTE)
	t.add_theme_color_override("default_color", GameTheme.TEXT)
	t.add_theme_constant_override("table_h_separation", 14)
	return t


func open(p_trial: TrialPlay, real_marking: SymbolMarking, placed: Dictionary) -> void:
	trial = p_trial
	marking = SymbolMarking.new()
	marking.follow_machine(trial.machine)
	if real_marking != null:
		marking.capacity = real_marking.capacity
		marking.per_reel = real_marking.per_reel
		marking.load_dict(real_marking.to_dict())
	# 何も指定していなければ、いま置いた絵柄を狙う目印にする
	if marking.is_empty() and not placed.is_empty():
		marking.toggle(placed.role)
	marking.changed.connect(_on_mark)
	trial.game.reel_graded.connect(_reels.on_graded)
	trial.game.turn_resolved.connect(_on_result)
	_reels.setup(trial, marking)
	_estimate = {}
	_build_chips()
	_on_mark()
	_result.text = _last_text()
	visible = true


func close() -> void:
	if visible:
		AudioManager.stop_reel_spin()
		AudioManager.play(&"ui_cancel")
	visible = false
	trial = null


func press_lever() -> bool:
	if trial == null or not trial.lever(Time.get_ticks_usec()):
		return false
	AudioManager.play(&"lever")
	_reels.on_lever()
	return true


func press_stop(reel: int) -> bool:
	if trial == null or not trial.stop(reel, Time.get_ticks_usec()):
		return false
	AudioManager.play(&"button")
	return true


func reset() -> void:
	if trial == null or trial.is_spinning():
		return
	trial.reset()
	_reels.on_lever()
	_refresh_stats()


func _process(_delta: float) -> void:
	if trial != null:
		trial.advance(Time.get_ticks_usec())


func _on_result(r: Dictionary) -> void:
	_reels.on_result(r)
	AudioManager.play(&"reel_stop")
	if not (r.wins as Array).is_empty():
		AudioManager.play(&"win_normal")
	# 集計（TrialPlay._on_spin）が済んでから読む
	_refresh_stats.call_deferred()


func _build_chips() -> void:
	for c in _chips.get_children():
		_chips.remove_child(c)
		c.queue_free()
	var cat := trial.game.build.catalog
	for s in SymbolMarkInfo.available(trial.machine.config.strips, load("res://data/symbol_set.tres"), trial.game.rules.blank_symbol):
		if s == trial.game.rules.blank_symbol:
			continue
		var t := MarkChip.make(s, SymbolThumb.of(cat.get_symbol(s).texture))
		t.is_on = func() -> bool: return marking.has_mark(s)
		t.pressed.connect(func() -> void: marking.toggle(s))
		_chips.add_child(t)


func _on_mark() -> void:
	for c in _chips.get_children():
		c.queue_redraw()
	var aimed := marking.symbols_for(0)
	trial.game.aim_target = marking.basis   # 本編と同じく、刻印が目押しの評価の基準になる
	# 試算: いまのマーキングの絵柄を狙ったときと、適当に押したとき
	var ctx := PlacementAdvisor.make_context(trial.game)
	var input := HitRateSim.make_input(trial.game.build, ctx)
	var rules: PlacementRules = load("res://data/placement_rules.tres")
	_estimate = {"free": HitRateSim.run(input, HitRateSim.profile())}
	if not aimed.is_empty() and not trial.game.rules.is_bonus(aimed[0]):
		_estimate["aim"] = HitRateSim.run(input, HitRateSim.profile(aimed[0], rules.aim_error_mk))
		_estimate["role"] = aimed[0]
	_refresh_stats()


func _refresh_stats() -> void:
	if trial == null:
		return
	var t := trial.totals
	var n := maxi(t.spins, 1)
	var cat := trial.game.build.catalog
	var out := _head("ここまでの結果") + "[table=2]"
	out += _row("回転数", "%d" % t.spins)
	out += _row("平均ダメージ", "%.1f" % (float(t.damage) / n))
	out += _row("最大ダメージ", "%d" % t.max_hit)
	out += _row("平均ブロック", "%.1f" % (float(t.block) / n))
	out += _row("平均回復", "%.1f" % (float(t.heal) / n))
	out += _row("PERFECT", "%.0f%%（%d / %d）" % [100.0 * t.perfects / maxi(t.stops, 1), t.perfects, t.stops])
	out += "[/table]\n"
	out += _head("揃った役")
	var ids: Array = (t.wins as Dictionary).keys()
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return t.wins[a] > t.wins[b])
	if not ids.is_empty():
		out += "[table=2]"
		for id: StringName in ids:
			out += _row(cat.get_symbol(id).display_name, "%d 回（%.0f%%）" % [t.wins[id], 100.0 * t.wins[id] / n])
		out += "[/table]\n"
	if ids.is_empty():
		out += "[color=#%s]まだない[/color]\n" % GameTheme.SUB.to_html(false)
	out += _head("効いているシナジー")
	var st := trial.game.synergy_state
	for s in trial.game.synergies.list:
		if st.stacks.has(s.id):
			var times := int(t.synergy.get(s.id, 0))
			out += "[b]%s ×%d[/b]%s\n[color=#%s]　%s[/color]\n" % [s.display_name, st.stacks[s.id], "　発動 %d 回" % times if times > 0 else "", GameTheme.SUB.to_html(false), s.effect_text(st.stacks[s.id])]
	if (st.stacks as Dictionary).is_empty():
		out += "[color=#%s]なし[/color]\n" % GameTheme.SUB.to_html(false)
	out += _head("想定ダメージ（1 回転の試算）") + "[table=2]"
	if _estimate.has("aim"):
		out += _row(cat.get_symbol(_estimate.role).display_name + "を狙う", "%.1f" % _estimate.aim.damage)
	out += _row("適当に押す", "%.1f" % _estimate.free.damage)
	out += "[/table]\n[color=#%s]条件：%s。少ない回転では、結果は大きくぶれる。[/color]" % [GameTheme.SUB.to_html(false), HitRateSim.CONDITIONS]
	_stats.text = out
	_result.text = _last_text()


func _last_text() -> String:
	if trial == null or trial.last.is_empty():
		return _head("操作") + "SPACE　起動核\nJ / K / L　左・中央・右を止める\nリールを直接クリックしても止まる\n\n狙う絵柄を押すと、リールの中で金の枠が付く。"
	var r := trial.last
	var out := _head("直前の回転")
	var cat := trial.game.build.catalog
	if (r.wins as Array).is_empty():
		out += "[color=#%s]%s[/color]\n" % ([GameTheme.SUB.to_html(false), "役なし"] if r.snipe.is_empty() else [GameTheme.HILITE.to_html(false), "%sの狙い撃ち" % SpinAction.NAMES[r.snipe.symbol]])
	for w: Dictionary in r.wins:
		out += "[b]%s[/b]　%s\n" % [cat.get_symbol(w.symbol).display_name, trial.machine.config.paylines[w.line].display_name if w.get("line") is int else ""]
	if (r.wins as Array).size() > 1:
		out += "%d ライン同時　×%d\n" % [r.wins.size(), trial.machine.config.line_bonus(r.wins.size())]
	for e: Dictionary in r.player_events:
		var s := trial.game.synergies.get_synergy(e.synergy) if e.has("synergy") else null
		var who := "[color=#%s]【%s】[/color]" % [s.color.lightened(0.2).to_html(false), s.display_name] if s != null else ""
		match e.type:
			&"damage_enemy": out += "%sダメージ %d\n" % [who, int(e.amount) + int(e.blocked)]
			&"block": out += "%sブロック +%d\n" % [who, e.amount]
			&"heal": out += "%s回復 +%d\n" % [who, e.amount]
	return out


func _head(text: String) -> String:
	return "[font_size=20][color=#%s][b]%s[/b][/color][/font_size]\n" % [GameTheme.GOLD.to_html(false), text]


func _row(a: String, b: String) -> String:
	return "[cell]%s[/cell][cell][b]%s[/b][/cell]" % [a, b]


## 本番の筐体やほかの画面より先に受け取り、表示中はすべて止める。
func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey or event is InputEventJoypadButton):
		return
	get_viewport().set_input_as_handled()
	if not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed(&"lever_on"):
		press_lever()
		return
	for i in 3:
		if event.is_action_pressed(STOPS[i]):
			press_stop(i)
			return
	if event is InputEventKey:
		match (event as InputEventKey).physical_keycode:
			KEY_T, KEY_ESCAPE, KEY_BACKSPACE: close()
			KEY_R: reset()
	elif (event as InputEventJoypadButton).button_index == JOY_BUTTON_BACK:
		close()
